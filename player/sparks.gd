extends GPUParticles3D
class_name Sparks

## Glowing particle effects: a one-shot burst of sparks (hits, kills, novas)
## and a continuous ember trail (the staff fireball, the fire wave).
##
## GPU particles: CPUParticles3D drew nothing in this project (see DustPuff).
## Additive and unshaded, so they glow against the dark keep without lights.

## One-shot burst at `at`. Frees itself.
static func burst(from: Node, at: Vector3, tint: Color, count := 14, speed := 9.0,
		size := 1.0, life := 0.5, gravity := -9.0) -> void:
	if from == null or not from.is_inside_tree():
		return
	var host := from.get_tree().current_scene
	if host == null:
		host = from.get_tree().root
	var s := Sparks.new()
	s.name = "Sparks"
	s.one_shot = true
	s.explosiveness = 0.95
	s.amount = maxi(count, 1)
	s.lifetime = life
	s._setup(tint, size, speed, gravity, 180.0)
	host.add_child(s)
	s.global_position = at
	s.restart()
	s.get_tree().create_timer(life + 0.3).timeout.connect(s.queue_free)


## A trail that keeps emitting while its parent moves. Embers peel off and
## stay in the world (`local_coords` off), so a moving parent draws a streak.
static func trail(parent: Node3D, tint: Color, size := 1.0, rate := 40) -> Sparks:
	var s := Sparks.new()
	s.name = "Trail"
	s.amount = rate
	s.lifetime = 0.45
	s._setup(tint, size, 1.5, 2.0, 180.0)
	parent.add_child(s)
	return s


func _setup(tint: Color, size: float, speed: float, gravity: float, spread_deg: float) -> void:
	local_coords = false
	visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = spread_deg
	pm.initial_velocity_min = speed * 0.4
	pm.initial_velocity_max = speed
	pm.gravity = Vector3(0.0, gravity, 0.0)
	pm.damping_min = 2.0
	pm.damping_max = 4.0
	pm.scale_min = 0.6 * size
	pm.scale_max = 1.2 * size
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 1.0))
	curve.add_point(Vector2(1.0, 0.0))
	var curve_tex := CurveTexture.new()
	curve_tex.curve = curve
	pm.scale_curve = curve_tex
	# White-hot at birth, cooling to the tint, then gone.
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.97, 0.85, 1.0))
	ramp.add_point(0.25, Color(tint, 1.0))
	ramp.set_color(ramp.get_point_count() - 1, Color(tint.darkened(0.4), 0.0))
	var ramp_tex := GradientTexture1D.new()
	ramp_tex.gradient = ramp
	pm.color_ramp = ramp_tex
	process_material = pm

	var spark := SphereMesh.new()
	spark.radius = 0.09
	spark.height = 0.18
	spark.radial_segments = 4
	spark.rings = 2
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark.material = mat
	draw_pass_1 = spark
