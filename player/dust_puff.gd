extends GPUParticles3D
class_name DustPuff

## A little burst of low-poly dust clouds at your feet: on a jump, an air-dash,
## and (bigger) on landing after real air time. Pure feedback -- it makes every
## hop feel like it pushed off something.
##
## Spawned into the world, not the player, so it stays where you jumped while
## you fly off. Frees itself when done.
##
## GPUParticles3D, not CPUParticles3D: the CPU version rendered nothing at all
## in this project (checked with a recorded frame), while the rain -- also
## GPU -- draws fine.

const LIFETIME := 0.55


static func spawn(from: Node3D, at: Vector3, size := 1.0, tint := Color(0.86, 0.84, 0.8)) -> void:
	if from == null or not from.is_inside_tree():
		return
	var host := from.get_tree().current_scene
	if host == null:
		host = from.get_tree().root
	var puff := DustPuff.new()
	puff.name = "DustPuff"
	puff._setup(size, tint)
	host.add_child(puff)
	puff.global_position = at + Vector3(0.0, 0.15, 0.0)
	puff.restart()
	puff.get_tree().create_timer(LIFETIME + 0.2).timeout.connect(puff.queue_free)


func _setup(size: float, tint: Color) -> void:
	one_shot = true
	explosiveness = 1.0
	amount = int(8 + 6 * size)
	lifetime = LIFETIME
	local_coords = false
	visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 6, 12))

	var key := [size, tint]
	if not _cache.has(key):
		_cache[key] = _build(size, tint)
	process_material = _cache[key][0]
	draw_pass_1 = _cache[key][1]


## Built once per look and reused: fresh GPU resources per puff hitched kills.
static var _cache := {}


static func _build(size: float, tint: Color) -> Array:
	var pm := ParticleProcessMaterial.new()
	# Born in a ring around the feet and pushed outward flat along the ground
	# (spread 180 + flatness 1 = every direction in the XZ plane), then
	# drifting up a little as it slows.
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3.UP
	pm.emission_ring_radius = 0.5
	pm.emission_ring_inner_radius = 0.3
	pm.emission_ring_height = 0.1
	pm.direction = Vector3(1.0, 0.0, 0.0)
	pm.spread = 180.0
	pm.flatness = 1.0
	pm.initial_velocity_min = 3.0 * size
	pm.initial_velocity_max = 5.0 * size
	pm.damping_min = 8.0
	pm.damping_max = 10.0
	pm.gravity = Vector3(0.0, 1.5, 0.0)
	pm.scale_min = 0.45 * size
	pm.scale_max = 0.85 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.5))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var curve_tex := CurveTexture.new()
	curve_tex.curve = curve
	pm.scale_curve = curve_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(tint, 0.8))
	fade.set_color(1, Color(tint, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	var cloud := SphereMesh.new()
	cloud.radius = 0.28
	cloud.height = 0.5
	cloud.radial_segments = 6
	cloud.rings = 3
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud.material = mat
	return [pm, cloud]
