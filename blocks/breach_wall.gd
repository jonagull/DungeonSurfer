extends Node3D
class_name BreachWall

## A cobblestone wall across the track with a blasted hole in it.
##
## Thread the hole: a speed boost and a callout. Miss it: you smash through
## the stone -- it bursts apart around you and it costs speed, but it never
## stops a run dead. There is no collision at all; the wall checks the player
## crossing its plane each tick, which cannot tunnel at any speed.
##
## Local space: +Z is the way the track runs, X across it, Y up. `hole` is the
## hole's centre in that space (x, y).

const CHUNK := 3.2

@export var width := 60.0
## The wall spans from `bottom` to `height` in local Y.
@export var bottom := -4.0
@export var height := 34.0
@export var hole := Vector2(0, 14)
@export var hole_radius := 8.0
@export var boost := 12.0
@export var smash_drain := 0.12
@export var tint := Color(0.42, 0.40, 0.42)

var _player: SurfPlayer
## INF until the first tick, so a wall built behind you never fires.
var _prev_z := INF
var _used := false
var _mm: MultiMesh
## Wall-local centre of each chunk, so a smash can knock out the ones it hit.
var _chunks: PackedVector3Array = []
var _ring: MeshInstance3D
var _rune: Node3D


func _ready() -> void:
	_build()


func _physics_process(_delta: float) -> void:
	if _used:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return
	var local := to_local(_player.global_position + Vector3(0.0, 0.9, 0.0))
	var crossed := _prev_z < 0.0 and local.z >= 0.0
	_prev_z = local.z
	if not crossed or absf(local.x) > width * 0.5 or local.y < bottom or local.y > height:
		return
	_used = true
	if Vector2(local.x, local.y).distance_to(hole) < hole_radius:
		_threaded()
	else:
		_smash(Vector3(local.x, local.y, 0.0))


func _threaded() -> void:
	var flat := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
	if flat.length() > 1.0:
		_player.velocity += flat.normalized() * boost
	_player.shake(0.4)
	_player.boost_fx(1.6)
	_player.heal(15.0 * _player.item("second_wind"))
	if _player.arsenal() != null:
		_player.arsenal().add_xp(5)
	var announcer := get_tree().get_first_node_in_group("announcer")
	if announcer != null:
		announcer.announce("THREADED!  +SPEED", Color(0.5, 1.0, 0.6))
	Sfx.play(self, "kill", -2.0, 1.8)


func _smash(at: Vector3) -> void:
	_player.take_hit(smash_drain, 5.0)
	_player.shake(0.7)
	Sfx.play(self, "thunder", -8.0, 2.2)
	Sfx.play(self, "crash", 0.0, 0.9)
	_knock_out(at, 7.0, 10)


## Shot the rune: the whole wall blows apart ahead of you. No speed cost.
func shatter() -> void:
	if _used:
		return
	_used = true
	if _rune != null:
		_rune.queue_free()
		_rune = null
	if _ring != null:
		_ring.queue_free()
	_knock_out(Vector3.ZERO, INF, 18)
	Sfx.play(self, "thunder", -6.0, 1.6)
	Sfx.play(self, "crash", 2.0, 0.8)
	Sfx.play(self, "boom", -4.0, 1.0)
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer
	if player != null:
		player.shake(0.35)
		player.heal(15.0 * player.item("second_wind"))
		if player.arsenal() != null:
			player.arsenal().add_xp(8)
			if player.item("rune_breaker") > 0:
				player.arsenal().nova_at(global_position + Vector3.UP * 4.0,
					18.0 + 6.0 * player.item("rune_breaker"))
	var announcer := get_tree().get_first_node_in_group("announcer")
	if announcer != null:
		announcer.announce("WALL BROKEN", Color(0.8, 0.6, 1.0))


func _knock_out(at: Vector3, radius: float, max_fly: int) -> void:
	var host := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var mat := Cobble.material(tint)
	var flying := 0
	for i in _chunks.size():
		var c := _chunks[i]
		if Vector2(c.x, c.y).distance_to(Vector2(at.x, at.y)) > radius:
			continue
		_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), c))
		# A handful of the knocked-out stones fly on with you and fall away.
		if flying < max_fly:
			flying += 1
			var rock := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3.ONE * CHUNK * 0.7
			rock.mesh = box
			rock.material_override = mat
			host.add_child(rock)
			rock.global_position = to_global(c)
			var fly := global_basis * Vector3(randf_range(-6, 6), randf_range(2, 9), randf_range(12, 24))
			var tw := rock.create_tween()
			tw.set_parallel(true)
			tw.tween_property(rock, "global_position", rock.global_position + fly + Vector3.DOWN * 18.0, 1.1)
			tw.tween_property(rock, "rotation", Vector3(randf() * 6, randf() * 6, randf() * 6), 1.1)
			tw.tween_property(rock, "scale", Vector3.ONE * 0.2, 1.1)
			tw.chain().tween_callback(rock.queue_free)


## Rough stones on a grid, jittered and turned, skipping a ragged hole.
func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(global_position) if is_inside_tree() else 1
	var xforms: Array[Transform3D] = []
	var cols := int(width / CHUNK)
	var rows := int((height - bottom) / CHUNK)
	for r in rows:
		for c in cols:
			# Brick bond: every other row shifted half a stone.
			var x := -width * 0.5 + (c + 0.5 + (0.5 if r % 2 else 0.0)) * CHUNK
			var y := bottom + (r + 0.5) * CHUNK
			var p := Vector2(x, y)
			var ragged := hole_radius + 1.2 * sin(atan2(p.y - hole.y, p.x - hole.x) * 5.0 + 1.3)
			if p.distance_to(hole) < ragged:
				continue
			var at := Vector3(x + rng.randf_range(-0.3, 0.3), y, rng.randf_range(-0.6, 0.6))
			var b := Basis.from_euler(Vector3(rng.randf_range(-0.15, 0.15),
				rng.randf_range(-0.2, 0.2), rng.randf_range(-0.15, 0.15)))
			b = b.scaled(Vector3.ONE * rng.randf_range(0.85, 1.05))
			xforms.append(Transform3D(b, at))
			_chunks.append(at)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	box.size = Vector3(CHUNK, CHUNK * 0.9, 2.6)
	_mm.mesh = box
	_mm.instance_count = xforms.size()
	for i in xforms.size():
		_mm.set_instance_transform(i, xforms[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = _mm
	inst.material_override = Cobble.material(tint)
	add_child(inst)
	# A faint glow ringing the hole, so you can read where it is from afar.
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = hole_radius - 0.4
	torus.outer_radius = hole_radius + 0.4
	ring.mesh = torus
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.7, 0.3)
	ring.material_override = glow
	ring.position = Vector3(hole.x, hole.y, -1.4)
	_ring = ring
	ring.rotation.x = PI * 0.5
	add_child(ring)
	_build_rune()


## A glowing rune on the near face, away from the hole. Shoot it (staff,
## shotgun or fire wave -- auto weapons ignore it) and the wall bursts open.
func _build_rune() -> void:
	var at := Vector2(-signf(hole.x + 0.01) * width * 0.22, (bottom + height) * 0.55)
	if at.distance_to(hole) < hole_radius + 4.0:
		at.y = minf(hole.y + hole_radius + 5.0, height - 3.0)
	_rune = Node3D.new()
	_rune.name = "Rune"
	_rune.set_script(preload("res://blocks/breach_rune.gd"))
	_rune.position = Vector3(at.x, at.y, -1.6)
	add_child(_rune)
