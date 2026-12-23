extends Node3D
class_name FireWave

## Right mouse: a wall of fire rolls out ahead of you and burns everything it
## passes through. Your own spell, not an auto weapon: aimed by your view
## (flattened, so it hugs the track), on a cooldown shown on the HUD.

@export var cooldown := 4.0
@export var speed := 70.0
@export var reach := 70.0
@export var width := 16.0
@export var height := 7.0

var _player: SurfPlayer
var _timer := 0.0
## Live waves: [node, direction, travelled, already-burnt list].
var _waves: Array = []


## Latched in _input: a trackpad tap releases before the physics tick sees it.
var _queued := false
var _was_held := false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("spell"):
		_queued = true


func _ready() -> void:
	_player = get_parent() as SurfPlayer
	_bind_keys()


## Right mouse casts; zoom moves to the middle button and Z. Done here rather
## than in project.godot so an open editor can never write it back.
static func _bind_keys() -> void:
	if not InputMap.has_action("spell"):
		InputMap.add_action("spell")
		var rmb := InputEventMouseButton.new()
		rmb.button_index = MOUSE_BUTTON_RIGHT
		InputMap.action_add_event("spell", rmb)
		if InputMap.has_action("zoom"):
			InputMap.action_erase_events("zoom")
			var mmb := InputEventMouseButton.new()
			mmb.button_index = MOUSE_BUTTON_MIDDLE
			InputMap.action_add_event("zoom", mmb)
			var z := InputEventKey.new()
			z.physical_keycode = KEY_Z
			InputMap.action_add_event("zoom", z)


func reset() -> void:
	_timer = 0.0
	for w in _waves:
		(w[0] as Node).queue_free()
	_waves.clear()


## 0 when ready, 1 just cast.
func charge() -> float:
	return clampf(_timer / cooldown, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	_timer = maxf(_timer - delta, 0.0)
	# Fresh press of the right button, read from the hardware (see mouse_held).
	var held := SurfPlayer.mouse_held(MOUSE_BUTTON_MASK_RIGHT)
	if (_queued or (held and not _was_held)) and not get_tree().paused:
		cast()
	_queued = false
	_was_held = held
	_move(delta)


func cast() -> bool:
	if _timer > 0.0 or _player == null:
		return false
	_timer = cooldown * pow(0.9, _player.item("quick_cast"))
	var dir := -_player.get_aim_basis().z
	dir.y = 0.0
	if dir.length() < 0.1:
		dir = -_player.global_basis.z
	dir = dir.normalized()
	var wall := _build_wall()
	wall.top_level = true
	add_child(wall)
	wall.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP),
		_player.global_position + dir * 3.0 + Vector3.UP * 0.5)
	_waves.append([wall, dir, 0.0, []])
	_player.shake(0.3)
	Sfx.play(_player, "cast", 4.0, 0.7)
	Sfx.play(_player, "boom", -6.0, 1.3)
	return true


func _move(delta: float) -> void:
	for i in range(_waves.size() - 1, -1, -1):
		var w: Array = _waves[i]
		var wall := w[0] as Node3D
		var dir: Vector3 = w[1]
		# Rolls out at its own speed plus yours, so it always stays ahead.
		var flat := Vector3(_player.velocity.x, 0.0, _player.velocity.z)
		var step := (speed + maxf(flat.dot(dir), 0.0)) * delta
		wall.global_position += dir * step
		w[2] = float(w[2]) + step
		var t := float(w[2]) / reach
		# Grows as it goes, fades at the end.
		wall.scale = Vector3(lerpf(0.5, 1.2, t), lerpf(0.7, 1.0, t), 1.0)
		var row := 0
		var now := Time.get_ticks_msec() * 0.001
		for m in wall.get_children():
			if m is MultiMeshInstance3D:
				var mat := (m as GeometryInstance3D).material_override as StandardMaterial3D
				mat.albedo_color.a = clampf((1.0 - t) * 2.0, 0.0, 0.8)
				# Flicker: each row breathes at its own rate.
				(m as Node3D).scale.y = 1.0 + 0.18 * sin(now * (19.0 + 7.0 * row) + row * 1.7)
				row += 1
			elif m is GPUParticles3D:
				(m as GPUParticles3D).emitting = t < 0.85
		_burn(wall, w[3])
		if t >= 1.0:
			wall.queue_free()
			_waves.remove_at(i)


func _burn(wall: Node3D, burnt: Array) -> void:
	var half := width * 0.5 * wall.scale.x
	for node in get_tree().get_nodes_in_group("rune_targets"):
		var rune := node as Node3D
		if not is_instance_valid(rune):
			continue
		var lr := wall.to_local(rune.global_position) / wall.scale
		if absf(lr.x) * wall.scale.x < half and lr.y > -6.0 and lr.y < height + 20.0 and absf(lr.z) < 5.0:
			rune.die()
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e) or e in burnt or e.get("_dying") == true:
			continue
		var local := wall.to_local(e.global_position) / wall.scale
		# A slab a few metres thick: fast enough to tunnel past a goblin in a
		# tick otherwise, so it is checked as a box swept along the wave.
		if absf(local.x) * wall.scale.x < half and local.y > -6.0 and local.y < height + 8.0 \
				and absf(local.z) < 5.0:
			burnt.append(e)
			_player.set_meta("last_kill_at", e.global_position)
			e.die()


func _build_wall() -> Node3D:
	var wall := Node3D.new()
	# Three curved rows of flame tongues, front tallest.
	for row in 3:
		var tongues := MeshInstance3D.new()
		var mesh := PrismMesh.new()
		mesh.size = Vector3(width / 8.0, height * (1.0 - 0.22 * row), 1.2)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = 9
		for k in 9:
			var x := lerpf(-width * 0.5, width * 0.5, k / 8.0)
			# Bowed forward in the middle (-Z is forward), back rows behind.
			var back := 0.04 * x * x + row * 1.4
			var h := 0.8 + 0.2 * sin(k * 2.3 + row)
			mm.set_instance_transform(k, Transform3D(Basis().scaled(Vector3(1.0, h, 1.0)),
				Vector3(x, mesh.size.y * h * 0.5 - 0.5, back)))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = [Color(1.0, 0.85, 0.35), Color(1.0, 0.5, 0.12), Color(0.85, 0.2, 0.05)][row]
		mat.albedo_color.a = 0.8
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wall.add_child(mmi)
	# Embers lifting off the whole width as it rolls.
	var embers := Sparks.trail(wall, Color(1.0, 0.5, 0.12), 1.6, 90)
	embers.lifetime = 0.8
	var pm := embers.process_material as ParticleProcessMaterial
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(width * 0.5, height * 0.4, 1.0)
	pm.direction = Vector3.UP
	pm.spread = 25.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 8.0
	pm.gravity = Vector3(0, 4.0, 0)
	embers.position = Vector3(0, height * 0.4, 0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.2)
	light.light_energy = 6.0
	light.omni_range = 22.0
	light.position = Vector3(0, 3, 0)
	wall.add_child(light)
	return wall
