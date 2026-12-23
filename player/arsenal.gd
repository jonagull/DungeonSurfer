extends Node3D
class_name Arsenal

## Auto-firing weapons and the run's XP. You steer; your build does the killing.
##
## Every kill is XP (more at speed), and each level pauses for a pick of three (ui/level_up.gd) -- weapons and items both
## on offer. Every enemy dies in one hit, so a weapon's levels buy reach, count
## and rate, never damage.

signal leveled_up
signal changed

const FIREBALL := preload("res://player/fireball.tscn")
const MAX_LEVEL := 5

const WEAPONS := {
	"bolt": {"name": "Fireball", "desc": "Hurls a fireball at the nearest enemy."},
	"orbit": {"name": "Orbiting Flames", "desc": "Flames circle you and burn what they touch."},
	"nova": {"name": "Fire Nova", "desc": "A ring of fire bursts out of you."},
	"storm": {"name": "Storm Call", "desc": "Lightning strikes enemies around you."},
	"trail": {"name": "Fire Trail", "desc": "You leave burning ground behind you."},
	"cone": {"name": "Cone of Fire", "desc": "Breathes a cone of fire the way you are flying."},
}
const WEAPON_COLOR := Color(1.0, 0.55, 0.2)

## Off in tests that check other things and do not want goblins dying on them.
@export var enabled := true
## Arcane Bolt reach at level 1; each level adds `bolt_range_per_level`.
@export var bolt_range := 55.0
@export var bolt_range_per_level := 20.0
@export var storm_range := 90.0

var levels := {}
var xp := 0
var level := 1
## Level-ups waiting for a pick.
var pending := 0

var _player: SurfPlayer
var _timers := {}
var _orbs: Array[MeshInstance3D] = []
var _orbit_angle := 0.0
## Fire Trail patches: [position, seconds left, mesh].
var _patches: Array = []


func _ready() -> void:
	_player = get_parent() as SurfPlayer
	reset()


func reset() -> void:
	# Nothing automatic at the start: you fight with your staff or shotgun
	# until the first level-up offers a weapon.
	levels = {}
	xp = 0
	level = 1
	pending = 0
	_timers.clear()
	for p in _patches:
		(p[2] as Node).queue_free()
	_patches.clear()
	_sync_orbs()
	changed.emit()


## XP toward the next level, and how much it takes.
func xp_needed() -> int:
	var l := level - 1
	return 30 + 25 * l + 4 * l * l


func add_xp(amount: int) -> void:
	xp += amount
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		pending += 1
		if _player != null:
			_player.heal(_player.level_up_heal)
		leveled_up.emit()
	changed.emit()


func weapon_level(id: String) -> int:
	return int(levels.get(id, 0))


## Three distinct picks: owned weapons to level up, new weapons, and items.
func offers(rng: RandomNumberGenerator) -> Array[Dictionary]:
	var pool: Array[Dictionary] = []
	for id: String in WEAPONS:
		var l := weapon_level(id)
		if l >= MAX_LEVEL:
			continue
		pool.append({"kind": "weapon", "id": id, "name": WEAPONS[id].name,
			"tier": "NEW WEAPON" if l == 0 else "LEVEL %d" % (l + 1),
			"desc": WEAPONS[id].desc if l == 0 else _next_desc(id, l + 1),
			"color": WEAPON_COLOR})
	for id: String in Items.ITEMS:
		if not Items.unlocked(id):
			continue
		var it: Dictionary = Items.ITEMS[id]
		pool.append({"kind": "item", "id": id, "name": it.name,
			"tier": Items.RARITIES[it.rarity].label, "desc": it.desc,
			"color": Items.color(id)})
	var out: Array[Dictionary] = []
	while out.size() < 3 + Profile.rank("extra_card") and not pool.is_empty():
		# Weapons are the point of a level-up: weight them up so one is
		# nearly always on offer.
		var weights: Array[float] = []
		var total := 0.0
		for o in pool:
			var w := 3.0 if o.kind == "weapon" else 1.0
			weights.append(w)
			total += w
		var pick := rng.randf() * total
		var i := 0
		while i < pool.size() - 1 and pick > weights[i]:
			pick -= weights[i]
			i += 1
		out.append(pool[i])
		pool.remove_at(i)
	return out


func take(offer: Dictionary) -> void:
	pending = maxi(pending - 1, 0)
	if offer.kind == "weapon":
		levels[offer.id] = weapon_level(offer.id) + 1
		_sync_orbs()
	else:
		_player.inventory().add(offer.id)
	changed.emit()


func _next_desc(id: String, l: int) -> String:
	match id:
		"bolt":
			return "%d bolts, faster, %d m reach" % [_bolt_count(l), roundi(bolt_range + bolt_range_per_level * (l - 1))]
		"orbit":
			return "%d flames, wider circle" % _orbit_count(l)
		"nova":
			return "Bigger ring, more often"
		"storm":
			return "%d strikes at once" % l
		"trail":
			return "Wider, burns longer"
		"cone":
			return "Longer, wider, more often"
	return ""


func _bolt_count(l: int) -> int:
	return 1 + (l - 1) / 2 + (1 if l >= MAX_LEVEL else 0)


func _orbit_count(l: int) -> int:
	return l + 1


## Quick Cast speeds every weapon; Big Bolts widens every area.
func _cooldown(base: float) -> float:
	return base * _player.fire_rate_scale()


func _area() -> float:
	return (1.0 + 0.35 * _player.item("big_bolts")) * (1.0 + 0.5 * _player.item("glass_cannon"))


## A fire nova at `at`: everything within `radius` burns. Rune Breaker.
func nova_at(at: Vector3, radius: float) -> void:
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e != null and is_instance_valid(e) and e.get("_dying") != true \
				and e.global_position.distance_to(at) < radius:
			_kill(e)
	_ring(at, radius)


func _physics_process(delta: float) -> void:
	if _player == null or not enabled or not _player.auto_attack:
		return
	for id: String in levels:
		_timers[id] = float(_timers.get(id, 0.0)) - delta
	_scan()
	_tick_bolt()
	_tick_orbit(delta)
	_tick_nova()
	_tick_storm()
	_tick_trail(delta)
	_tick_cone()


## The trail's drop timer, which Ember Boots also use without the weapon.
func _ready_trail(l: int) -> bool:
	_timers["trail"] = float(_timers.get("trail", 0.0)) - (0.0 if levels.has("trail") else get_physics_process_delta_time())
	if float(_timers["trail"]) > 0.0:
		return false
	_timers["trail"] = _cooldown(0.2)
	return l > 0


func _ready_to_fire(id: String, cooldown: float) -> bool:
	if weapon_level(id) <= 0 or float(_timers.get(id, 0.0)) > 0.0:
		return false
	_timers[id] = _cooldown(cooldown)
	return true


## Every live enemy in range of any weapon, nearest first, as [dist, node].
## Built once per tick: with five weapons each scanning and sorting the whole
## group on its own, a big crowd cost several milliseconds a tick.
var _near: Array = []
const SCAN_RANGE := 160.0


func _scan() -> void:
	_near.clear()
	var here := _player.global_position
	var r2 := SCAN_RANGE * SCAN_RANGE
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e) or e.get("_dying") == true:
			continue
		var d2 := here.distance_squared_to(e.global_position)
		if d2 < r2:
			_near.append([sqrt(d2), e])
	_near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## Live enemies within `reach`, nearest first.
func _targets(reach: float) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for f in _near:
		if f[0] >= reach:
			break
		var e := f[1] as Node3D
		if is_instance_valid(e) and e.get("_dying") != true:
			out.append(e)
	return out


func _kill(e: Node3D) -> void:
	_player.set_meta("last_kill_at", e.global_position)
	e.die()


func _tick_bolt() -> void:
	var l := weapon_level("bolt")
	if l <= 0:
		return
	var targets := _targets(bolt_range + bolt_range_per_level * (l - 1))
	if targets.is_empty():
		return
	# One deliberate throw at a time, not a stream.
	if not _ready_to_fire("bolt", 1.4 - 0.12 * (l - 1)):
		return
	var host := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var muzzle := _player.global_position + Vector3(0.0, 1.4, 0.0)
	for i in mini(_bolt_count(l), targets.size()):
		var e := targets[i]
		var aim := e.global_position + Vector3(0.0, 0.9, 0.0)
		# Lead anything that moves (wisps), by the bolt's flight time.
		var v: Variant = e.get("velocity")
		if v is Vector3:
			aim += (v as Vector3) * (muzzle.distance_to(aim) / 160.0)
		var ball: Fireball = FIREBALL.instantiate()
		_player._apply_bolt_items(ball)
		host.add_child(ball)
		ball.global_position = muzzle
		var dir := (aim - muzzle).normalized()
		ball.look_at(muzzle + dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	Sfx.play(_player, "fireball", -3.0, randf_range(0.9, 1.05))


func _tick_orbit(delta: float) -> void:
	var l := weapon_level("orbit")
	if l <= 0:
		return
	var radius := (4.5 + 0.6 * l) * _area()
	_orbit_angle += (3.2 + 0.3 * l) * delta
	var centre := _player.global_position + Vector3(0.0, 1.0, 0.0)
	for i in _orbs.size():
		var a := _orbit_angle + TAU * i / _orbs.size()
		_orbs[i].global_position = centre + Vector3(cos(a), 0.0, sin(a)) * radius
	var hit := 1.8 * _area()
	for e in _targets(radius + hit + 2.0):
		for orb in _orbs:
			if orb.global_position.distance_to(e.global_position + Vector3(0.0, 0.9, 0.0)) < hit:
				_kill(e)
				break


func _sync_orbs() -> void:
	var want := _orbit_count(weapon_level("orbit")) if weapon_level("orbit") > 0 else 0
	while _orbs.size() > want:
		_orbs.pop_back().queue_free()
	while _orbs.size() < want:
		var orb := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.7
		sphere.height = 1.4
		orb.mesh = sphere
		orb.material_override = _glow(Color(1.0, 0.5, 0.15))
		# Placed in world space every tick, so the player's yaw never spins it.
		orb.top_level = true
		add_child(orb)
		_orbs.append(orb)


func _tick_nova() -> void:
	var l := weapon_level("nova")
	if l <= 0 or not _ready_to_fire("nova", 3.2 - 0.35 * (l - 1)):
		return
	var radius := (11.0 + 3.0 * l) * _area()
	for e in _targets(radius):
		_kill(e)
	_ring(_player.global_position + Vector3(0.0, 1.0, 0.0), radius)
	Sfx.play(_player, "fireball", -2.0, 0.55)
	Sfx.play(_player, "boom", -6.0, 1.1)


func _ring(at: Vector3, radius: float) -> void:
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.85
	torus.outer_radius = 1.0
	ring.mesh = torus
	ring.material_override = _glow(Color(1.0, 0.45, 0.1))
	ring.top_level = true
	add_child(ring)
	ring.global_position = at
	ring.scale = Vector3.ONE * 0.5
	Sparks.burst(self, at, Color(1.0, 0.45, 0.1), 40, radius * 2.2, 1.6, 0.45, -2.0)
	var tw := ring.create_tween()
	tw.tween_property(ring, "scale", Vector3(radius, radius * 0.3, radius), 0.25)
	tw.tween_callback(ring.queue_free)


func _tick_storm() -> void:
	var l := weapon_level("storm")
	if l <= 0:
		return
	var targets := _targets(storm_range)
	if targets.is_empty() or not _ready_to_fire("storm", 2.6 - 0.3 * (l - 1)):
		return
	targets.shuffle()
	for i in mini(l, targets.size()):
		var e := targets[i]
		var at := e.global_position + Vector3(0.0, 1.0, 0.0)
		_player._zap(at + Vector3(randf_range(-4.0, 4.0), 40.0, randf_range(-4.0, 4.0)), at)
		_kill(e)
	Sfx.play(_player, "thunder", -10.0, 1.4)


func _tick_trail(delta: float) -> void:
	var l := weapon_level("trail")
	var radius := (2.8 + 0.5 * l) * _area()
	# Ember Boots: sliding drops fire as if you had the trail, at least level 1.
	var boots := _player.item("ember_boots")
	if boots > 0 and _player.is_sliding():
		l = maxi(l, boots)
		radius = (2.8 + 0.5 * l) * _area()
	if l > 0 and _ready_trail(l):
		var patch := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = radius
		disc.bottom_radius = radius
		disc.height = 0.3
		patch.mesh = disc
		var mat := _glow(Color(1.0, 0.35, 0.05))
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color.a = 0.75
		patch.material_override = mat
		patch.top_level = true
		# Drawn under everything near it, and never in your face: dropped
		# behind you along your travel, at your feet. In first person the old
		# patch sat round the camera for a frame and filled the screen.
		patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mat.render_priority = -1
		var vel := _player.velocity
		vel.y = 0.0
		# Standing still it is under you, which is only the floor.
		var back := -vel.normalized() * (radius + 1.5) if vel.length() > 2.0 else Vector3.ZERO
		add_child(patch)
		patch.global_position = _player.global_position + back + Vector3(0.0, 0.1, 0.0)
		# Grows in from nothing, so a new patch never pops in as a slab.
		patch.scale = Vector3(0.2, 1.0, 0.2)
		patch.create_tween().tween_property(patch, "scale", Vector3.ONE, 0.25)
		_patches.append([patch.global_position, 1.2 + 0.4 * l, patch])
	if _patches.is_empty():
		return
	var enemies := _targets(SCAN_RANGE)
	for i in range(_patches.size() - 1, -1, -1):
		var p: Array = _patches[i]
		p[1] = float(p[1]) - delta
		var mesh := p[2] as MeshInstance3D
		if p[1] <= 0.0:
			mesh.queue_free()
			_patches.remove_at(i)
			continue
		(mesh.material_override as StandardMaterial3D).albedo_color.a = minf(0.75, float(p[1]))
		var at: Vector3 = p[0]
		for e in enemies:
			if not is_instance_valid(e) or e.get("_dying") == true:
				continue
			# A column, not a disc: wisps chasing you fly a little above it.
			var off := e.global_position - at
			if Vector2(off.x, off.z).length() < radius and absf(off.y) < 4.0:
				_kill(e)


## A cone of fire ahead along your travel (or your view when slow): kills
## everything inside it.
func _tick_cone() -> void:
	var l := weapon_level("cone")
	if l <= 0:
		return
	var reach := (16.0 + 4.0 * l) * _area()
	var half := deg_to_rad(28.0 + 3.0 * l)
	var dir := _player.velocity
	if Vector2(dir.x, dir.z).length() < 4.0:
		dir = -_player.global_basis.z
	dir = dir.normalized()
	var here := _player.global_position + Vector3(0.0, 1.0, 0.0)
	var inside: Array[Node3D] = []
	for e in _targets(reach):
		var to := e.global_position + Vector3(0.0, 0.9, 0.0) - here
		if to.length() < 1.0 or dir.angle_to(to) < half:
			inside.append(e)
	# Only spend the cooldown when it would burn something.
	if inside.is_empty() or not _ready_to_fire("cone", 2.2 - 0.25 * (l - 1)):
		return
	for e in inside:
		_kill(e)
	var cone := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = reach * tan(half)
	mesh.height = reach
	cone.mesh = mesh
	var mat := _glow(Color(1.0, 0.45, 0.1))
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cone.material_override = mat
	cone.top_level = true
	add_child(cone)
	# Apex at the wizard, opening along `dir`.
	cone.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, -dir)), here + dir * reach * 0.5)
	var tw := cone.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	tw.tween_callback(cone.queue_free)
	Sfx.play(_player, "cast", 0.0, 0.9)


func _glow(c: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = c
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 4.0
	return mat
