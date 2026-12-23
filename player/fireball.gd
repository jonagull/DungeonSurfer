extends Area3D
class_name Fireball

## The player's fireball. One hit kills a goblin. Flies until it hits something.
##
## Two separate hit sizes, and the split matters:
##
## A single generous sphere seems right -- you are usually firing while pinned
## to a tilted wall at 25 m/s, and a pinpoint projectile under those conditions
## is a coin flip. But a fat sphere also collides with *terrain*, and the wall
## you are surfing is roughly an arm's length away, so the fireball detonated
## the moment it spawned. Shooting while surfing simply did not work; the only
## place it functioned was standing on a flat pad next to a goblin.
##
## So: a small shape for terrain, and a generous distance check for enemies.
## Forgiving where it should be, tight where it has to be. The distance check
## also cannot tunnel, which a 160 m/s projectile otherwise would.

@export var speed := 160.0
## Far enough for any shot you can see; short enough that holding fire does
## not keep dozens of lit, trailing fireballs alive.
@export var max_range := 400.0
## Small, so it does not catch the ramp you are riding.
@export var terrain_radius := 0.5
## Generous, because aiming at speed is hard enough already.
@export var enemy_radius := 2.8
## Terrain is ignored until the fireball has cleared this much, so the surface
## the player is standing on or surfing against cannot swallow it at birth.
## Short enough that a genuine wall a few metres ahead still stops it.
@export var arm_distance := 2.5
## Visual size, 1 = the staff's fireball. Shotgun pellets are smaller.
@export var size_scale := 1.0
## Colour of the bolt and its light. Black keeps the scene's own colours.
@export var tint := Color.BLACK
## Extra enemies this bolt passes through before stopping (Piercing Bolts).
@export var pierce := 0

## One material per tint, shared by every bolt of that colour.
static var _tinted := {}

var _hit: Array[Node] = []

var _travelled := 0.0
## Where this tick's move started: hits are tested along the whole step, so a
## near-hitscan pellet cannot skip a goblin between two ticks.
var _from := Vector3.INF


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = terrain_radius
	shape.shape = sphere
	add_child(shape)
	body_entered.connect(_on_body_entered)
	var mesh := get_node_or_null("Mesh") as MeshInstance3D
	if mesh != null:
		mesh.scale = Vector3.ONE * size_scale
		if tint != Color.BLACK:
			if not _tinted.has(tint):
				var mat := (mesh.material_override as StandardMaterial3D).duplicate()
				mat.albedo_color = tint
				mat.emission = tint
				_tinted[tint] = mat
			mesh.material_override = _tinted[tint]
	# Shotgun pellets fly as stretched streaks; the staff's ball trails embers.
	if mesh != null and size_scale < 0.6:
		mesh.scale = Vector3(0.45, 0.45, 3.2) * size_scale
	elif mesh != null:
		Sparks.trail(self, Color(1.0, 0.5, 0.15) if tint == Color.BLACK else tint, size_scale * 1.3, 48)
	var light := get_node_or_null("Light") as OmniLight3D
	if light != null:
		light.omni_range *= size_scale
		light.light_energy *= size_scale
		if tint != Color.BLACK:
			light.light_color = tint


func _physics_process(delta: float) -> void:
	sweep(delta)


## One tick of flight. True if it hit an enemy. The shotgun calls this itself
## the moment a pellet spawns, so the shot lands on the tick you click.
func sweep(delta: float) -> bool:
	if is_queued_for_deletion():
		return false
	var step := speed * delta
	_from = global_position
	global_position += -global_basis.z * step
	_travelled += step

	if _check_enemies():
		return true
	if _travelled > max_range:
		queue_free()
	return false


## Kill the first enemy within reach. Distance rather than overlap, so a fast
## projectile cannot skip past a goblin between two physics ticks.
func _check_enemies() -> bool:
	# Breach-wall runes: a little more generous than a goblin.
	for node in get_tree().get_nodes_in_group("rune_targets"):
		var rune := node as Node3D
		if is_instance_valid(rune) and _dist(rune.global_position) < enemy_radius + 2.4:
			_impact()
			rune.die()
			queue_free()
			return true
	var r2 := enemy_radius * enemy_radius
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy):
			continue
		if _dist(enemy.global_position + Vector3(0, 0.9, 0)) ** 2 < r2 \
				and not enemy in _hit:
			_hit.append(enemy)
			_kill(enemy)
			if pierce > 0:
				pierce -= 1
				continue
			queue_free()
			return true
	return false


func _dist(p: Vector3) -> float:
	if _from == Vector3.INF:
		return global_position.distance_to(p)
	return p.distance_to(Geometry3D.get_closest_point_to_segment(p, _from, global_position))


func _on_body_entered(body: Node3D) -> void:
	# Never detonate on the wizard who threw it.
	if body is SurfPlayer:
		return
	if body is GoblinArcher:
		if body in _hit:
			return
		_hit.append(body)
		_kill(body)
		if pierce > 0:
			pierce -= 1
			return
		queue_free()
		return
	# Terrain. Ignore it until we are clear of whatever we were standing on.
	if _travelled < arm_distance:
		return
	_impact()
	queue_free()


## Sparks (and for the staff, smoke) where the bolt lands.
func _impact(at := Vector3.INF) -> void:
	if at == Vector3.INF:
		at = global_position
	var c := Color(1.0, 0.5, 0.15) if tint == Color.BLACK else tint
	if size_scale < 0.6:
		Sparks.burst(self, at, c, 5, 7.0, 0.7, 0.3)
	else:
		Sparks.burst(self, at, c, 18, 11.0, 1.2, 0.55)
		DustPuff.spawn(self, at - Vector3(0, 0.15, 0), 1.2, Color(0.35, 0.32, 0.34))


## Mark where the kill happened, for Chain Lightning, then kill.
func _kill(enemy: Node) -> void:
	var player := get_tree().get_first_node_in_group("player")
	var at := global_position
	if enemy is Node3D:
		at = (enemy as Node3D).global_position + Vector3(0, 0.9, 0)
		if player != null:
			player.set_meta("last_kill_at", (enemy as Node3D).global_position)
	if player != null and player.has_method("hit_confirmed"):
		player.hit_confirmed()
	_impact(at)
	if enemy.has_method("die"):
		enemy.die()


static var _tracer_mesh: BoxMesh
static var _tracer_mats := {}


## A thin streak from `from` to `to` that fades in a few frames.
static func tracer(host: Node, from: Vector3, to: Vector3, color: Color) -> void:
	var length := from.distance_to(to)
	if length < 0.5:
		return
	if _tracer_mesh == null:
		_tracer_mesh = BoxMesh.new()
		_tracer_mesh.size = Vector3(1, 1, 1)
	if not _tracer_mats.has(color):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = color * 1.6
		_tracer_mats[color] = m
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_mesh
	mi.material_override = _tracer_mats[color]
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	var dir := (to - from) / length
	var up := Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	mi.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis.from_scale(Vector3(0.02, 0.02, length)),
		(from + to) * 0.5)
	var tw := mi.create_tween()
	tw.tween_property(mi, "transparency", 1.0, 0.07)
	tw.tween_callback(mi.queue_free)
