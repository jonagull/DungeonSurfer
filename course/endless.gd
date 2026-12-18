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

const RAMP := preload("res://blocks/ramp.tscn")
const PLATFORM := preload("res://blocks/platform.tscn")
const GOBLIN := preload("res://blocks/goblin_archer.tscn")
const DECOR := preload("res://blocks/decor.tscn")
const SKIFF := preload("res://blocks/skiff.tscn")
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
	_count = 0
	_end_z = 0.0
	_end_y = 0.0
	_prev = "pad"   # the start pad, so the first ramp butts against it
	_last_single = ""
	_cx = 0.0
	_met_tower = false
	_met_skiff = false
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
		var t := clampf((z - z0) / maxf(z1 - z0, 0.001), 0.0, 1.0)
		low = minf(low, lerpf(float(piece.get_meta("y0")), float(piece.get_meta("y1")), t))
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


## The lowest surface line of a piece: from (z0, y0) to (z1, y1). Used for the
## respawn floor.
func _mark(piece: Node3D, z0: float, y0: float, z1: float, y1: float) -> void:
	piece.set_meta("z0", z0)
	piece.set_meta("y0", y0)
	piece.set_meta("z1", z1)
	piece.set_meta("y1", y1)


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
	# Two kinds of wave. Cruise: long and gentle, where you work the strafe.
	# Drop: short and steep, where gravity hands you speed for free.
	var drop := _count > 2 and _rng.randf() < 0.3
	var length := _rng.randf_range(50.0, 90.0) if drop else _rng.randf_range(70.0, 150.0)
	var pitch := deg_to_rad(_rng.randf_range(14.0, 20.0) if drop
		else _rng.randf_range(3.0, 6.0 + 6.0 * d))
	var gap := _rng.randf_range(7.0, 8.0 + 3.0 * d)
	# Weave: each wave starts a little left or right of the last. Never after a
	# pad (the pad butts the ramp), and only once you have the hang of it.
	if _prev != "pad" and _count > 2:
		_cx += _rng.randf_range(-1.0, 1.0) * (8.0 + 16.0 * d)
	var cx := _cx
	piece.set_meta("cx", cx)

	var walls := "both"
	if _count > 3 and _rng.randf() < 0.25 + 0.35 * d:
		# Riding a left wall slides you right, so the next single must be the
		# right wall, and vice versa. Get it backwards and the ramp throws you
		# away from the one you are meant to land on.
		walls = {"left": "right", "right": "left"}.get(_last_single, "left")
		_last_single = walls
	else:
		_last_single = ""

	var ramps: Array[SurfRamp] = []
	if walls != "right":
		ramps.append(_ramp(piece, Vector3(cx - gap, y, z), pitch, length, SurfRamp.LEFT_WALL))
	if walls != "left":
		ramps.append(_ramp(piece, Vector3(cx + gap, y, z), pitch, length, SurfRamp.RIGHT_WALL))
	var ridden: SurfRamp = ramps[0]
	# Respawn just inboard of the ramp's top edge, measured on the actual
	# (pitched) ramp rather than estimated.
	var local := ridden.up_slope() * (ramp_width - 4.0) + Vector3(0.0, 0.0, 15.0) \
		+ ridden.face_normal() * 3.0
	checkpoints.append(ridden.to_global(local))

	_enemies(piece, ramps, length, d)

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

	_end_z = z + length * cos(pitch)
	_end_y = y - length * sin(pitch)
	_prev = walls
	_mark(piece, z, y, _end_z, _end_y)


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

	if _rng.randf() < 0.5:
		var goblin: Node3D = GOBLIN.instantiate()
		goblin.position = Vector3(cx + _rng.randf_range(-1.0, 1.0) * (width * 0.5 - 4.0), top, z + length - 4.0)
		piece.add_child(goblin)

	_end_z = z + length
	_end_y = top - 22.0
	_prev = "pad"
	_mark(piece, z, top, z + length, top)


func _ramp(piece: Node3D, pos: Vector3, pitch: float, length: float, side: int) -> SurfRamp:
	var ramp: SurfRamp = RAMP.instantiate()
	ramp.position = pos
	ramp.rotation.x = pitch
	ramp.angle = ramp_angle
	ramp.width = ramp_width
	ramp.length = length
	ramp.side = side
	ramp.material_override_color = STONE_TOP.lerp(STONE_DEEP, depth_at(pos.y))
	piece.add_child(ramp)
	return ramp


## Tower goblins and skiffs for one wave. Every roll comes from _rng, so the
## same seed still builds the same enemies.
func _enemies(piece: Node3D, ramps: Array[SurfRamp], length: float, d: float) -> void:
	var towers := 0
	if _count >= 4 and not _met_tower:
		towers = 1
	elif _count >= 4:
		if _rng.randf() < 0.4 + 0.4 * d:
			towers += 1
		if _rng.randf() < 0.3 * d:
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
	# Short waves fit fewer towers: keep them 40 m apart.
	towers = mini(towers, 1 + int(maxf(usable, 0.0) / 40.0))
	var slot := usable / maxi(towers, 1)
	for i in towers:
		var along := 20.0 + slot * i + _rng.randf_range(0.0, maxf(slot - 40.0, 0.0))
		var ramp: SurfRamp = ramps[_rng.randi() % ramps.size()]
		_tower(piece, ramp, along)

	_met_tower = _met_tower or towers > 0
	var want_skiff := _count > 6 and (not _met_skiff or _rng.randf() < 0.25 + 0.35 * d)
	if want_skiff:
		_met_skiff = true
		var ramp: SurfRamp = ramps[0]
		var skiff: Skiff = SKIFF.instantiate()
		skiff.goblins = 1 + _rng.randi() % 2
		skiff.speed = _rng.randf_range(0.4, 0.8)
		skiff.phase = _rng.randf_range(0.0, TAU)
		var mid := _top_edge(ramp, length * 0.5)
		var cx: float = piece.get_meta("cx", 0.0)
		skiff.position = Vector3(cx, mid.y + _rng.randf_range(20.0, 30.0), mid.z)
		# Swing no wider than the channel, so it stays over the ride.
		skiff.travel = minf(30.0, absf(mid.x - cx) - 6.0)
		piece.add_child(skiff)


## A pillar outboard of a ramp's top edge with a goblin on top, high enough to
## shoot down onto the rider and far enough out never to block the surf line.
func _tower(piece: Node3D, ramp: SurfRamp, along: float) -> void:
	var edge := _top_edge(ramp, along)
	var out := -1.0 if ramp.side == SurfRamp.LEFT_WALL else 1.0
	var top := edge.y + _rng.randf_range(8.0, 15.0)
	var pillar: SurfPlatform = PLATFORM.instantiate()
	pillar.size = Vector3(6.0, 40.0, 6.0)
	pillar.color = Color(0.36, 0.38, 0.42).lerp(Color(0.16, 0.14, 0.13), depth_at(top))
	pillar.position = Vector3(edge.x + out * 12.0, top, edge.z)
	pillar.add_to_group("tower")
	piece.add_child(pillar)
	# A sibling, not a child: SurfPlatform clears its own children on rebuild.
	var goblin: Node3D = GOBLIN.instantiate()
	goblin.position = pillar.position
	piece.add_child(goblin)


## Where a ramp's top (outer) edge is, `along` metres down it, in piece space.
func _top_edge(ramp: SurfRamp, along: float) -> Vector3:
	var local := ramp.up_slope() * ramp.width + Vector3(0.0, 0.0, along)
	return ramp.transform * local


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
			var at := _top_edge(ramp, along) + Vector3(out * 2.5, 0.0, 0.0)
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
	var left := _top_edge(ramps[0], 4.0)
	var right := _top_edge(ramps[-1], 4.0)
	var cx: float = piece.get_meta("cx", 0.0)
	# Wide enough for its legs to stand outside both top edges.
	var span := maxf(absf(left.x - cx), absf(right.x - cx)) * 2.0 + 10.0
	var arch: Node3D = ARCH.instantiate()
	var k := span / 12.6
	arch.scale = Vector3(k, k, k * 0.6)
	arch.position = Vector3(cx, minf(left.y, right.y) - 20.0, left.z)
	piece.add_child(arch)
