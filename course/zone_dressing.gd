class_name ZoneDressing

## Scenery that makes each zone (course/zones.gd) look like itself. Visual
## only: no collision, no _rng, so a seed builds the same track whatever the
## dressing does. Variation comes from position hashes instead.

static var _mats := {}


## Per canyon segment, called from Endless._canyon. `face` is a point on the
## wall's inner face, `out` points away from the track, `run` along it,
## `centre` the track centre here and `roof_y` the underside of the vault.
static func segment(piece: Node3D, zone: String, seg: int, face: Vector3, out: Vector3,
		run: Vector3, centre: Vector3, roof_y: float) -> void:
	var h := _hash(face.x * 0.37 + face.z * 0.11 + seg)
	var look := Basis.looking_at(run, Vector3.UP) if run.length() > 0.01 else Basis()
	match zone:
		"forge":
			# Furnace mouths in the walls: an iron frame round a deep glow.
			if seg % 2 == 0:
				var at := face + Vector3.UP * (3.0 + 5.0 * h)
				_box(piece, at, Vector3(1.4, 6.0, 8.0), look, _flat(Color(0.12, 0.10, 0.10)))
				_box(piece, at - out * 0.3, Vector3(1.0, 3.6, 5.6), look, _glow(Color(1.0, 0.32, 0.06), 1.8))
		"ice":
			# Crystal clusters out of the wall foot, icicles off the vault.
			for k in 3:
				var hk := _hash(h * 91.0 + k)
				var c := _prism(piece, face - out * (1.0 + 3.0 * hk) + Vector3.UP * (-6.0 + 4.0 * hk),
					1.0 + hk * 1.6, 6.0 + hk * 10.0, _glow(Color(0.55, 0.85, 1.0), 0.9, 0.75))
				c.rotation = Vector3(-0.4 * (hk - 0.5), hk * TAU, 0.35 * (k - 1))
			if roof_y < INF:
				for k in 4:
					var hk := _hash(h * 53.0 + k * 7.0)
					var at := face.lerp(centre, 0.15 + 0.7 * hk)
					at.y = roof_y
					var len := 5.0 + 11.0 * _hash(hk * 31.0)
					var icicle := _prism(piece, at - Vector3.UP * len * 0.5, 0.9 + hk, len,
						_glow(Color(0.8, 0.93, 1.0), 0.25, 0.85))
					icicle.rotation.x = PI   # point down
		"crypt":
			# Gravestones and sarcophagi along the wall, candles on top.
			var stone := _flat(Color(0.30, 0.31, 0.33))
			var at := face - out * 3.0 - Vector3.UP * 8.0
			if h < 0.5:
				_box(piece, at + Vector3.UP * 3.0, Vector3(1.2, 6.0, 3.6), look, stone)
			else:
				_box(piece, at + Vector3.UP * 1.2, Vector3(3.5, 2.4, 7.0), look, stone)
			for k in 3:
				var hk := _hash(h * 17.0 + k)
				var candle := at + Vector3.UP * (6.2 if h < 0.5 else 2.6) + look.z * (hk - 0.5) * 3.0
				_box(piece, candle, Vector3(0.3, 0.8, 0.3), look, _flat(Color(0.85, 0.85, 0.75)))
				_box(piece, candle + Vector3.UP * 0.6, Vector3(0.25, 0.35, 0.25), look,
					_glow(Color(0.5, 1.0, 0.6), 2.5))
			if seg % 4 == 0:
				_light(piece, at + Vector3.UP * 5.0 - out * 3.0, Color(0.4, 1.0, 0.5), 3.0, 30.0)
		"warcamp":
			# A palisade of sharpened logs in front of the wall, a skull on a pike.
			var wood := _flat(Color(0.36, 0.24, 0.14))
			var tip := _flat(Color(0.28, 0.19, 0.11))
			for k in 4:
				var hk := _hash(h * 29.0 + k)
				var p := face - out * 2.0 + look.z * (k - 1.5) * 4.5 - Vector3.UP * 6.0
				var tall := 9.0 + 5.0 * hk
				var log := _cylinder(piece, p + Vector3.UP * tall * 0.5, 0.8, 0.8, tall, wood)
				log.rotation.z = (hk - 0.5) * 0.2
				_cylinder(piece, p + Vector3.UP * (tall + 1.0), 0.0, 0.8, 2.0, tip)
			if seg % 3 == 0:
				var pike := face - out * 6.0 - Vector3.UP * 6.0
				_cylinder(piece, pike + Vector3.UP * 6.0, 0.15, 0.15, 12.0, wood)
				var skull := MeshInstance3D.new()
				var s := SphereMesh.new()
				s.radius = 0.7
				s.height = 1.3
				skull.mesh = s
				skull.material_override = _flat(Color(0.88, 0.84, 0.74))
				skull.position = pike + Vector3.UP * 12.4
				piece.add_child(skull)


## Once per wave: what lies far below the channel. `line` is the track centre
## line (track space), `low` the lowest surface of the piece.
static func below(piece: Node3D, zone: String, line: PackedVector3Array, low: float) -> void:
	if zone != "forge" or line.size() < 2:
		return
	# A lava river under the whole wave: you see it glowing as you fly, and
	# it is what you fall into.
	var lava := _glow(Color(1.0, 0.38, 0.06), 2.2)
	var crust := _glow(Color(0.55, 0.12, 0.03), 0.8)
	for i in line.size() - 1:
		var a := line[i]
		var b := line[i + 1]
		var mid := (a + b) * 0.5
		mid.y = low - 20.0
		var run := Vector3(b.x - a.x, 0.0, b.z - a.z)
		var look := Basis.looking_at(run.normalized(), Vector3.UP) if run.length() > 0.01 else Basis()
		_box(piece, mid, Vector3(90.0, 1.0, run.length() + 2.0), look, lava)
		_box(piece, mid + Vector3.UP * 0.6 + look.x * (_hash(mid.z) - 0.5) * 60.0,
			Vector3(14.0, 0.8, run.length() * 0.6), look, crust)
		if i % 3 == 1:
			_light(piece, mid + Vector3.UP * 8.0, Color(1.0, 0.45, 0.12), 6.0, 70.0)


static func _hash(x: float) -> float:
	var s := sin(x * 12.9898 + 78.233) * 43758.5453
	return s - floorf(s)


static func _box(parent: Node3D, at: Vector3, size: Vector3, basis: Basis, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	m.mesh = box
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.basis = basis
	m.position = at
	parent.add_child(m)
	return m


static func _cylinder(parent: Node3D, at: Vector3, top: float, bottom: float, height: float,
		mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = height
	c.radial_segments = 6
	c.rings = 1
	m.mesh = c
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.position = at
	parent.add_child(m)
	return m


## A pointed six-sided crystal / icicle, tip up.
static func _prism(parent: Node3D, at: Vector3, radius: float, height: float, mat: Material) -> MeshInstance3D:
	return _cylinder(parent, at, 0.0, radius, height, mat)


static func _light(parent: Node3D, at: Vector3, color: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = reach
	l.omni_attenuation = 1.3
	l.position = at
	parent.add_child(l)


static func _flat(c: Color) -> StandardMaterial3D:
	var key := "f" + c.to_html()
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		_mats[key] = m
	return _mats[key]


## Emissive. `alpha` < 1 makes it see-through (ice).
static func _glow(c: Color, energy: float, alpha := 1.0) -> StandardMaterial3D:
	var key := "g%s%.2f%.2f" % [c.to_html(), energy, alpha]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(c, alpha)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
		m.roughness = 0.2
		if alpha < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mats[key] = m
	return _mats[key]
