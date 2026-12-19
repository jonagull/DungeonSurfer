extends SurfLevel
class_name SurfEndless

## An endless arcade track, generated from a seed while you ride.
##
## Same seed, same track: T replays it, while loading the level again (menu,
## M) rolls a new seed. Pieces are laid out by the rules in LEVELS.md -- ramps
## steeper than 45, a pad always butts the next ramp, single walls alternate,
## and the track keeps descending so speed can keep building.
##
## The one place in the game where geometry is generated at runtime: an endless
## track cannot be authored. Everything else stays a hand-editable scene.

const RAMP := preload("res://blocks/curved_ramp.tscn")
const PLATFORM := preload("res://blocks/platform.tscn")
const GOBLIN := preload("res://blocks/goblin_archer.tscn")
const DECOR := preload("res://blocks/decor.tscn")
const SKIFF := preload("res://blocks/skiff.tscn")
const CHEST := preload("res://blocks/chest.tscn")
const BRAZIER := preload("res://art/brazier.glb")
const ARCH := preload("res://art/arch.glb")

## Pale storm-washed stone on the castle top, dark wet stone in the dungeon.
const STONE_TOP := Color(0.80, 0.82, 0.85)
const STONE_DEEP := Color(0.46, 0.40, 0.35)

## 0 rolls a new seed every time the level loads.
@export var track_seed := 0
@export var ramp_angle := 50.0
@export var ramp_width := 42.0
## Pieces are built this far ahead of the player and freed this far behind.
## ponytail: float32 world coords, fine to ~50 km of track; add origin
## shifting if runs ever get that long.
@export var build_ahead := 1500.0
@export var keep_behind := 400.0
## How far below the lowest nearby surface counts as falling off.
@export var fall_margin := 15.0
## Metres below the start at which you are fully in the dungeon.
@export var descent_depth := 900.0
## Torches start here (depth 0..1) and get denser below.
@export var torch_depth := 0.15

var _rng := RandomNumberGenerator.new()
## Chests roll on their own generator, so adding or tuning them never changes
## the track a seed builds.
var _loot_rng := RandomNumberGenerator.new()
var _chests := 0
var _seed := 0
var _pieces: Array[Node3D] = []
var _count := 0
## Low edge of where the previous piece ended, and what it was.
var _end_z := 0.0
var _end_y := 0.0
var _prev := ""
var _last_single := ""
## Centre line of the track (x). It wanders wave to wave, so you steer instead
## of riding one straight line forever.
var _cx := 0.0
var _start_y := 0.0
## The first tower and skiff are guaranteed, so a new player meets both early.
var _met_tower := false
var _met_skiff := false
## Which way the track is currently turning (+1 right... in x, -1 the other
## way). Turns come in runs of the same direction, so they read as one long
## corner instead of a wobble.
var _turn_dir := 1.0


func _ready() -> void:
	_seed = track_seed if track_seed != 0 else randi_range(1, 99999)
	level_name = "Endless"
	blurb = "Seed %d -- how far can you get?" % _seed
	restart()


## Rebuild from the start of the same seed.
func restart() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_pieces.clear()
	checkpoints.clear()
	_rng.seed = _seed
	_loot_rng.seed = _seed * 7919 + 13
	_chests = 0
	_count = 0
	_end_z = 0.0
	_end_y = 0.0
	_prev = "pad"   # the start pad, so the first ramp butts against it
	_last_single = ""
	_cx = 0.0
	_met_tower = false
	_met_skiff = false
	_turn_dir = 1.0
	_start_pad()
	_extend(build_ahead)


func get_seed() -> int:
	return _seed


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var pz := player.global_position.z
	_extend(pz + build_ahead)
	while _pieces.size() > 1 and float(_pieces[0].get_meta("end_z")) < pz - keep_behind:
		_pieces.pop_front().queue_free()


## The "bottom" of the track at z: below this you have fallen off, so the
## player respawns. It is the lowest surface of the pieces around z, minus a
## margin -- so a long flight between ramps never counts as a fall, but
## dropping through the channel does, quickly.
## 0 on the castle top, 1 deep in the dungeon. Drives the atmosphere, the
## stone colour and where torches appear.
func depth_at(y: float) -> float:
	return clampf((_start_y - y) / descent_depth, 0.0, 1.0)


func kill_height(z: float) -> float:
	var low := INF
	for piece in _pieces:
		var z0 := float(piece.get_meta("z0"))
		var z1 := float(piece.get_meta("z1"))
		# 30 m of slack either side covers the gap between pieces, so a flight
		# from one ramp to the next is measured against the one you land on.
		if z < z0 - 30.0 or z > z1 + 30.0:
			continue
		low = minf(low, _profile_y(piece.get_meta("profile"), z))
	return low - fall_margin if low < INF else -INF


func _extend(to_z: float) -> void:
	while _end_z < to_z:
		_count += 1
		var piece := Node3D.new()
		piece.name = "Piece%d" % _count
		add_child(piece)
		# Difficulty climbs over the first ~40 pieces, then holds.
		var d := minf(_count / 40.0, 1.0)
		# Pads only after a two-wall wave: leaving a single wall you are still
		# drifting sideways and could miss a pad in the middle.
		if _count > 2 and _prev == "both" and _rng.randf() < 0.2:
			_pad(piece)
		else:
			_wave(piece, d)
		piece.set_meta("end_z", _end_z)
		_pieces.append(piece)


## The lowest surface line of a piece, as (z, y) points in increasing z. Used
## for the respawn floor.
func _mark(piece: Node3D, profile: PackedVector2Array) -> void:
	piece.set_meta("profile", profile)
	piece.set_meta("z0", profile[0].x)
	piece.set_meta("z1", profile[-1].x)
	piece.set_meta("y0", profile[0].y)


func _profile_y(profile: PackedVector2Array, z: float) -> float:
	if z <= profile[0].x:
		return profile[0].y
	for i in range(1, profile.size()):
		if z <= profile[i].x:
			var a := profile[i - 1]
			var b := profile[i]
			return lerpf(a.y, b.y, (z - a.x) / maxf(b.x - a.x, 0.001))
	return profile[-1].y


func _start_pad() -> void:
	var a := deg_to_rad(ramp_angle)
	var start_x := -9.0 - ramp_width * cos(a)
	var start_y := ramp_width * sin(a)
	_start_y = start_y
	var pad: SurfPlatform = PLATFORM.instantiate()
	pad.name = "StartPad"
	pad.size = Vector3(20.0, 3.0, 24.0)
	pad.position = Vector3(start_x - 4.0, start_y, -12.0)
	add_child(pad)
	checkpoints.append(Vector3(start_x + 2.0, start_y + 2.0, -10.0))


func _wave(piece: Node3D, d: float) -> void:
	var z := _end_z if _prev == "pad" else _end_z + 18.0
	var y := _end_y if _prev == "pad" else _end_y - _rng.randf_range(20.0, 30.0)
	var shape := _shape(d)
	# Ridge: a CS-style wedge, surfable on either side. Never right after a
	# pad (its face would be a wall in front of you), and the peak sits below
	# where the last wave ended so you drop onto a face, not into its end.
	var ridge := _count > 3 and _prev != "pad" and _rng.randf() < 0.3 + 0.2 * d
	if ridge:
		y -= ramp_width * sin(deg_to_rad(ramp_angle)) * 0.6
	# Turn: the wave sweeps sideways and the track carries on from there.
	# Runs of the same direction make a long corner; it flips now and then.
	var shift := 0.0
	if _count > 3 and _rng.randf() < 0.35 + 0.3 * d:
		if _rng.randf() < 0.3:
			_turn_dir = -_turn_dir
		shift = _turn_dir * _rng.randf_range(25.0, 45.0 + 35.0 * d)
	var length: float = shape.length
	var gap := _rng.randf_range(7.0, 8.0 + 3.0 * d)
	# Weave: each wave starts a little left or right of the last. Never after a
	# pad (the pad butts the ramp), and only once you have the hang of it.
	if _prev != "pad" and _count > 2:
		_cx += _rng.randf_range(-1.0, 1.0) * (8.0 + 16.0 * d)
	var cx := _cx
	piece.set_meta("cx", cx)
	piece.set_meta("shape", shape.name)

	var walls := "both"
	# Single walls rely on you drifting the right way, so not on a ridge, a
	# turn, or after a ridge (you may come off either face).
	if ridge:
		walls = "ridge"
		_last_single = ""
	elif _count > 3 and shift == 0.0 and _prev != "ridge" and _rng.randf() < 0.25 + 0.35 * d:
		# Riding a left wall slides you right, so the next single must be the
		# right wall, and vice versa. Get it backwards and the ramp throws you
		# away from the one you are meant to land on.
		walls = {"left": "right", "right": "left"}.get(_last_single, "left")
		_last_single = walls
	else:
		_last_single = ""

	if ridge:
		gap = 0.5
	shape.shift = shift
	shape.ridge = ridge
	piece.set_meta("ridge", ridge)
	var ramps: Array[SurfRamp] = []
	if walls != "right":
		ramps.append(_ramp(piece, Vector3(cx, y, z), shape, gap, SurfRamp.LEFT_WALL))
	if walls != "left":
		ramps.append(_ramp(piece, Vector3(cx, y, z), shape, gap, SurfRamp.RIGHT_WALL))
	var ridden: SurfRamp = ramps[0]
	# Respawn just inboard of the ramp's top edge, measured on the actual
	# curved surface rather than estimated.
	checkpoints.append(to_global(ridden.surface_point(15.0, ramp_width - 4.0, 3.0)))

	_enemies(piece, ramps, length, d)
	# A chest on the ramp face, mid-height, where you ride. The first comes
	# early so a run shows what they are.
	if (_count == 3 and _chests == 0) or (_count > 3 and _loot_rng.randf() < 0.15):
		var along := _loot_rng.randf_range(0.35, 0.65) * length
		_chest(piece, ridden.surface_point(along, ramp_width * 0.45, 2.0))

	var decor: SurfDecor = DECOR.instantiate()
	decor.count = 6
	decor.rng_seed = _rng.randi()
	decor.inner_x = gap + ramp_width + 40.0
	decor.outer_x = gap + ramp_width + 170.0
	decor.extent = Vector3(0.0, 120.0, length)
	decor.position = Vector3(cx, y, z)
	decor.color = Color(0.30, 0.33, 0.38).lerp(Color(0.09, 0.08, 0.08), depth_at(y))
	piece.add_child(decor)

	_torches(piece, ramps, length, depth_at(y))
	_arch(piece, ramps, depth_at(y))

	_end_z = z + length
	_end_y = y - float(shape.drop)
	_cx = cx + shift
	_prev = walls
	# The respawn floor follows the low edge of the curve, dip and all -- the
	# lower of the walls at each z. On a turn the walls' low edges sit at
	# different z (the cross-section is square to the curve, not to +Z), and
	# on a ridge they are 50 m apart, so one wall alone is not enough.
	var edges: Array[PackedVector2Array] = []
	var steps := int(ceil(length / 2.5))
	var z0 := INF
	var z1 := -INF
	for ramp in ramps:
		var line := PackedVector2Array()
		for i in steps + 1:
			var p: Vector3 = ramp.bottom_point(length * i / steps)
			line.append(Vector2(p.z, p.y))
		edges.append(line)
		z0 = minf(z0, line[0].x)
		z1 = maxf(z1, line[-1].x)
	var profile := PackedVector2Array()
	var zs := int(ceil((z1 - z0) / 2.5))
	for i in zs + 1:
		var pz := lerpf(z0, z1, float(i) / zs)
		var low := INF
		for line in edges:
			low = minf(low, _profile_y(line, pz))
		profile.append(Vector2(pz, low))
	_mark(piece, profile)


## Same layout as Castle Approach: the pad catches you falling off the ramp,
## and its far end butts directly against the next ramp so a player who stops
## on it is never stranded.
func _pad(piece: Node3D) -> void:
	var length := 22.0
	var width := 24.0
	var z := _end_z + 12.0
	var top := _end_y - 22.0
	var cx := _cx
	piece.set_meta("cx", cx)
	var pad: SurfPlatform = PLATFORM.instantiate()
	pad.size = Vector3(width, 3.0, length)
	pad.color = Color(0.62, 0.58, 0.52).lerp(Color(0.24, 0.2, 0.17), depth_at(top))
	pad.position = Vector3(cx, top, z + length * 0.5)
	piece.add_child(pad)
	checkpoints.append(Vector3(cx - width * 0.25, top + 2.0, z + 5.0))

	# One goblin always, sometimes a second: a pad is a breather, not a gift.
	for i in (2 if _rng.randf() < 0.4 else 1):
		var goblin: Node3D = GOBLIN.instantiate()
		goblin.position = Vector3(cx + _rng.randf_range(-1.0, 1.0) * (width * 0.5 - 4.0), top,
			z + length - 4.0 - 8.0 * i)
		piece.add_child(goblin)
	if _loot_rng.randf() < 0.5:
		_chest(piece, Vector3(cx + _loot_rng.randf_range(-6.0, 6.0), top, z + length * 0.5))

	_end_z = z + length
	_end_y = top - 22.0
	_prev = "pad"
	_mark(piece, PackedVector2Array([Vector2(z, top), Vector2(z + length, top)]))


func _ramp(piece: Node3D, pos: Vector3, shape: Dictionary, gap: float, side: int) -> SurfRamp:
	var ramp: SurfCurvedRamp = RAMP.instantiate()
	ramp.position = pos
	ramp.angle = ramp_angle
	ramp.width = ramp_width
	ramp.length = shape.length
	ramp.drop = shape.drop
	ramp.dip = shape.dip
	ramp.dips = shape.dips
	ramp.kick = shape.kick
	ramp.bend = shape.bend
	ramp.shift = shape.get("shift", 0.0)
	ramp.ridge = shape.get("ridge", false)
	ramp.gap = gap
	ramp.side = side
	ramp.material_override_color = STONE_TOP.lerp(STONE_DEEP, depth_at(pos.y))
	piece.add_child(ramp)
	return ramp


## Roll a wave shape. Banana: dive, build speed, get thrown out of the upturn.
## Bend: the same, bowing sideways so you carve a corner. Rollercoaster: two
## dips on one long wave. Tuned in the Wave Shape Lab artifact; the first two
## waves are a gentle banana so you can learn the motion.
func _shape(d: float) -> Dictionary:
	var shape := {"name": "banana", "length": 140.0, "drop": 14.0, "dip": 14.0,
		"dips": 1, "kick": 0.55, "bend": 0.0}
	if _count <= 2:
		return shape
	var r := _rng.randf()
	if r < 0.45:
		shape.length = _rng.randf_range(130.0, 170.0)
		shape.drop = _rng.randf_range(12.0, 16.0)
		shape.dip = _rng.randf_range(18.0, 24.0) + 8.0 * d
		shape.kick = _rng.randf_range(0.55, 0.65)
	elif r < 0.75:
		shape.name = "bend"
		shape.length = _rng.randf_range(140.0, 180.0)
		shape.drop = _rng.randf_range(12.0, 16.0)
		shape.dip = _rng.randf_range(16.0, 22.0) + 8.0 * d
		shape.kick = _rng.randf_range(0.55, 0.65)
		shape.bend = (1.0 if _rng.randf() < 0.5 else -1.0) * (_rng.randf_range(16.0, 24.0) + 8.0 * d)
	else:
		shape.name = "coaster"
		shape.length = _rng.randf_range(190.0, 230.0)
		shape.drop = _rng.randf_range(16.0, 22.0)
		shape.dip = _rng.randf_range(14.0, 18.0) + 5.0 * d
		shape.dips = 2
		shape.kick = _rng.randf_range(0.5, 0.6)
	return shape


## Tower goblins and skiffs for one wave. Every roll comes from _rng, so the
## same seed still builds the same enemies.
func _enemies(piece: Node3D, ramps: Array[SurfRamp], length: float, d: float) -> void:
	var towers := 0
	if _count >= 3 and not _met_tower:
		towers = 1
	elif _count >= 3:
		if _rng.randf() < 0.65 + 0.3 * d:
			towers += 1
		if _rng.randf() < 0.35 + 0.35 * d:
			towers += 1
		if _rng.randf() < 0.4 * d:
			towers += 1
		# d caps at piece 40, but enemy count keeps climbing after it: one
		# extra roll from piece 41, another every 30 pieces, up to 3.
		if _count > 40:
			for i in mini(1 + (_count - 40) / 30, 3):
				if _rng.randf() < 0.5:
					towers += 1
	# Spread along the ramp, at least 40 m apart: split the usable length into
	# equal slots and jitter inside each.
	var usable := length - 40.0
	# Short waves fit fewer towers: keep them 30 m apart.
	towers = mini(towers, 1 + int(maxf(usable, 0.0) / 30.0))
	var slot := usable / maxi(towers, 1)
	for i in towers:
		var along := 20.0 + slot * i + _rng.randf_range(0.0, maxf(slot - 30.0, 0.0))
		var ramp: SurfRamp = ramps[_rng.randi() % ramps.size()]
		_tower(piece, ramp, along)

	_met_tower = _met_tower or towers > 0
	var want_skiff := _count > 5 and (not _met_skiff or _rng.randf() < 0.35 + 0.35 * d)
	if want_skiff:
		_met_skiff = true
		var ramp: SurfRamp = ramps[0]
		var skiff: Skiff = SKIFF.instantiate()
		skiff.goblins = 1 + _rng.randi() % 2
		skiff.speed = _rng.randf_range(0.4, 0.8)
		skiff.phase = _rng.randf_range(0.0, TAU)
		var mid := _top_edge(ramp, length * 0.5)
		var centre: Vector3 = (ramp as SurfCurvedRamp).centre_point(length * 0.5)
		skiff.position = Vector3(centre.x, mid.y + _rng.randf_range(20.0, 30.0), mid.z)
		# Swing no wider than the channel, so it stays over the ride.
		skiff.travel = minf(30.0, absf(mid.x - centre.x) - 6.0)
		if ramp is SurfCurvedRamp and (ramp as SurfCurvedRamp).ridge:
			# Over a ridge the top edge is the centre: swing out over the faces.
			skiff.travel = 20.0
		piece.add_child(skiff)


## A pillar outboard of a ramp's top edge with a goblin on top, high enough to
## shoot down onto the rider and far enough out never to block the surf line.
func _tower(piece: Node3D, ramp: SurfRamp, along: float) -> void:
	var edge := _top_edge(ramp, along)
	var rim := _outer_rim(ramp, along)
	var out := -1.0 if ramp.side == SurfRamp.LEFT_WALL else 1.0
	var top := edge.y + _rng.randf_range(8.0, 15.0)
	var pillar: SurfPlatform = PLATFORM.instantiate()
	pillar.size = Vector3(6.0, 40.0, 6.0)
	pillar.color = Color(0.36, 0.38, 0.42).lerp(Color(0.16, 0.14, 0.13), depth_at(top))
	pillar.position = Vector3(rim.x + out * 12.0, top, edge.z)
	pillar.add_to_group("tower")
	piece.add_child(pillar)
	# A sibling, not a child: SurfPlatform clears its own children on rebuild.
	var goblin: Node3D = GOBLIN.instantiate()
	goblin.position = pillar.position
	piece.add_child(goblin)


## Where a ramp's top (outer) edge is, `along` metres down it, in piece space.
func _top_edge(ramp: SurfRamp, along: float) -> Vector3:
	return ramp.edge_point(along)


## The edge furthest out from the track centre: the top edge of a channel
## wall, the low edge of a ridge. Towers and torches stand outside it.
func _outer_rim(ramp: SurfRamp, along: float) -> Vector3:
	if ramp is SurfCurvedRamp and (ramp as SurfCurvedRamp).ridge:
		return ramp.bottom_point(along)
	return ramp.edge_point(along)


## Braziers along the ramps' top edges once you are underground: they light
## the stone and mark the edge you are riding toward. Spacing tightens with
## depth. Cosmetic only: no collision, no rng, so the seed is untouched.
func _torches(piece: Node3D, ramps: Array[SurfRamp], length: float, d: float) -> void:
	if d < torch_depth:
		return
	var spacing := lerpf(60.0, 32.0, clampf((d - torch_depth) / 0.5, 0.0, 1.0))
	for ramp in ramps:
		var out := -1.0 if ramp.side == SurfRamp.LEFT_WALL else 1.0
		var along := 10.0
		while along < length - 5.0:
			var at := _outer_rim(ramp, along) + Vector3(out * 2.5, 0.0, 0.0)
			piece.add_child(_brazier(at))
			along += spacing


func _brazier(at: Vector3) -> Node3D:
	var torch := Node3D.new()
	torch.position = at
	var model: Node3D = BRAZIER.instantiate()
	model.scale = Vector3.ONE * 1.6
	torch.add_child(model)
	var flame := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.9
	sphere.height = 1.8
	flame.mesh = sphere
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.62, 0.25)
	flame.material_override = fmat
	flame.position = Vector3(0.0, 4.8, 0.0)
	torch.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 7.0
	light.omni_range = 48.0
	light.omni_attenuation = 1.1
	light.position = Vector3(0.0, 6.0, 0.0)
	torch.add_child(light)
	return torch


## A castle arch spanning the channel at the start of some deep waves -- the
## gateways down into the keep. Purely visual and too tall to touch.
func _arch(piece: Node3D, ramps: Array[SurfRamp], d: float) -> void:
	if d < 0.3 or _count % 4 != 0:
		return
	var left := _outer_rim(ramps[0], 4.0)
	var right := _outer_rim(ramps[-1], 4.0)
	var cx: float = piece.get_meta("cx", 0.0)
	# Wide enough for its legs to stand outside both top edges.
	var span := maxf(absf(left.x - cx), absf(right.x - cx)) * 2.0 + 10.0
	var arch: Node3D = ARCH.instantiate()
	var k := span / 12.6
	arch.scale = Vector3(k, k, k * 0.6)
	arch.position = Vector3(cx, minf(left.y, right.y) - 20.0, left.z)
	piece.add_child(arch)


## Luck climbs with the run: chests deep in the dungeon roll better.
func _chest(piece: Node3D, at: Vector3) -> void:
	var chest: Chest = CHEST.instantiate()
	chest.position = at
	chest.luck = clampf(_count / 120.0, 0.0, 0.8)
	chest.add_to_group("chest")
	piece.add_child(chest)
	_chests += 1
