@tool
extends StaticBody3D
class_name GoblinArcher

## A goblin archer. Drop it anywhere in a level; it finds the player itself.
##
## It leads its shots, but only partly (see `lead`). A goblin that aimed
## perfectly would be unavoidable at 25 m/s, and one that aimed straight at you
## would never land a shot at all -- both are equally boring. Partial leading
## means arrows arrive near you and you weave.

const ARROW := preload("res://blocks/arrow.tscn")

## Starts shooting once you are this close.
@export var fire_range := 140.0
@export var fire_interval := 1.7
@export var arrow_speed := 48.0
## 0 aims where you are, 1 aims where you will be. Halfway is the sweet spot:
## threatening, still dodgeable.
@export_range(0.0, 1.0, 0.05) var lead := 0.55
## How fast it swings round to face you, radians per second.
@export var turn_speed := 5.0
@export var skin := Color(0.44, 0.62, 0.30)
@export var cloth := Color(0.55, 0.29, 0.22)
## Coins thrown out on death.
@export var coin_drop := 5
## Hits to kill. 1 for a grunt; a boss (the Warchief) takes many.
@export var health := 1
## Arrows per shot, fanned out. Bosses fire volleys.
@export var volley := 1
## A boss: its health bar shows on the HUD (ui/hud.gd finds the "boss" group).
@export var boss_name := ""
## Roams this box (half-extents, x/z) around where it was placed, running from
## spot to spot instead of standing still. Zero: stands its ground.
@export var roam := Vector2.ZERO
@export var roam_speed := 11.0

## Shieldbearer: a tower shield held toward where it faces (-Z). Hits from the
## front glance off; get past it and shoot it from the side or behind. It does
## not turn (turn_speed is ignored), so the shield stays toward the oncoming.
@export var shielded := false

## Crypt skeletons: a hit knocks it down, and it stands back up after
## `rise_after` seconds unless you hit the pile again.
@export var undead := false
@export var rise_after := 4.0

signal slain

var _down := false

var _max_health := 1
var _roam_home := Vector3.ZERO
var _roam_to := Vector3.ZERO
var _roam_pause := 0.0
var _base_scale := Vector3.ONE

var _player: SurfPlayer = null
var _cooldown := 0.0
var _dying := false


func _ready() -> void:
	_rebuild()
	if Engine.is_editor_hint():
		return
	# Fireballs find their targets through this group.
	add_to_group("enemies")
	# Stagger the volley so a row of goblins does not fire in lockstep.
	_cooldown = randf() * fire_interval
	_max_health = health
	_base_scale = scale
	if boss_name != "":
		add_to_group("boss")
	_roam_home = position
	_roam_to = position


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _dying or _down:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return

	var to_player := _player.global_position - global_position
	if to_player.length() > fire_range:
		return
	if roam != Vector2.ZERO:
		_roam(delta)

	if not shielded:
		_face(to_player, delta)
	_cooldown -= delta
	if _cooldown <= 0.0:
		_cooldown = fire_interval
		_shoot()


func _face(to_player: Vector3, delta: float) -> void:
	var flat := Vector3(to_player.x, 0.0, to_player.z)
	if flat.length_squared() < 0.01:
		return
	var want := atan2(flat.x, flat.z)
	rotation.y = rotate_toward(rotation.y, want, turn_speed * delta)


func _shoot() -> void:
	var muzzle := global_position + Vector3(0.0, 1.3, 0.0)
	var target := _player.global_position + Vector3(0.0, 0.9, 0.0)

	# Where the player will be when the arrow arrives, blended with where they
	# are now by `lead`.
	var flight := muzzle.distance_to(target) / arrow_speed
	target += _player.velocity * flight * lead

	for i in volley:
		var arrow: Area3D = ARROW.instantiate()
		arrow.speed = arrow_speed
		_spawn(arrow)
		arrow.global_position = muzzle
		arrow.look_at(target, Vector3.UP)
		if volley > 1:
			# Fan the volley out sideways, so it is a wall of arrows to weave.
			arrow.rotate_object_local(Vector3.UP, (i - (volley - 1) * 0.5) * 0.07)


func _spawn(node: Node) -> void:
	_spawn_host().add_child(node)


## Projectiles and coins are parented to the scene, never to the shooter -- a
## goblin that dies mid-flight would otherwise take its arrows and its loot
## with it.
func _spawn_host() -> Node:
	var host := get_tree().current_scene
	return host if host != null else get_tree().root


## Killed by a fireball.
func die() -> void:
	if _dying:
		return
	if shielded and _player != null:
		var to := _player.global_position - global_position
		to.y = 0.0
		if to.length() > 0.1 and (-global_basis.z).dot(to.normalized()) > 0.25:
			# Clank: off the shield.
			Sparks.burst(self, global_position + Vector3(0, 1.0, 0) - global_basis.z * 0.8,
				Color(0.85, 0.85, 0.9), 8, 7.0, 0.7, 0.3)
			Sfx.play(self, "smack", -6.0, randf_range(1.8, 2.1))
			return
	if undead and not _down:
		_collapse()
		return
	health -= 1
	if health > 0:
		_hurt()
		return
	_dying = true
	slain.emit()
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer
	# Worth more the faster you were moving when you killed it.
	var worth := player.get_multiplier() if player != null else 1
	Coin.burst(_spawn_host(), global_position + Vector3(0, 1.1, 0), coin_drop, worth)
	if player != null:
		player.add_kill()
	Sfx.play(self, "kill", -6.0, randf_range(0.9, 1.15))
	Sfx.play(self, "smack", 0.0, randf_range(0.9, 1.1))
	Sparks.burst(self, global_position + Vector3(0, 1.0, 0), Color(1.0, 0.55, 0.2), 16, 8.0, 1.1, 0.5)
	# Arcane shards: a wider purple pop on top of the orange sparks.
	Sparks.burst(self, global_position + Vector3(0, 1.0, 0), Color(0.7, 0.35, 1.0), 10, 13.0, 1.6, 0.45)
	DustPuff.spawn(self, global_position, 1.4, Color(0.3, 0.28, 0.3))
	_gibs(player)
	# Topple over, then vanish. Cheap, but it reads as a kill at a glance.
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "rotation:x", deg_to_rad(-80.0), 0.35)
	tween.tween_property(self, "scale", Vector3.ONE * 0.1, 0.4).set_delay(0.15)
	tween.chain().tween_callback(queue_free)


## Chunks of goblin flung up and along your travel, tumbling, then gone.
## ponytail: tweened arcs, no physics bodies -- they never need to land.
func _gibs(player: SurfPlayer) -> void:
	var host := _spawn_host()
	var at := global_position + Vector3(0, 0.9, 0)
	var carry := player.velocity * 0.35 if player != null else Vector3.ZERO
	if not _meshes.has("gib"):
		var box := BoxMesh.new()
		box.size = Vector3(0.22, 0.18, 0.2)
		_meshes["gib"] = box
	for i in 6:
		var g := MeshInstance3D.new()
		g.mesh = _meshes["gib"]
		g.material_override = _mats.get(skin if i % 2 == 0 else cloth)
		g.scale = Vector3.ONE * randf_range(0.6, 1.2)
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		host.add_child(g)
		g.global_position = at
		var v := Vector3(randf_range(-5, 5), randf_range(4, 8), randf_range(-5, 5)) + carry
		var spin := Vector3(randf_range(-12, 12), randf_range(-12, 12), randf_range(-12, 12))
		var tw := g.create_tween().set_parallel(true)
		tw.tween_method(func(t: float) -> void:
			g.global_position = at + v * t + Vector3(0, -7.0 * t * t, 0)
			g.rotation = spin * t, 0.0, 0.8, 0.8)
		tw.tween_property(g, "scale", Vector3.ONE * 0.01, 0.3).set_delay(0.5)
		tw.chain().tween_callback(g.queue_free)


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.owner == null:
			remove_child(child)
			child.queue_free()

	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.6
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.8, 0.0)
	add_child(shape)

	if undead:
		_build_skeleton()
		return
	_part(_capsule(0.42, 1.0), Vector3(0, 0.62, 0), cloth)          # body
	_part(_sphere(), Vector3(0, 1.32, 0), skin, 0.52)               # head
	if shielded:
		_build_shield()
	for side: float in [-1.0, 1.0]:                                 # ears
		_part(_cone(0.14, 0.42), Vector3(side * 0.26, 1.38, 0), skin, 0.0,
			Vector3(0, 0, side * deg_to_rad(70.0)))
	_part(_capsule(0.11, 0.5), Vector3(-0.34, 0.95, -0.12), skin)   # bow arm
	_part(_capsule(0.11, 0.45), Vector3(0.30, 0.92, 0.05), skin)    # draw arm
	# Bow, held out front. -Z is the way it faces, so this is what you see
	# coming.
	_part(_torus(0.42, 0.05), Vector3(-0.40, 1.05, -0.30), Color(0.36, 0.25, 0.16),
		0.0, Vector3(deg_to_rad(90.0), 0, 0))


func _part(mesh: Mesh, pos: Vector3, color: Color, scale_to: float = 0.0,
		rot: Vector3 = Vector3.ZERO) -> void:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.position = pos
	inst.rotation = rot
	if scale_to > 0.0:
		inst.scale = Vector3.ONE * scale_to
	# Shared per colour: an arena spawns up to 32 goblins in one tick, and fresh
	# materials and meshes for each were most of that hitch.
	if not _mats.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.9
		_mats[color] = mat
	inst.material_override = _mats[color]
	add_child(inst)


static var _mats := {}
static var _meshes := {}


func _capsule(radius: float, height: float) -> CapsuleMesh:
	var key := ["capsule", radius, height]
	if _meshes.has(key):
		return _meshes[key]
	var m := CapsuleMesh.new()
	_meshes[key] = m
	m.radius = radius
	m.height = height
	m.radial_segments = 10
	return m


func _cone(radius: float, height: float) -> CylinderMesh:
	var key := ["cone", radius, height]
	if _meshes.has(key):
		return _meshes[key]
	var m := CylinderMesh.new()
	_meshes[key] = m
	m.top_radius = 0.0
	m.bottom_radius = radius
	m.height = height
	m.radial_segments = 8
	return m


func _sphere() -> SphereMesh:
	if not _meshes.has("sphere"):
		_meshes["sphere"] = SphereMesh.new()
	return _meshes["sphere"]


func _torus(inner: float, tube: float) -> TorusMesh:
	var key := ["torus", inner, tube]
	if _meshes.has(key):
		return _meshes[key]
	var m := TorusMesh.new()
	_meshes[key] = m
	m.inner_radius = inner
	m.outer_radius = inner + tube
	return m


## A hit that did not kill: flash, a puff, the bar ticks down.
func _hurt() -> void:
	Sparks.burst(self, global_position + Vector3(0, 1.0, 0) * scale.y, Color(1.0, 0.4, 0.2), 8, 6.0, 0.8, 0.4)
	Sfx.play(self, "smack", -4.0, randf_range(0.6, 0.8))
	var t := create_tween()
	t.tween_property(self, "scale", _base_scale * 1.08, 0.05)
	t.tween_property(self, "scale", _base_scale, 0.08)
	# Hurt, it breaks into a run for somewhere else.
	_roam_pause = 0.0


func max_health() -> int:
	return _max_health


## Run to a random spot in the roam box, pause a beat (it shoots on the run
## anyway), pick another. Hit hard and it bolts sooner.
func _roam(delta: float) -> void:
	var flat := Vector3(_roam_to.x - position.x, 0.0, _roam_to.z - position.z)
	if flat.length() < 1.0:
		_roam_pause -= delta
		if _roam_pause <= 0.0:
			_roam_pause = randf_range(0.3, 1.0)
			_roam_to = _roam_home + Vector3(randf_range(-roam.x, roam.x), 0.0, randf_range(-roam.y, roam.y))
		return
	position += flat.normalized() * minf(roam_speed * delta, flat.length())
	# A hop in the stride, so it reads as running, not sliding.
	position.y = _roam_home.y + absf(sin(Time.get_ticks_msec() * 0.012)) * 0.6


## A skeleton goes down in a heap of bones, then pulls itself back together.
func _collapse() -> void:
	_down = true
	Sparks.burst(self, global_position + Vector3(0, 0.8, 0), Color(0.9, 0.88, 0.8), 12, 6.0, 0.9, 0.5)
	Sfx.play(self, "smack", -2.0, randf_range(1.3, 1.6))
	var t := create_tween()
	t.tween_property(self, "scale", Vector3(_base_scale.x * 1.3, _base_scale.y * 0.25, _base_scale.z * 1.3), 0.2)
	get_tree().create_timer(rise_after, false).timeout.connect(func() -> void:
		if not is_instance_valid(self) or _dying:
			return
		var up := create_tween()
		up.tween_property(self, "scale", _base_scale, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		up.tween_callback(func() -> void: _down = false))


## A tall iron-rimmed shield with a skull boss, out front (-Z), and a spiked
## helm. The shield's back is to the goblin, so from behind you see him.
func _build_shield() -> void:
	var wood := Color(0.42, 0.16, 0.12)
	var iron := Color(0.54, 0.56, 0.6)
	var board := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(1.15, 1.7, 0.12)
	board.mesh = b
	board.position = Vector3(0, 0.85, -0.62)
	board.material_override = _mat(wood)
	add_child(board)
	for y: float in [0.05, 1.65]:
		_part(_box(Vector3(1.25, 0.1, 0.16)), Vector3(0, y, -0.62), iron)
	for x: float in [-0.6, 0.6]:
		_part(_box(Vector3(0.1, 1.7, 0.16)), Vector3(x, 0.85, -0.62), iron)
	_part(_sphere(), Vector3(0, 1.0, -0.7), Color(0.85, 0.82, 0.72), 0.32)
	_part(_cone(0.3, 0.3), Vector3(0, 1.62, 0), iron)
	_part(_cone(0.07, 0.4), Vector3(0, 1.9, 0), iron)


## Crypt archer: a skull with green eye-lights, a ribcage, bone limbs.
func _build_skeleton() -> void:
	var bone := skin
	_part(_sphere(), Vector3(0, 1.42, 0), bone, 0.46)                       # skull
	_part(_box(Vector3(0.26, 0.1, 0.22)), Vector3(0, 1.2, -0.04), bone)      # jaw
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = Color(0.55, 1.0, 0.6)
	for side: float in [-1.0, 1.0]:
		var e := MeshInstance3D.new()
		e.mesh = _sphere()
		e.scale = Vector3.ONE * 0.08
		e.position = Vector3(side * 0.09, 1.44, -0.2)
		e.material_override = eye
		add_child(e)
	_part(_box(Vector3(0.07, 0.6, 0.07)), Vector3(0, 0.9, 0), bone)        # spine
	for i in 4:                                                             # ribs
		_part(_box(Vector3(0.42 - i * 0.05, 0.05, 0.26)), Vector3(0, 1.08 - i * 0.11, 0), bone)
	_part(_box(Vector3(0.36, 0.1, 0.2)), Vector3(0, 0.58, 0), bone)         # pelvis
	for side: float in [-1.0, 1.0]:
		_part(_box(Vector3(0.06, 0.56, 0.06)), Vector3(side * 0.12, 0.28, 0), bone)
	_part(_box(Vector3(0.06, 0.5, 0.06)), Vector3(-0.3, 0.95, -0.12), bone, 0.0,
		Vector3(deg_to_rad(-40.0), 0, deg_to_rad(20.0)))
	_part(_box(Vector3(0.06, 0.45, 0.06)), Vector3(0.28, 0.95, 0.02), bone, 0.0,
		Vector3(0, 0, deg_to_rad(-30.0)))
	_part(_torus(0.42, 0.04), Vector3(-0.40, 1.05, -0.30), Color(0.3, 0.26, 0.2),
		0.0, Vector3(deg_to_rad(90.0), 0, 0))


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	return m
