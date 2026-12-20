class_name Cobble

## Low-poly cobblestone without any texture files: a cellular (Voronoi) noise
## gives stones with mortar lines between them, as both colour and bumps, laid
## on in world space (triplanar) so every wall, roof and block lines up and
## nothing needs UVs. Generated once and shared by every material.

static var _albedo: NoiseTexture2D
static var _normal: NoiseTexture2D


## `scale`: texture repeats per metre. 0.06 gives stones of about a metre.
static func material(tint: Color, scale := 0.06) -> StandardMaterial3D:
	if _albedo == null:
		_build()
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = _albedo
	m.normal_enabled = true
	m.normal_texture = _normal
	m.normal_scale = 1.4
	m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	return m


static func _build() -> void:
	var cells := FastNoiseLite.new()
	cells.noise_type = FastNoiseLite.TYPE_CELLULAR
	cells.frequency = 0.035
	cells.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
	# Distance to the second-nearest point minus the nearest: ~0 on the seams
	# between stones, high in their middles -- mortar lines for free.
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.32, 0.30, 0.29))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	ramp.set_offset(0, 0.04)
	ramp.set_offset(1, 0.22)
	_albedo = NoiseTexture2D.new()
	_albedo.width = 512
	_albedo.height = 512
	_albedo.seamless = true
	_albedo.noise = cells
	_albedo.color_ramp = ramp
	_normal = NoiseTexture2D.new()
	_normal.width = 512
	_normal.height = 512
	_normal.seamless = true
	_normal.as_normal_map = true
	_normal.bump_strength = 10.0
	_normal.noise = cells
