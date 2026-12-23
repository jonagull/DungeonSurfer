extends Node3D
class_name Wisp

## A flying enemy that hangs over the track and patrols back and forth across
## it: a moving target you shoot or dodge, never a chaser. Flying into one
## costs speed, same as an arrow.
##
## Three kinds, one script:
##   wisp   -- small, quick, dies to anything.
##   bomber -- slow, swollen, pulsing. Gets close and blows up: knocks you
##             sideways off your line. Killed first, it blows up harmlessly for
##             you and takes the swarm around it with it.
##   elite  -- big and gold, takes several hits, drops a chest.
## And one per zone (course/zones.gd), swapped in by the swarm director:
##   bat     -- Dungeon. Small, dark, fast; comes in flocks.
##   imp     -- Forge. Hangs back and lobs firebolts.
##   wraith  -- Ice Caves. Frost bolts: a hit chills your air strafe.
##   vulture -- Crypt. Circles, then dives at you in a straight line.
##   glider  -- Warcamp. A goblin on a hide wing; blows up close, like a bomber.
##
## No collision body: weapons find it through the "enemies" group by distance,
## so a fast bolt cannot tunnel past it. The body sits 0.9 m up, where bolts
## aim at every enemy.

const CHEST := preload("res://blocks/chest.tscn")
const ARROW := preload("res://blocks/arrow.tscn")

@export_enum("wisp", "bomber", "elite", "bat", "imp", "wraith", "vulture", "glider") var kind := "wisp"
## Swings this far either side of `home`, along `axis`, at this rate (rad/s).
@export var patrol_range := 14.0
@export var patrol_speed := 0.9
## Centre of the patrol. Unset, it is wherever the wisp is on its first tick.
var home := Vector3.ZERO
var axis := Vector3.RIGHT
@export var hit_drain := 0.1
## Health taken by touching one, and by a bomber's blast.
@export var touch_damage := 12.0
@export var blast_damage := 20.0
@export var coin_drop := 2
@export var hp := 1
## Bomber: blows up this close to you, and its blast reaches this far.
@export var fuse_range := 5.0
@export var blast_radius := 9.0
@export var knockback := 22.0

var velocity := Vector3.ZERO
var _home_set := false
var _phase := 0.0
var _dying := false
var _player: SurfPlayer
var _t := 0.0
var _wings: Array[Node3D] = []
var _body: MeshInstance3D
var _mat: StandardMaterial3D
var _colour := Color.WHITE
var _flash := 0.0
## Imp / wraith: time to the next bolt.
var _cool := 0.0
## Vulture: diving along _dive_dir for _dive_t more seconds, then easing home.
var _dive_t := 0.0
var _dive_dir := Vector3.ZERO
var _return_t := 0.0
var _dive_cool := 0.0
## Bats: hanging under the vault, wings wrapped, until you pass beneath.
var hanging := false


func _ready() -> void:
	add_to_group("enemies")
	_t = randf() * TAU
	_phase = randf() * TAU
	if home != Vector3.ZERO:
		_home_set = true
	match kind:
		"bomber":
			patrol_speed *= 0.6
			coin_drop = 4
		"elite":
			patrol_speed *= 0.5
			patrol_range *= 1.4
			hp = maxi(hp, 6)
			coin_drop = 12
			scale = Vector3.ONE * 2.4
		"bat":
			patrol_speed *= 1.8
			hit_drain = 0.06
			touch_damage = 6.0
			coin_drop = 1
		"imp", "wraith":
			patrol_speed *= 0.5
			coin_drop = 3
			_cool = randf_range(1.0, 2.5)
		"vulture":
			patrol_range *= 1.3
			coin_drop = 3
			_dive_cool = randf_range(1.0, 3.0)
		"glider":
			patrol_speed *= 0.35
			patrol_range *= 1.8
			coin_drop = 4
	_build()


func _physics_process(delta: float) -> void:
	if _dying:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return
	var to := _player.global_position + Vector3(0.0, 0.2, 0.0) - global_position
	var dist := to.length()
	if (kind == "bomber" or kind == "glider") and dist < fuse_range:
		_explode(true)
		return
	if dist < 1.8 * scale.x:
		_player.take_hit(hit_drain * (2.0 if kind == "elite" else 1.0), touch_damage * (2.0 if kind == "elite" else 1.0))
		_vanish()
		return
	if not _home_set:
		home = global_position
		_home_set = true
	if hanging:
		global_position = home
		for w in _wings:
			w.rotation.z = (1.0 if w.position.x < 0.0 else -1.0) * -1.3
		var flat := Vector2(to.x, to.z).length()
		if flat > 30.0:
			return
		# Drop off the ceiling and swirl down into your path.
		hanging = false
		home += Vector3.DOWN * 10.0
		_return_t = 1.5
		Sfx.play(self, "zap", -10.0, 2.4)
	if kind == "imp" or kind == "wraith":
		_cool -= delta
		if _cool <= 0.0 and dist < 90.0:
			_cool = randf_range(2.2, 3.2)
			_bolt()
	if kind == "vulture" and _dive(delta, to, dist):
		return
	_phase += delta * patrol_speed
	var target := home + axis * sin(_phase) * patrol_range + Vector3.UP * sin(_phase * 1.7) * 1.2
	if _return_t > 0.0:
		# Back from a dive: glide home rather than snap.
		_return_t -= delta
		target = global_position.lerp(target, 1.0 - exp(-3.0 * delta))
	velocity = (target - global_position) / maxf(delta, 0.0001)
	global_position = target
	if kind == "imp" or kind == "wraith" or kind == "vulture" or kind == "glider":
		look_at(_player.global_position, Vector3.UP)
	_t += delta * (8.0 if kind == "elite" else 14.0)
	for i in _wings.size():
		_wings[i].rotation.z = (1.0 if i == 0 else -1.0) * sin(_t) * 0.7
	# Bombers swell and glow faster the closer they get: the tell.
	if kind == "bomber":
		var near := clampf(1.0 - dist / 40.0, 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(_t * (1.0 + 3.0 * near))
		_body.scale = Vector3.ONE * (1.0 + 0.25 * pulse)
		_mat.emission_energy_multiplier = 2.0 + 6.0 * pulse * near
	_flash = maxf(_flash - delta * 6.0, 0.0)
	_mat.albedo_color = _colour.lerp(Color.WHITE, _flash)


## Imp and wraith: a bolt at where you are going, half-led like an arrow.
func _bolt() -> void:
	var muzzle := global_position + Vector3(0, 0.9, 0)
	var target := _player.global_position + Vector3(0, 0.9, 0)
	var arrow: Area3D = ARROW.instantiate()
	arrow.speed = 38.0
	arrow.speed_drain = 0.1
	arrow.damage = 6.0 if kind == "imp" else 3.0
	if kind == "wraith":
		arrow.chill = 2.0
	target += _player.velocity * (muzzle.distance_to(target) / arrow.speed) * 0.4
	_host().add_child(arrow)
	arrow.global_position = muzzle
	arrow.look_at(target, Vector3.UP)
	var glow := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius = 0.45
	ball.height = 0.9
	glow.mesh = ball
	glow.material_override = _mat
	arrow.add_child(glow)
	Sfx.play(self, "fireball", -10.0, 1.4 if kind == "imp" else 0.7)


## Vulture: once you are close, fold the wings and come straight at where you
## are. Easy to read, so it is a test of aim, not reflexes. True while diving.
func _dive(delta: float, to: Vector3, dist: float) -> bool:
	_dive_cool -= delta
	if _dive_t > 0.0:
		_dive_t -= delta
		global_position += _dive_dir * 46.0 * delta
		if _dive_t <= 0.0:
			_return_t = 2.0
		return true
	if _dive_cool <= 0.0 and dist < 55.0 and dist > 12.0:
		_dive_cool = randf_range(4.0, 6.0)
		_dive_t = 1.6
		_dive_dir = to.normalized()
		Sfx.play(self, "zap", -4.0, 0.5)
		return true
	return false


## Hit by a weapon. Elites soak a few; everything else dies.
func die() -> void:
	if _dying:
		return
	hp -= 1
	if hp > 0:
		_flash = 1.0
		Sfx.play(self, "zap", 0.0, 1.6)
		return
	_dying = true
	Sparks.burst(self, global_position, _colour, 20, 10.0, 1.2, 0.6, -3.0)
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer
	var worth := player.get_multiplier() if player != null else 1
	Coin.burst(_host(), global_position + Vector3(0, 0.9, 0), coin_drop, worth)
	if player != null:
		player.add_kill()
	match kind:
		"bomber", "glider":
			_explode(false)
			return
		"elite":
			var chest: Chest = CHEST.instantiate()
			chest.luck = 0.5
			_host().add_child(chest)
			chest.global_position = global_position
			if player != null:
				player.arsenal().add_xp(25)
				player.big_kill()
	Sfx.play(self, "kill", -6.0, randf_range(1.2, 1.5) / scale.x)
	Sfx.play(self, "zap", 0.0, randf_range(1.8, 2.2))
	_vanish()


## `on_player`: it reached you and the blast is aimed at you. Otherwise it was
## shot down and the blast only clears the swarm around it.
func _explode(on_player: bool) -> void:
	_dying = true
	var at := global_position + Vector3(0, 0.9, 0)
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == self or e == null or not is_instance_valid(e) or e.get("_dying") == true:
			continue
		if e.global_position.distance_to(global_position) < blast_radius and e.has_method("die"):
			e.die()
	if on_player and _player != null:
		var away := _player.global_position - global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
		_player.velocity += away * knockback + Vector3.UP * 7.0
		_player.take_hit(0.08, blast_damage)
		_player.shake(1.0)
	elif _player != null:
		_player.shake(0.4)
	_boom(at)
	Sfx.play(self, "thunder", -6.0, 1.8)
	queue_free()


func _boom(at: Vector3) -> void:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	ball.mesh = sphere
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.5, 0.15, 0.7)
	ball.material_override = m
	_host().add_child(ball)
	ball.global_position = at
	var tw := ball.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * blast_radius, 0.3)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(ball.queue_free)


func _host() -> Node:
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root


func _vanish() -> void:
	_dying = true
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.2)
	tw.tween_callback(queue_free)


func _build() -> void:
	if kind in ["bat", "imp", "wraith", "vulture", "glider"]:
		_build_creature()
		return
	_colour = {"wisp": Color(0.55, 1.0, 0.75), "bomber": Color(1.0, 0.4, 0.15),
		"elite": Color(1.0, 0.8, 0.25)}[kind]
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = _colour
	_mat.emission_enabled = true
	_mat.emission = _colour
	_mat.emission_energy_multiplier = 3.0
	_body = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	var r := 0.85 if kind == "bomber" else 0.55
	sphere.radius = r
	sphere.height = r * 2.0
	_body.mesh = sphere
	_body.material_override = _mat
	_body.position = Vector3(0.0, 0.9, 0.0)
	add_child(_body)
	var wing_mat := StandardMaterial3D.new()
	wing_mat.albedo_color = Color(0.25, 0.1, 0.05) if kind == "bomber" else Color(0.12, 0.2, 0.16)
	for side: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 0.4, 0.95, 0.0)
		add_child(pivot)
		var wing := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.1, 0.06, 0.6)
		wing.mesh = box
		wing.material_override = wing_mat
		wing.position = Vector3(side * 0.55, 0.0, 0.0)
		pivot.add_child(wing)
		_wings.append(pivot)


## The zone creatures: a body, a few parts, a pair of flapping wings. All
## primitives, so they read by silhouette and colour at speed.
func _build_creature() -> void:
	var spec: Dictionary = {
		"bat": {"body": Color(0.22, 0.16, 0.22), "glow": 0.6, "r": 0.35, "wing": Color(0.12, 0.08, 0.12), "span": Vector3(1.0, 0.04, 0.55)},
		"imp": {"body": Color(1.0, 0.35, 0.1), "glow": 2.5, "r": 0.5, "wing": Color(0.35, 0.06, 0.04), "span": Vector3(1.2, 0.05, 0.7)},
		"wraith": {"body": Color(0.6, 0.85, 1.0), "glow": 1.8, "r": 0.5, "wing": Color(0.55, 0.75, 0.9), "span": Vector3(0.5, 1.6, 0.08)},
		"vulture": {"body": Color(0.86, 0.82, 0.72), "glow": 0.4, "r": 0.5, "wing": Color(0.75, 0.7, 0.6), "span": Vector3(2.2, 0.05, 0.8)},
		"glider": {"body": Color(0.44, 0.62, 0.30), "glow": 0.3, "r": 0.45, "wing": Color(0.55, 0.40, 0.25), "span": Vector3(2.4, 0.08, 1.6)},
	}[kind]
	_colour = spec.body
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = _colour
	_mat.emission_enabled = true
	_mat.emission = _colour
	_mat.emission_energy_multiplier = spec.glow
	if kind == "wraith":
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.albedo_color = Color(_colour, 0.7)
	_body = MeshInstance3D.new()
	var body_mesh: Mesh
	if kind == "wraith":
		var cap := CapsuleMesh.new()
		cap.radius = 0.5
		cap.height = 2.2
		body_mesh = cap
	else:
		var sphere := SphereMesh.new()
		sphere.radius = spec.r
		sphere.height = spec.r * 2.0
		body_mesh = sphere
	_body.mesh = body_mesh
	_body.material_override = _mat
	_body.position = Vector3(0.0, 0.9, 0.0)
	add_child(_body)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = spec.wing
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = Color(1.0, 0.2, 0.1) if kind != "wraith" else Color(0.9, 1.0, 1.0)
	# Eyes, facing -Z (look_at points -Z at you).
	for side: float in [-1.0, 1.0]:
		_bit(SphereMesh.new(), Vector3(side * 0.15, 1.0, -spec.r * 0.9), Vector3.ONE * 0.14, eye)
	match kind:
		"imp":
			for side: float in [-1.0, 1.0]:
				var horn := CylinderMesh.new()
				horn.top_radius = 0.0
				horn.bottom_radius = 0.12
				horn.height = 0.5
				_bit(horn, Vector3(side * 0.25, 1.4, 0.0), Vector3.ONE, dark).rotation.z = -side * 0.4
		"vulture":
			var beak := CylinderMesh.new()
			beak.top_radius = 0.0
			beak.bottom_radius = 0.14
			beak.height = 0.6
			_bit(beak, Vector3(0, 0.95, -0.7), Vector3.ONE, dark).rotation.x = -PI * 0.5
		"glider":
			# The goblin hangs under the wing: body below, ears out.
			var torso := CapsuleMesh.new()
			torso.radius = 0.3
			torso.height = 0.9
			var cloth := StandardMaterial3D.new()
			cloth.albedo_color = Color(0.55, 0.29, 0.22)
			_bit(torso, Vector3(0, 0.25, 0), Vector3.ONE, cloth)
	var wing_y := 1.9 if kind == "glider" else 0.95
	for side: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * spec.r * 0.8, wing_y, 0.0)
		add_child(pivot)
		var wing := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = spec.span
		wing.mesh = box
		wing.material_override = dark
		wing.position = Vector3(side * spec.span.x * 0.5, 0.0, 0.0)
		if kind == "wraith":
			wing.position = Vector3(side * 0.2, -0.9, 0.2)   # trailing tatters
		pivot.add_child(wing)
		# A glider's wing is rigid: it soars, it does not flap.
		if kind != "glider":
			_wings.append(pivot)


func _bit(mesh: Mesh, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.scale = size
	add_child(m)
	return m
