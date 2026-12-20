class_name EndlessDressing

## Set dressing for the endless track that has gameplay in it: the basement
## stairs at the start, boulders to dodge on pads, and the varied spots a chest
## can sit. Kept out of endless.gd so the generator stays about layout.
##
## Everything here takes its rolls from an rng it is handed. endless.gd passes
## its own _rock_rng / _loot_rng, never the track _rng, so none of this changes
## the track a seed builds.

const PLATFORM := preload("res://blocks/platform.tscn")
const ROCK := preload("res://blocks/rock.tscn")


## Stairs down from the courtyard gate into a vaulted basement passage that
## opens onto the first ramp. `x` is the passage's centre line, `floor_y` the
## landing level (the old start pad height), `rise` how far the stairs drop.
## The passage runs from z = -(stairs + landing) to z = 0.
static func basement(level: Node3D, x: float, floor_y: float, rise: float, stairs: float,
		landing: float, width: float, tint: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Basement"
	var z0 := -(stairs + landing)
	var head := 5.0   # clear height above the stairs and the landing

	# Landing at the bottom: the old start pad, now a short stone floor.
	var floor_pad: SurfPlatform = PLATFORM.instantiate()
	floor_pad.size = Vector3(width + 4.0, 3.0, landing)
	floor_pad.position = Vector3(x, floor_y, -landing * 0.5)
	floor_pad.color = tint
	floor_pad.cobble = true
	root.add_child(floor_pad)

	# Steps, for the look. You walk on one smooth slope under them (steps
	# have vertical edges a character cannot climb back up).
	var n := int(stairs / 1.0)
	var run := stairs / n
	var step_rise := rise / n
	var step_mat := Cobble.material(tint.darkened(0.08))
	for i in n:
		var h := rise - (i + 0.5) * step_rise
		var step := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(width, h + 2.0, run)
		step.mesh = box
		step.material_override = step_mat
		step.position = Vector3(x, floor_y + h - (h + 2.0) * 0.5, z0 + (i + 0.5) * run)
		root.add_child(step)
	var slope := atan2(rise, stairs)
	var ramp := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var slab := BoxShape3D.new()
	# Flush with the courtyard at the top (a lip there stops you dead), run
	# a little long at the bottom, into the landing.
	var hyp := sqrt(stairs * stairs + rise * rise)
	slab.size = Vector3(width, 0.4, hyp + 0.6)
	shape.shape = slab
	ramp.add_child(shape)
	var tilt := Basis(Vector3.RIGHT, slope)
	var mid := Vector3(x, floor_y + rise * 0.5, z0 + stairs * 0.5)
	ramp.transform = Transform3D(tilt, mid - tilt.y * 0.22 + tilt.z * 0.3)
	root.add_child(ramp)

	# Side walls the full length, and a ceiling that follows the stairs down
	# then runs flat over the landing. Real collision: this is a corridor.
	var wall_mat := tint.darkened(0.2)
	var top_y := floor_y + rise + head
	for side: float in [-1.0, 1.0]:
		var wall: SurfPlatform = PLATFORM.instantiate()
		wall.size = Vector3(2.0, rise + head + 3.0, stairs + landing)
		wall.position = Vector3(x + side * (width * 0.5 + 1.0), top_y, z0 + (stairs + landing) * 0.5)
		wall.color = wall_mat
		wall.cobble = true
		root.add_child(wall)
	var vault := MeshInstance3D.new()
	var vbox := BoxMesh.new()
	vbox.size = Vector3(width + 4.0, 1.5, sqrt(stairs * stairs + rise * rise))
	vault.mesh = vbox
	vault.material_override = Cobble.material(wall_mat)
	vault.transform = Transform3D(tilt, mid + Vector3.UP * (head + 0.75))
	root.add_child(vault)
	var lid := MeshInstance3D.new()
	var lbox := BoxMesh.new()
	lbox.size = Vector3(width + 4.0, 1.5, landing)
	lid.mesh = lbox
	lid.material_override = Cobble.material(wall_mat)
	lid.position = Vector3(x, floor_y + head + 0.75, -landing * 0.5)
	root.add_child(lid)

	# Torches down both walls: the only light once you are under the vault.
	var torches := 3
	for i in torches:
		var z := z0 + 3.0 + (stairs + landing - 6.0) * i / (torches - 1)
		var y := floor_y + rise * clampf(-(z - z0 - stairs) / stairs, 0.0, 1.0) + 3.0
		for side: float in [-1.0, 1.0]:
			root.add_child(level._sconce(Vector3(x + side * (width * 0.5 - 0.2), y, z),
				Vector3(-side, 0.0, 0.0)))

	return root


## Boulders on a flat pad. Leaves a clear lane down the pad at `lane_x` (pad
## space, metres from the centre) and the first `front_clear` metres open, so
## you always land and leave without a wall in the way, and keeps clear of
## anything in `avoid` (goblins, the chest). `at` is the pad's front-centre on
## its top face. Returns the rocks it placed.
static func rocks(piece: Node3D, rng: RandomNumberGenerator, at: Vector3, size: Vector2,
		count: int, lane_x: float, lane_half: float, avoid: Array[Vector3],
		front_clear := 10.0, back_clear := 4.0, tint := Color(0.42, 0.40, 0.38)) -> Array[Rock]:
	var placed: Array[Rock] = []
	var hw := size.x * 0.5 - 3.0
	for i in count * 6:
		if placed.size() >= count:
			break
		var r := rng.randf_range(0.8, 2.6)
		var p := Vector3(rng.randf_range(-hw + r, hw - r), 0.0,
			rng.randf_range(front_clear + r, size.y - back_clear - r))
		if absf(p.x - lane_x) < lane_half + r:
			continue
		var world := at + p
		var ok := true
		for q in avoid:
			if Vector2(world.x - q.x, world.z - q.z).length() < r + 3.0:
				ok = false
				break
		for other in placed:
			if other.position.distance_to(world) < r + other.radius + 1.5:
				ok = false
				break
		if not ok:
			continue
		var rock: Rock = ROCK.instantiate()
		rock.radius = r
		rock.rng_seed = rng.randi()
		rock.color = tint.lightened(rng.randf_range(-0.08, 0.08))
		rock.position = world
		rock.add_to_group("rock")
		piece.add_child(rock)
		placed.append(rock)
	return placed


## Where a chest goes on a big pad, and anything it needs built to sit there.
## Returns the chest position. `kind`:
##   "back"   -- at the back of the pad, the old default
##   "cover"  -- tucked behind an arc of boulders on one side
##   "ledge"  -- on top of two stone blocks you hop up
##   "ring"   -- in a ring of boulders with one gap
##   "roof"   -- on the ridge of the camp hut, grabbed on the way down
##               (the hut must already exist; give that chest a wide magnet)
static func chest_spot(kind: String, piece: Node3D, rng: RandomNumberGenerator, at: Vector3,
		size: Vector2, tint: Color) -> Vector3:
	var hw := size.x * 0.5
	match kind:
		"cover":
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var c := at + Vector3(side * hw * 0.45, 0.0, size.y * rng.randf_range(0.4, 0.6))
			for i in 4:
				var a := lerpf(-1.0, 1.0, i / 3.0)
				_rock(piece, rng, c + Vector3(-side * 3.5 * cos(a * 0.9), 0.0, 4.0 * sin(a * 0.9)) \
					+ Vector3(-side * 0.5, 0.0, 0.0), rng.randf_range(1.4, 2.0), tint)
			return c
		"ledge":
			var c := at + Vector3(rng.randf_range(-0.4, 0.4) * hw, 0.0, size.y * 0.65)
			for step: Array in [[Vector3(0, 1.1, -3.5), Vector3(6.0, 1.1, 3.0)],
					[Vector3(0, 2.2, 0.0), Vector3(6.0, 2.2, 4.0)]]:
				var block: SurfPlatform = PLATFORM.instantiate()
				block.size = step[1]
				block.position = c + (step[0] as Vector3)
				block.color = tint
				block.cobble = true
				piece.add_child(block)
			return c + Vector3(0.0, 2.2, 0.0)
		"ring":
			var c := at + Vector3(rng.randf_range(-0.3, 0.3) * hw, 0.0, size.y * rng.randf_range(0.45, 0.65))
			var gap := rng.randf() * TAU
			for i in 7:
				var a := gap + TAU * (i + 1) / 8.0
				_rock(piece, rng, c + Vector3(cos(a), 0.0, sin(a)) * 5.5, rng.randf_range(1.2, 1.8), tint)
			return c
		"roof":
			# The hut is a child of the camp, the camp a child of the piece.
			for camp in piece.get_children():
				if not String(camp.name).begins_with("Camp"):
					continue
				for hut in camp.get_children():
					if String(hut.name).begins_with("Hut"):
						# On the ridge of the roof (9.5 m): you take it swooping in
						# from the wave above, not from the ground.
						return (camp as Node3D).position + (hut as Node3D).position + Vector3(0.0, 9.9, 0.0)
			return at + Vector3(0.0, 0.0, size.y - 8.0)
		_:
			return at + Vector3(0.0, 0.0, size.y - 8.0)


static func _rock(piece: Node3D, rng: RandomNumberGenerator, p: Vector3, r: float, tint: Color) -> void:
	var rock: Rock = ROCK.instantiate()
	rock.radius = r
	rock.rng_seed = rng.randi()
	rock.color = tint.lightened(rng.randf_range(-0.08, 0.08))
	rock.position = p
	rock.add_to_group("rock")
	piece.add_child(rock)


## Giant pillars standing up through the faces of a wave: a slalom. Each one
## sits low or high on its face, alternating, so you weave over one and under
## the next. A vertical pillar blocks (r + body) / cos(face angle) of face on
## each side of its centre, and the open side always keeps at least CLEAR
## metres of face. Pillars skip spots within 7 m of anything in `avoid`.
## Returns the pillar centres, in piece space.
const PILLAR_CLEAR := 12.0

static func slalom(piece: Node3D, rng: RandomNumberGenerator, ramps: Array, length: float,
		avoid: Array[Vector3], tint: Color, face_angle: float, ceilings: Array = []) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var count := 2 + rng.randi() % 2
	var high := rng.randf() < 0.5
	for i in count:
		var ramp: SurfRamp = ramps[rng.randi() % ramps.size()]
		var r := rng.randf_range(3.0, 4.5)
		var half := (r + 1.5) / cos(deg_to_rad(face_angle))   # blocked face, each side
		var along := length * lerpf(0.3, 0.85, (i + rng.randf_range(0.3, 0.7)) / count)
		# A high pillar leaves the low part of the face open (go under it), a
		# low one the high part (go over). The open side gets CLEAR to CLEAR+3
		# metres; the other side is mostly shut.
		var open := PILLAR_CLEAR + rng.randf_range(0.0, 3.0)
		var up := open + half if high else ramp.width - open - half
		var at: Vector3 = ramp.surface_point(along, up)
		var ok := true
		for q in avoid:
			if Vector2(at.x - q.x, at.z - q.z).length() < r + 7.0:
				ok = false
				break
		if not ok:
			continue
		var base_y: float = ramp.bottom_point(along).y - 14.0
		var top_y: float = ramp.edge_point(along).y + 34.0
		# Cut short under anything that swings overhead (skiffs): each
		# ceiling is [z_min, z_max, y] in piece space.
		for c: Array in ceilings:
			if at.z + r > float(c[0]) and at.z - r < float(c[1]):
				top_y = minf(top_y, float(c[2]) - 2.0)
		if top_y < at.y + 6.0:
			continue
		piece.add_child(_pillar(Vector3(at.x, base_y, at.z), r, top_y - base_y, tint, up))
		out.append(at)
		high = not high
	return out


static func _pillar(base: Vector3, r: float, h: float, tint: Color, up: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Pillar"
	body.add_to_group("slalom_pillar")
	body.set_meta("radius", r)
	body.set_meta("up", up)
	body.position = base
	var shaft := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = r
	cyl.bottom_radius = r * 1.08
	cyl.height = h
	cyl.radial_segments = 8
	cyl.rings = 1
	shaft.mesh = cyl
	shaft.material_override = Cobble.material(tint)
	shaft.position.y = h * 0.5
	body.add_child(shaft)
	# A cap and a collar, so it reads as built, not as a rod.
	for ring: Array in [[h, 1.35, 1.6], [h * 0.62, 1.15, 0.9]]:
		var m := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = r * float(ring[1])
		c.bottom_radius = r * float(ring[1])
		c.height = float(ring[2])
		c.radial_segments = 8
		m.mesh = c
		m.material_override = Cobble.material(tint.darkened(0.25))
		m.position.y = float(ring[0])
		body.add_child(m)
	var shape := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = r
	cs.height = h
	shape.shape = cs
	shape.position.y = h * 0.5
	body.add_child(shape)
	return body
