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
const DIRECTOR := preload("res://course/director.gd")
const BREACH := preload("res://blocks/breach_wall.gd")

## Pale storm-washed stone on the castle top, dark wet stone in the dungeon.
const STONE_TOP := Color(0.80, 0.82, 0.85)
const STONE_DEEP := Color(0.46, 0.40, 0.35)

## 0 rolls a new seed every time the level loads.
@export var track_seed := 0
@export var ramp_angle := 50.0
## Down from 42: the faces were huge next to the wizard. Closer to CS surf.
@export var ramp_width := 28.0
## Endless caps your top speed by level, so a run starts controllable and
## speed is something you earn: start_speed_cap m/s at level 1, + per level.
@export var start_speed_cap := 28.0
@export var speed_cap_per_level := 3.5
## Pieces are built this far ahead of the player and freed this far behind.
## ponytail: float32 world coords, fine to ~50 km of track; add origin
## shifting if runs ever get that long.
@export var build_ahead := 1100.0
@export var keep_behind := 400.0
## How far below the lowest nearby surface counts as falling off.
@export var fall_margin := 15.0
## Metres below the start at which you are fully in the dungeon.
## Halved from 900 so you are underground within the first minute.
@export var descent_depth := 450.0
## Torches start here (depth 0..1) and get denser below.
@export var torch_depth := 0.15
## Wisp swarm that grows with distance (course/director.gd).
@export var swarm := true
## Tall stone walls outboard of every wave, so the track reads as a canyon.
@export var canyon_walls := true
## Real turns: the whole track swings this far either way at most, so it can
## never curl back over itself.
@export var max_heading := 70.0

var _rng := RandomNumberGenerator.new()
## Chests roll on their own generator, so adding or tuning them never changes
## the track a seed builds.
var _loot_rng := RandomNumberGenerator.new()
var _chests := 0
## Camp props and camp goblins roll here too, for the same reason.
var _camp_rng := RandomNumberGenerator.new()
## Boulders on pads, same reason again.
var _rock_rng := RandomNumberGenerator.new()
## Pillar slaloms, same reason again.
var _slalom_rng := RandomNumberGenerator.new()
## The basement passage from the courtyard to the first drop: stairs down this
## far, then a landing, ending at z = 0 over the first ramp.
const STAIRS_RISE := 9.0
const STAIRS_RUN := 18.0
const LANDING := 12.0
const BASEMENT_WIDTH := 9.0
var _seed := 0
var _board_text := ""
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
## Pieces after a real turn are built in a rotated frame. Inside a piece the
## coordinates are the same "track space" as always -- z is how far along the
## track you are -- and the piece node's transform carries the rotation. So a
## piece is built exactly as on a straight track and only its parent turns.
var _frame := Transform3D.IDENTITY
var _heading := 0.0
## Index into _pieces of the piece the player is on, kept by track_z().
var _cur := 0
var _last_arena := 0
## Track z where the dungeon roof begins (the second wave).
var _roof_z := INF
## Track-space z and heading of each checkpoint, parallel to `checkpoints`.
var checkpoint_z: Array[float] = []
var checkpoint_yaw: Array[float] = []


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
	checkpoint_z.clear()
	checkpoint_yaw.clear()
	_frame = Transform3D.IDENTITY
	_heading = 0.0
	_cur = 0
	_last_arena = 0
	_roof_z = INF
	_rng.seed = _seed
	_loot_rng.seed = _seed * 7919 + 13
	_camp_rng.seed = _seed * 104729 + 7
	_rock_rng.seed = _seed * 15485863 + 3
	_slalom_rng.seed = _seed * 32452843 + 11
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
	if swarm:
		var director: Node3D = DIRECTOR.new()
		director.name = "Swarm"
		add_child(director)


## main.gd hands the run stats over; they live on the courtyard wall. Each
## line is "name|value": the halves go in the board's two columns.
func show_stats(text: String) -> void:
	_board_text = text
	var names := get_node_or_null("Castle/RunBoard") as Label3D
	var values := get_node_or_null("Castle/RunValues") as Label3D
	if names == null or values == null:
		return
	var left := PackedStringArray()
	var right := PackedStringArray()
	for line in text.split("\n"):
		var parts := line.split("|")
		left.append(parts[0])
		right.append(parts[1] if parts.size() > 1 else "")
	names.text = "\n".join(left)
	values.text = "\n".join(right)


## The clock waits while you stand in the courtyard: a run begins when you
## pass under the gate.
func left_start(p: Vector3) -> bool:
	return track_z(p) > 0.5


func get_seed() -> int:
	return _seed


## Swap to another seed. Takes effect on the next restart().
func set_seed(n: int) -> void:
	_seed = n
	blurb = "Seed %d -- how far can you get?" % _seed


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var tz := track_z(player.global_position)
	# One piece per tick: building several in one frame was a hitch. Unless
	# the track is running short (a teleport), then catch up at once.
	_extend(tz + build_ahead, 1 if _end_z > tz + build_ahead * 0.5 else 1 << 30)
	while _cur > 0 and float(_pieces[0].get_meta("end_z")) < tz - keep_behind:
		_pieces.pop_front().queue_free()
		_cur -= 1


## How far along the track a point is, in track space. Walks _cur forward or
## back from where it was last time, so it is cheap and never jumps to a piece
## far ahead that a turn happens to line up with.
func track_z(p: Vector3) -> float:
	if _pieces.is_empty():
		return p.z
	_cur = clampi(_cur, 0, _pieces.size() - 1)
	while _cur + 1 < _pieces.size() and _local_z(_cur + 1, p) >= float(_pieces[_cur + 1].get_meta("z0")) - 9.0:
		_cur += 1
	while _cur > 0 and _local_z(_cur, p) < float(_pieces[_cur].get_meta("z0")) - 9.0:
		_cur -= 1
	return _local_z(_cur, p)


func _local_z(i: int, p: Vector3) -> float:
	return _pieces[i].to_local(p).z


## Under the dungeon roof: no rain falls here.
func sheltered(p: Vector3) -> bool:
	var tz := track_z(p)
	return tz > _roof_z or (tz > -(STAIRS_RUN + LANDING) + 1.0 and tz < 0.5)


func speed_cap(level: int) -> float:
	return start_speed_cap + speed_cap_per_level * (level - 1)


func checkpoint_track_z(i: int) -> float:
	return checkpoint_z[i]


func checkpoint_heading(i: int) -> float:
	return checkpoint_yaw[i]


func _checkpoint(piece: Node3D, local: Vector3) -> void:
	checkpoints.append(piece.to_global(local))
	checkpoint_z.append(local.z)
	checkpoint_yaw.append(_heading)


## The "bottom" of the track at z: below this you have fallen off, so the
## player respawns. It is the lowest surface of the pieces around z, minus a
## margin -- so a long flight between ramps never counts as a fall, but
## dropping through the channel does, quickly.
## 0 on the castle top, 1 deep in the dungeon. Drives the atmosphere, the
## stone colour and where torches appear.
func depth_at(y: float) -> float:
	return clampf((_start_y - y) / descent_depth, 0.0, 1.0)


func kill_height(p: Vector3) -> float:
	track_z(p)
	var low := INF
	for i in range(maxi(_cur - 1, 0), mini(_cur + 3, _pieces.size())):
		var piece := _pieces[i]
		var z := piece.to_local(p).z
		var z0 := float(piece.get_meta("z0"))
		var z1 := float(piece.get_meta("z1"))
		# 30 m of slack either side covers the gap between pieces, so a flight
		# from one ramp to the next is measured against the one you land on.
		if z < z0 - 30.0 or z > z1 + 30.0:
			continue
		low = minf(low, _profile_y(piece.get_meta("profile"), z))
	return low - fall_margin if low < INF else -INF


## Far props are not drawn and far lights not shaded; the fog and the dark
## hide them anyway, and ~2 km of track used to be lit and drawn at once.
const PROP_RANGE := 320.0
const LIGHT_RANGE := 170.0


func _extend(to_z: float, budget := 1 << 30) -> void:
	while _end_z < to_z and budget > 0:
		budget -= 1
		_count += 1
		var piece := Node3D.new()
		piece.name = "Piece%d" % _count
		piece.transform = _frame
		add_child(piece)
		# Difficulty climbs over the first ~40 pieces, then holds.
		var d := minf(_count / 40.0, 1.0)
		# Pads only after a two-wall wave: leaving a single wall you are still
		# drifting sideways and could miss a pad in the middle.
		if _count > 6 and _prev == "both" and _count - _last_arena >= 4 and _rng.randf() < 0.5:
			_arena(piece, d)
			_last_arena = _count
		elif _count > 2 and _prev == "both" and _rng.randf() < 0.2:
			_pad(piece)
		else:
			_wave(piece, d)
		piece.set_meta("end_z", _end_z)
		_pieces.append(piece)
		_cull(piece)


func _cull(piece: Node3D) -> void:
	for light in piece.find_children("*", "Light3D", true, false):
		var l := light as Light3D
		l.distance_fade_enabled = true
		l.distance_fade_begin = LIGHT_RANGE
		l.distance_fade_length = 40.0
	for m in piece.find_children("*", "GeometryInstance3D", true, false):
		var g := m as GeometryInstance3D
		if g is MeshInstance3D and (g as MeshInstance3D).get_aabb().size.length() < 25.0:
			g.visibility_range_end = PROP_RANGE
			g.visibility_range_end_margin = 30.0
			g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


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
	# You start in the courtyard, up top. The gate opens onto stairs down into
	# a vaulted basement passage, and the passage opens onto the first drop
	# (z = 0, over the first ramp's top edge, where the start pad used to end).
	var bx := start_x + 5.0
	var back := -(STAIRS_RUN + LANDING)
	var yard := start_y + STAIRS_RISE
	var pad: SurfPlatform = PLATFORM.instantiate()
	pad.name = "StartPad"
	pad.size = Vector3(20.0, 3.0, 48.0)
	pad.position = Vector3(bx, yard, back - 24.0)
	pad.color = STONE_TOP.darkened(0.15)
	pad.cobble = true
	add_child(pad)
	_castle(bx, yard)
	(get_node("Castle") as Node3D).position.z = back
	add_child(EndlessDressing.basement(self, bx, start_y, STAIRS_RISE, STAIRS_RUN, LANDING,
		BASEMENT_WIDTH, STONE_TOP.darkened(0.3)))
	checkpoints.append(Vector3(bx, yard + 2.0, back - 6.0))
	checkpoint_z.append(back - 6.0)
	checkpoint_yaw.append(0.0)


func _wave(piece: Node3D, d: float) -> void:
	var z := _end_z if _prev == "pad" else _end_z + 18.0
	var y := _end_y if _prev == "pad" else _end_y - _rng.randf_range(14.0, 20.0)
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
	# Real turn: the wave arcs round and the track carries on in the new
	# direction. Same direction-run logic as the sideways sweeps.
	var turn := 0.0
	if not ridge and _count > 5 and _rng.randf() < 0.22 + 0.18 * d:
		var dir := _turn_dir if _rng.randf() > 0.35 else -_turn_dir
		var amount := _rng.randf_range(25.0, 40.0)
		if absf(rad_to_deg(_heading) + dir * amount) > max_heading:
			dir = -dir
		_turn_dir = dir
		turn = dir * amount
		shift = 0.0
		shape.bend = 0.0
	var length: float = shape.length
	var gap := _rng.randf_range(5.5, 6.5 + 2.0 * d)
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
	elif _count > 3 and shift == 0.0 and turn == 0.0 and _prev != "ridge" and _rng.randf() < 0.25 + 0.35 * d:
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
	shape.turn = turn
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
	_checkpoint(piece, ridden.surface_point(15.0, ramp_width - 4.0, 3.0))

	_enemies(piece, ramps, length, d)
	# Pillar slalom: giant columns up through the faces. Only on plain
	# two-wall waves (no ridge or turn); cut short under skiffs.
	var pillars: Array[Vector3] = []
	var ceilings := []
	for c in piece.get_children():
		if c is Skiff:
			var sk := c as Skiff
			ceilings.append([sk.position.z - sk.deck.z * 0.5, sk.position.z + sk.deck.z * 0.5,
				sk.position.y - sk.deck.y])
	# Not on hard sideways sweeps either: the face slides under a vertical
	# pillar there and eats into the open side.
	if _count > 4 and walls == "both" and turn == 0.0 and absf(shift) < 30.0 \
			and _slalom_rng.randf() < 0.35 + 0.2 * d:
		var avoid := _blockers(piece)
		avoid.append(piece.to_local(checkpoints[-1]))   # the respawn on this wave
		pillars = EndlessDressing.slalom(piece, _slalom_rng, ramps, length, avoid,
			_rock_tint(y).darkened(0.1), ramp_angle, ceilings)
		piece.set_meta("slalom", pillars.size())
	# A chest on the ramp face, mid-height, where you ride. The first comes
	# early so a run shows what they are.
	# Rare early: the first is guaranteed only by wave 6, then 1 in 14.
	if (_count == 6 and _chests == 0) or (_count > 6 and _loot_rng.randf() < 0.07):
		var along := _loot_rng.randf_range(0.35, 0.65) * length
		var spot := ridden.surface_point(along, ramp_width * 0.45, 2.0)
		if pillars.all(func(q: Vector3) -> bool: return q.distance_to(spot) > 10.0):
			_chest(piece, spot)

	# Floating chests: hung in the air over the channel, a jump off one face
	# toward the other. Rarer than face chests, and they pull you in further.
	if _count > 4 and _loot_rng.randf() < 0.14:
		var along := _loot_rng.randf_range(0.3, 0.7) * length
		var mid := (ridden as SurfCurvedRamp).centre_point(along)
		var rise := ramp_width * sin(deg_to_rad(ramp_angle))
		var lift := rise * _loot_rng.randf_range(0.55, 0.85)
		if ridge:
			lift = rise + 6.0
		_chest(piece, mid + Vector3.UP * lift)
		var floater := piece.get_child(-1) as Chest
		floater.magnet_range = 12.0
		floater.add_to_group("floating_chest")

	if _count == 2:
		_roof_z = z
	_canyon(piece, ramps, length, depth_at(y))
	# A breach wall across some two-wall waves once you have the hang of it.
	if walls == "both" and _count > 4 and _rng.randf() < 0.3:
		_breach(piece, ramps, length, gap, depth_at(y))
	# Scattered scenery runs straight down +Z, so on an arc it would end up
	# inside the corner. The canyon walls cover it there.
	var decor: SurfDecor = DECOR.instantiate() if turn == 0.0 else null
	if decor != null:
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

	var centre_line := PackedVector3Array()
	for i in 13:
		centre_line.append((ridden as SurfCurvedRamp).centre_point(length * i / 12.0))
	piece.set_meta("line", centre_line)
	var end: Vector3 = (ridden as SurfCurvedRamp).centre_point(length)
	_end_z = end.z
	_end_y = end.y
	_cx = end.x
	_prev = walls
	if turn != 0.0:
		# Rotate the frame about where this wave ends: that point keeps its
		# coordinates, and track space beyond it now runs the new way.
		var th := deg_to_rad(turn)
		var e := Vector3(_cx, 0.0, _end_z)
		var r := Basis(Vector3.UP, th)
		_frame = _frame * Transform3D(r, e - r * e)
		_heading += th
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
	pad.cobble = true
	pad.position = Vector3(cx, top, z + length * 0.5)
	piece.add_child(pad)
	_checkpoint(piece, Vector3(cx - width * 0.25, top + 2.0, z + 5.0))

	# One goblin always, sometimes a second: a pad is a breather, not a gift.
	for i in (2 if _rng.randf() < 0.4 else 1):
		var goblin: Node3D = GOBLIN.instantiate()
		goblin.position = Vector3(cx + _rng.randf_range(-1.0, 1.0) * (width * 0.5 - 4.0), top,
			z + length - 4.0 - 8.0 * i)
		piece.add_child(goblin)
	if _count > 6 and _loot_rng.randf() < 0.25:
		_chest(piece, Vector3(cx + _loot_rng.randf_range(-6.0, 6.0), top, z + length * 0.5))
	_camp(piece, Vector3(cx, top, z), Vector2(width, length), false)
	# A boulder or two to step round. The middle lane stays open: the next
	# ramp butts the far end, and that is the way out.
	if _count > 3:
		EndlessDressing.rocks(piece, _rock_rng, Vector3(cx, top, z), Vector2(width, length),
			1 + _rock_rng.randi() % 2, 0.0, 4.0, _blockers(piece), 6.0, 3.0, _rock_tint(top))

	_end_z = z + length
	_end_y = top - 22.0
	_prev = "pad"
	_mark(piece, PackedVector2Array([Vector2(z, top), Vector2(z + length, top)]))
	piece.set_meta("line", PackedVector3Array([Vector3(cx, top, z), Vector3(cx, top, z + length)]))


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
	ramp.turn = shape.get("turn", 0.0)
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
	var shape := {"name": "banana", "length": 100.0, "drop": 10.0, "dip": 10.0,
		"dips": 1, "kick": 0.55, "bend": 0.0}
	if _count <= 2:
		return shape
	var r := _rng.randf()
	if r < 0.45:
		shape.length = _rng.randf_range(90.0, 120.0)
		shape.drop = _rng.randf_range(8.0, 11.0)
		shape.dip = _rng.randf_range(12.0, 16.0) + 5.0 * d
		shape.kick = _rng.randf_range(0.55, 0.65)
	elif r < 0.75:
		shape.name = "bend"
		shape.length = _rng.randf_range(100.0, 125.0)
		shape.drop = _rng.randf_range(8.0, 11.0)
		shape.dip = _rng.randf_range(11.0, 15.0) + 5.0 * d
		shape.kick = _rng.randf_range(0.55, 0.65)
		shape.bend = (1.0 if _rng.randf() < 0.5 else -1.0) * (_rng.randf_range(11.0, 17.0) + 5.0 * d)
	else:
		shape.name = "coaster"
		shape.length = _rng.randf_range(135.0, 160.0)
		shape.drop = _rng.randf_range(11.0, 15.0)
		shape.dip = _rng.randf_range(10.0, 13.0) + 4.0 * d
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
	pillar.cobble = true
	# Out square to the track, not along X: on a bending or turning wave X is
	# not "away from the channel", and a pillar pushed along it can end up
	# beside the riding line -- a wall to hit at speed.
	var centre := (ramp as SurfCurvedRamp).centre_point(along)
	var away := Vector3(rim.x - centre.x, 0.0, rim.z - centre.z)
	away = away.normalized() if away.length() > 0.1 else Vector3(out, 0.0, 0.0)
	pillar.position = rim + away * 14.0
	pillar.position.y = top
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


## A cobblestone arch spanning the channel at the start of some deep waves --
## the gateways down into the keep. Square to the track, legs outside both
## rims, crown well under the roof. Purely visual: no collision.
func _arch(piece: Node3D, ramps: Array[SurfRamp], d: float) -> void:
	if d < 0.3 or _count % 4 != 0:
		return
	var along := 6.0
	var curved := ramps[0] as SurfCurvedRamp
	var c := curved.centre_point(along)
	var run := curved.centre_point(along + 3.0) - curved.centre_point(along - 3.0)
	run.y = 0.0
	if run.length() < 0.01:
		run = Vector3(0, 0, 1)
	run = run.normalized()
	var across := Vector3(run.z, 0.0, -run.x)
	var half := 0.0
	var low := INF
	var high := -INF
	for r in ramps:
		var rim := _outer_rim(r, along)
		half = maxf(half, absf((rim - c).dot(across)))
		low = minf(low, rim.y)
		high = maxf(high, r.edge_point(along).y)
	half += 6.0
	# Same clearance rule as the roof: the crown stays under it.
	var roof_up := lerpf(55.0, 26.0, d)
	var spring := high + 4.0
	var rise := clampf(roof_up - 8.0, 10.0, half)
	var tint := Color(0.42, 0.40, 0.40).lerp(Color(0.20, 0.17, 0.15), d)
	var arch := stone_arch(half * 2.0, spring - (low - 20.0), rise, 5.0, tint)
	arch.transform = Transform3D(Basis.looking_at(-run, Vector3.UP), Vector3(c.x, low - 20.0, c.z))
	piece.add_child(arch)


## A cobblestone arch, built from blocks: two piers and a ring of voussoirs
## on an ellipse, keystone on top. Origin at the base centre, opening along
## local Z. `span` is pier centre to pier centre, `leg` the pier height (the
## springing line), `rise` how far the crown climbs above it.
static func stone_arch(span: float, leg: float, rise: float, thick: float, tint: Color) -> Node3D:
	var arch := Node3D.new()
	arch.name = "Arch"
	var mat := Cobble.material(tint)
	var dark := Cobble.material(tint.darkened(0.25))
	var r := span * 0.5
	var w := clampf(span * 0.08, 2.0, 6.0)
	for side: float in [-1.0, 1.0]:
		var pier := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(w, leg, thick)
		pier.mesh = box
		pier.material_override = mat
		pier.position = Vector3(side * r, leg * 0.5, 0.0)
		arch.add_child(pier)
		# A cap stone where the arch springs.
		var cap := MeshInstance3D.new()
		var capbox := BoxMesh.new()
		capbox.size = Vector3(w * 1.3, w * 0.35, thick * 1.2)
		cap.mesh = capbox
		cap.material_override = dark
		cap.position = Vector3(side * r, leg, 0.0)
		arch.add_child(cap)
	var n := clampi(int(PI * r / 3.5), 9, 31)
	if n % 2 == 0:
		n += 1
	for i in n:
		var t0 := PI * i / n
		var t1 := PI * (i + 1) / n
		var a := Vector3(r * cos(t0), leg + rise * sin(t0), 0.0)
		var b := Vector3(r * cos(t1), leg + rise * sin(t1), 0.0)
		var key := i == n / 2
		var block := MeshInstance3D.new()
		var vb := BoxMesh.new()
		var depth := w * (1.25 if key else 1.0)
		vb.size = Vector3((b - a).length() + 0.4, depth, thick * (1.12 if key else 1.0))
		block.mesh = vb
		block.material_override = dark if key or i % 3 == 0 else mat
		var dir := (b - a).normalized()
		var up := Vector3(-dir.y, dir.x, 0.0)
		block.transform = Transform3D(Basis(dir, up, Vector3(0, 0, 1)), (a + b) * 0.5 + up * depth * 0.5)
		arch.add_child(block)
	return arch


## Luck climbs with the run: chests deep in the dungeon roll better.
func _chest(piece: Node3D, at: Vector3) -> void:
	var chest: Chest = CHEST.instantiate()
	chest.position = at
	chest.luck = clampf(_count / 120.0, 0.0, 0.8)
	chest.add_to_group("chest")
	piece.add_child(chest)
	_chests += 1


## A big pad packed with goblins, every few pieces: swoop down onto it, bhop
## through and let the weapons clear it, then drop into the next wave. Same
## rules as a pad -- it catches you falling, and butts the next ramp.
func _arena(piece: Node3D, d: float) -> void:
	var length := 80.0
	var width := 64.0
	var z := _end_z + 14.0
	var top := _end_y - 24.0
	var cx := _cx
	piece.set_meta("cx", cx)
	var pad: SurfPlatform = PLATFORM.instantiate()
	pad.size = Vector3(width, 3.0, length)
	pad.color = Color(0.55, 0.42, 0.36).lerp(Color(0.24, 0.16, 0.13), depth_at(top))
	pad.cobble = true
	pad.position = Vector3(cx, top, z + length * 0.5)
	piece.add_child(pad)
	_checkpoint(piece, Vector3(cx - width * 0.3, top + 2.0, z + 5.0))
	# More of them the further you get; slow to shoot, or a crowd this size
	# would pin you to the floor with arrows.
	var crowd := mini(10 + _count / 4 + int(6.0 * d), 32)
	for i in crowd:
		var goblin: GoblinArcher = GOBLIN.instantiate()
		goblin.fire_interval = _rng.randf_range(3.5, 5.5)
		goblin.position = Vector3(cx + _rng.randf_range(-1.0, 1.0) * (width * 0.5 - 5.0), top,
			z + _rng.randf_range(14.0, length - 4.0))
		piece.add_child(goblin)
	_camp(piece, Vector3(cx, top, z), Vector2(width, length), true)
	var spots := ["back", "cover", "ledge", "ring", "roof"]
	var spot: String = spots[_loot_rng.randi() % spots.size()]
	var front := Vector3(cx, top, z)
	_chest(piece, EndlessDressing.chest_spot(spot, piece, _loot_rng, front, Vector2(width, length),
		_rock_tint(top)))
	piece.set_meta("chest_spot", spot)
	if spot == "roof":
		(piece.get_child(-1) as Chest).magnet_range = 12.0
	# Boulders to weave through. One lane down the arena stays clear, and so
	# does the front, where you land.
	EndlessDressing.rocks(piece, _rock_rng, front, Vector2(width, length),
		5 + _rock_rng.randi() % 5, _rock_rng.randf_range(-0.2, 0.2) * width, 5.0,
		_blockers(piece), 12.0, 4.0, _rock_tint(top))
	_end_z = z + length
	_end_y = top - 22.0
	_prev = "pad"
	_mark(piece, PackedVector2Array([Vector2(z, top), Vector2(z + length, top)]))
	piece.set_meta("line", PackedVector3Array([Vector3(cx, top, z), Vector3(cx, top, z + length)]))


## Dress a pad as a goblin camp: a campfire with goblins round it, tents and
## crates along the sides, and on a big pad a hut at the back. All scenery, no
## collision, kept to the edges so the line through the middle stays open.
## Rolls on _camp_rng, so camps never change the track a seed builds.
## `at` is the pad's front-centre on its top face, `size` its width and length.
func _camp(piece: Node3D, at: Vector3, size: Vector2, big: bool) -> void:
	var camp := Node3D.new()
	camp.name = "Camp"
	camp.add_to_group("camp")
	camp.position = at
	piece.add_child(camp)
	var rng := _camp_rng
	var hw := size.x * 0.5
	var depth := depth_at(at.y)
	var hide_col := Color(0.46, 0.33, 0.20).lerp(Color(0.30, 0.20, 0.13), depth)
	var cloth := [Color(0.55, 0.20, 0.14), Color(0.42, 0.36, 0.22), Color(0.30, 0.34, 0.22)]
	if big:
		# Fire in the middle of the far half, where you land and fight.
		var fire_at := Vector3(rng.randf_range(-6.0, 6.0), 0.0, size.y * rng.randf_range(0.45, 0.6))
		camp.add_child(_campfire(fire_at, 1.4))
		# Tents in two rows along the side edges.
		for side: float in [-1.0, 1.0]:
			var n := 2 + rng.randi() % 2
			for i in n:
				var z := lerpf(16.0, size.y - 14.0, (i + rng.randf_range(0.2, 0.8)) / n)
				var tent := _tent(rng.randf_range(4.5, 6.0), cloth[rng.randi() % cloth.size()], hide_col)
				tent.position = Vector3(side * (hw - 6.0 - rng.randf_range(0.0, 3.0)), 0.0, z)
				tent.rotation.y = side * PI * 0.5 + rng.randf_range(-0.4, 0.4)
				camp.add_child(tent)
		# The chief's hut in a back corner.
		var corner := -1.0 if rng.randf() < 0.5 else 1.0
		var hut := _hut(hide_col)
		hut.position = Vector3(corner * (hw - 9.0), 0.0, size.y - 10.0)
		hut.rotation.y = -corner * 0.6
		camp.add_child(hut)
		for i in 5:
			var crate := _crate(rng.randf_range(1.2, 2.0))
			crate.position = Vector3(rng.randf_range(-1.0, 1.0) * (hw - 3.0), 0.0, rng.randf_range(10.0, size.y - 4.0))
			crate.rotation.y = rng.randf() * TAU
			if absf(crate.position.x) < hw * 0.4:
				crate.position.x = signf(crate.position.x + 0.01) * hw * 0.4
			camp.add_child(crate)
		# Banner poles at the front corners: you see the camp coming.
		for side: float in [-1.0, 1.0]:
			camp.add_child(_pole(Vector3(side * (hw - 2.0), 0.0, 3.0), cloth[0], hide_col))
		# The extra crowd sits round the fire.
		var ring := 3 + rng.randi() % 3
		for i in ring:
			var a := TAU * i / ring + rng.randf_range(-0.3, 0.3)
			var goblin: Node3D = GOBLIN.instantiate()
			goblin.position = at + fire_at + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(4.0, 6.0)
			piece.add_child(goblin)
	else:
		# A little lookout camp: a fire, a tent and some crates off to one side.
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var fire_at := Vector3(side * (hw - 6.0), 0.0, size.y * 0.5)
		camp.add_child(_campfire(fire_at, 1.0))
		var tent := _tent(4.0, cloth[rng.randi() % cloth.size()], hide_col)
		tent.position = Vector3(-side * (hw - 4.5), 0.0, size.y * rng.randf_range(0.3, 0.7))
		tent.rotation.y = -side * PI * 0.5
		camp.add_child(tent)
		for i in 2:
			var crate := _crate(rng.randf_range(1.0, 1.6))
			crate.position = fire_at + Vector3(side * 2.5, 0.0, (i - 0.5) * 6.0)
			crate.rotation.y = rng.randf() * TAU
			camp.add_child(crate)
		if rng.randf() < 0.6:
			var goblin: Node3D = GOBLIN.instantiate()
			goblin.position = at + fire_at + Vector3(-side * 3.0, 0.0, rng.randf_range(-2.0, 2.0))
			piece.add_child(goblin)


func _campfire(at: Vector3, s: float) -> Node3D:
	var fire := Node3D.new()
	fire.name = "Campfire"
	fire.position = at
	var wood := _flat(Color(0.28, 0.17, 0.10))
	# A ring of stones and crossed logs.
	for i in 8:
		var a := TAU * i / 8.0
		var stone := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(0.7, 0.45, 0.6) * s
		stone.mesh = box
		stone.material_override = _stone(Color(0.35, 0.34, 0.33))
		stone.position = Vector3(cos(a), 0.2, sin(a)) * 1.5 * s
		stone.rotation.y = -a
		fire.add_child(stone)
	for i in 3:
		var branch := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.18 * s
		cyl.bottom_radius = 0.18 * s
		cyl.height = 2.2 * s
		branch.mesh = cyl
		branch.material_override = wood
		branch.rotation = Vector3(PI * 0.5, TAU * i / 3.0, 0.0)
		branch.position.y = 0.25 * s
		fire.add_child(branch)
	for f: Array in [[1.0, 2.0, Color(1.0, 0.45, 0.1)], [0.55, 1.3, Color(1.0, 0.8, 0.3)]]:
		var flame := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = float(f[0]) * s
		cone.height = float(f[1]) * s
		flame.mesh = cone
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = f[2]
		flame.material_override = m
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.position.y = float(f[1]) * s * 0.5 + 0.2
		fire.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.25)
	light.light_energy = 6.0
	light.omni_range = 30.0 * s
	light.position.y = 2.5 * s
	fire.add_child(light)
	# A slow flicker; scenery, so plain randf is fine.
	var tw := light.create_tween().set_loops()
	tw.tween_property(light, "light_energy", 4.5, 0.17)
	tw.tween_property(light, "light_energy", 7.0, 0.23)
	return fire


## A ridge tent: two sloped cloth panels over a frame, door along local Z.
func _tent(size: float, cloth: Color, wood: Color) -> Node3D:
	var tent := Node3D.new()
	var mat := _flat(cloth)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var h := size * 0.75
	for side: float in [-1.0, 1.0]:
		var panel := MeshInstance3D.new()
		var box := BoxMesh.new()
		var slant := Vector2(size * 0.5, h).length()
		box.size = Vector3(0.15, slant, size * 1.2)
		panel.mesh = box
		panel.material_override = mat
		panel.rotation.z = side * atan2(size * 0.5, h)
		panel.position = Vector3(side * size * 0.25, h * 0.5, 0.0)
		tent.add_child(panel)
	for end: float in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.1
		cyl.bottom_radius = 0.12
		cyl.height = h + 0.8
		post.mesh = cyl
		post.material_override = _flat(wood)
		post.position = Vector3(0.0, (h + 0.8) * 0.5, end * size * 0.6)
		tent.add_child(post)
	return tent


## A goblin hut: plank walls, a door, a steep thatch roof.
func _hut(wood: Color) -> Node3D:
	var hut := Node3D.new()
	hut.name = "Hut"
	var body := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(8.0, 5.0, 7.0)
	body.mesh = box
	body.material_override = _flat(wood)
	body.position.y = 2.5
	hut.add_child(body)
	var door := MeshInstance3D.new()
	var dbox := BoxMesh.new()
	dbox.size = Vector3(1.8, 3.2, 0.2)
	door.mesh = dbox
	door.material_override = _flat(Color(0.10, 0.07, 0.05))
	door.position = Vector3(0.0, 1.6, -3.55)
	hut.add_child(door)
	var roof := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(10.0, 4.5, 8.6)
	roof.mesh = prism
	roof.material_override = _flat(Color(0.55, 0.45, 0.22))
	roof.position.y = 5.0 + 2.25
	hut.add_child(roof)
	# Corner posts, a skull-on-a-stick by the door.
	for c: Vector2 in [Vector2(-4, -3.5), Vector2(4, -3.5), Vector2(-4, 3.5), Vector2(4, 3.5)]:
		var post := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.6, 5.4, 0.6)
		post.mesh = pb
		post.material_override = _flat(wood.darkened(0.4))
		post.position = Vector3(c.x, 2.7, c.y)
		hut.add_child(post)
	var torch := MeshInstance3D.new()
	var bulb := SphereMesh.new()
	bulb.radius = 0.35
	bulb.height = 0.7
	torch.mesh = bulb
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = Color(1.0, 0.6, 0.25)
	torch.material_override = glow
	torch.position = Vector3(1.6, 3.6, -3.8)
	hut.add_child(torch)
	return hut


func _crate(s: float) -> MeshInstance3D:
	var crate := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * s
	crate.mesh = box
	crate.material_override = _flat(Color(0.42, 0.29, 0.16))
	crate.position.y = s * 0.5
	return crate


func _pole(at: Vector3, cloth: Color, wood: Color) -> Node3D:
	var pole := Node3D.new()
	pole.position = at
	var stick := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.12
	cyl.bottom_radius = 0.16
	cyl.height = 7.0
	stick.mesh = cyl
	stick.material_override = _flat(wood.darkened(0.3))
	stick.position.y = 3.5
	pole.add_child(stick)
	var flag := MeshInstance3D.new()
	var fb := BoxMesh.new()
	fb.size = Vector3(0.1, 3.0, 1.6)
	flag.mesh = fb
	flag.material_override = _flat(cloth)
	flag.position = Vector3(0.0, 5.2, 0.9)
	pole.add_child(flag)
	return pole


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m


## The track's centre line at track-space z, in world space: [point, across],
## where `across` is the horizontal unit vector square to the track. Empty
## where nothing is built (gaps, the castle). The swarm hangs its patrols on it.
func centre_at(tz: float) -> Array:
	for piece in _pieces:
		var line: PackedVector3Array = piece.get_meta("line", PackedVector3Array())
		if line.size() < 2 or tz < line[0].z or tz > line[-1].z:
			continue
		for i in range(1, line.size()):
			if tz <= line[i].z:
				var a := line[i - 1]
				var b := line[i]
				var p := a.lerp(b, (tz - a.z) / maxf(b.z - a.z, 0.001))
				var run := piece.global_basis * (b - a)
				var across := Vector3(run.z, 0.0, -run.x).normalized()
				return [piece.to_global(p), across]
	return []


## Tall stone walls outboard of each wall's outer rim. Scenery only -- no
## collision -- so they can never be the invisible wall that ends a run; they
## close the world in and give you something rushing past.
func _canyon(piece: Node3D, ramps: Array[SurfRamp], length: float, depth: float) -> void:
	if not canyon_walls:
		return
	var mat := Cobble.material(Color(0.40, 0.41, 0.46).lerp(Color(0.17, 0.14, 0.13), depth))
	var step := 24.0
	# The roof comes down as you go deeper, measured from the highest point of
	# the wave under it -- never less than 26 m, so a kick off the top edge
	# never meets it.
	var roof_up := lerpf(55.0, 26.0, depth)
	var cloth := _stone(Color(0.45, 0.08, 0.07))
	var rib_mat := Cobble.material(mat.albedo_color.darkened(0.35))
	var seg := 0
	for ramp in ramps:
		var curved := ramp as SurfCurvedRamp
		var along := 0.0
		while along < length - 1.0:
			seg += 1
			var to := minf(along + step, length)
			var a := _outer_rim(ramp, along)
			var b := _outer_rim(ramp, to)
			var mid := (a + b) * 0.5
			var c := curved.centre_point((along + to) * 0.5)
			var out := Vector3(mid.x - c.x, 0.0, mid.z - c.z).normalized()
			var run := Vector3(b.x - a.x, 0.0, b.z - a.z)
			# Uneven tops, from position alone so the seed is untouched.
			var h := 60.0 + 28.0 * absf(sin(along * 0.11 + float(ramp.side) * 1.7))
			var wall := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(6.0, h, run.length() + 4.0)
			wall.mesh = box
			wall.material_override = mat
			wall.position = mid + out * 26.0 + Vector3.UP * (h * 0.5 - 30.0)
			if run.length() > 0.01:
				wall.basis = Basis.looking_at(run.normalized(), Vector3.UP)
			piece.add_child(wall)
			# Past the gate you are under the castle: a vaulted roof from wall
			# to centre line, each wall bringing its half. Scenery only, and
			# high, so a big kick never meets it.
			if _count >= 2:
				var roof := MeshInstance3D.new()
				var slab := BoxMesh.new()
				var span := Vector3(mid.x - c.x, 0.0, mid.z - c.z).length() + 32.0
				slab.size = Vector3(span, 4.0, run.length() + 4.0)
				roof.mesh = slab
				roof.material_override = mat
				roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# Highest surface here: the top edge (for a ridge, its crest --
				# its outer rim is the bottom, which is what used to put the
				# roof into the ridge). Sampled at both ends and the middle.
				var top := -INF
				for r in ramps:
					for k in 7:
						top = maxf(top, r.edge_point(lerpf(along - 4.0, to + 4.0, k / 6.0)).y)
				roof.position = c + out * (span * 0.5)
				roof.position.y = top + roof_up + 2.0
				roof.set_meta("roof", true)
				if run.length() > 0.01:
					roof.basis = Basis.looking_at(run.normalized(), Vector3.UP)
				piece.add_child(roof)
				# A stone rib under the vault every other segment: each wall
				# brings its half, so they meet over the middle as an arch.
				if seg % 2 == 0:
					var rib := MeshInstance3D.new()
					var beam := BoxMesh.new()
					beam.size = Vector3(span, 3.0, 3.0)
					rib.mesh = beam
					rib.material_override = rib_mat
					rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					rib.transform = roof.transform
					rib.position -= Vector3.UP * 3.0
					piece.add_child(rib)
			var face := mid + out * 22.6
			if run.length() > 0.01:
				var look := Basis.looking_at(run.normalized(), Vector3.UP)
				# Torches on the walls once you are underground, alternating
				# sides so there is light without a forest of lamps.
				if depth > torch_depth and (seg + ramp.side) % 2 == 0:
					piece.add_child(_sconce(face + Vector3.UP * 9.0, -out))
				# Banners every third segment.
				elif seg % 3 == 0:
					var banner := MeshInstance3D.new()
					var drape := BoxMesh.new()
					drape.size = Vector3(0.3, 11.0, 4.5)
					banner.mesh = drape
					banner.material_override = cloth
					banner.basis = look
					banner.position = face + Vector3.UP * 17.0
					piece.add_child(banner)
			along = to


## The keep you start in: a walled courtyard on the castle top, towers at the
## corners, braziers either side of the gate and the gate itself at the front
## edge. Jump through it and you are on the first ramp, heading down into the
## dungeon. Walls collide so you cannot walk off the back; the rest is scenery.
func _castle(px: float, top: float) -> void:
	var castle := Node3D.new()
	castle.name = "Castle"
	add_child(castle)
	var stone := STONE_TOP.darkened(0.25)
	# Walls: left, right and back. SurfPlatform's origin is its top face.
	for w: Array in [[Vector3(px - 11.0, top + 14.0, -24.0), Vector3(2.0, 14.0, 48.0)],
			[Vector3(px + 11.0, top + 14.0, -24.0), Vector3(2.0, 14.0, 48.0)],
			[Vector3(px, top + 14.0, -49.0), Vector3(24.0, 14.0, 2.0)]]:
		var wall: SurfPlatform = PLATFORM.instantiate()
		wall.size = w[1]
		wall.color = stone
		wall.cobble = true
		wall.position = w[0]
		castle.add_child(wall)
		# Crenellations along the top.
		var along: Vector3 = Vector3(0, 0, 1) if (w[1] as Vector3).z > 10.0 else Vector3(1, 0, 0)
		var length: float = maxf((w[1] as Vector3).x, (w[1] as Vector3).z)
		var n := int(length / 4.0)
		for i in n:
			var merlon := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(2.4, 2.2, 2.4)
			merlon.mesh = box
			merlon.material_override = _stone(stone)
			merlon.position = (w[0] as Vector3) + Vector3.UP * 1.1 \
				+ along * (-length * 0.5 + 2.0 + i * 4.0)
			castle.add_child(merlon)
	# Towers at the four corners, the front pair flanking the gate.
	for corner: Vector3 in [Vector3(-12, 0, -50), Vector3(12, 0, -50), Vector3(-12, 0, 1), Vector3(12, 0, 1)]:
		var tower := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 4.0
		cyl.bottom_radius = 4.6
		cyl.height = 34.0
		tower.mesh = cyl
		tower.material_override = _stone(stone.darkened(0.1))
		tower.position = Vector3(px + corner.x, top + 10.0, corner.z)
		castle.add_child(tower)
		var roof := MeshInstance3D.new()
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = 5.6
		cone.height = 9.0
		roof.mesh = cone
		roof.material_override = _stone(Color(0.35, 0.18, 0.16))
		roof.position = tower.position + Vector3.UP * 21.5
		castle.add_child(roof)
	# The gate: an arch over the front edge, a brazier either side.
	var arch := stone_arch(18.0, 9.0, 7.0, 3.0, stone)
	arch.position = Vector3(px, top, 0.0)
	castle.add_child(arch)
	for side: float in [-1.0, 1.0]:
		castle.add_child(_brazier(Vector3(px + side * 7.5, top, -3.0)))
	# The brief, over the gate where you are looking when you spawn.
	var title := Label3D.new()
	title.text = "DESCEND INTO THE KEEP"
	title.font_size = 160
	title.outline_size = 36
	title.pixel_size = 0.008
	title.modulate = Color(1.0, 0.85, 0.5)
	title.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	# Hung in the gateway, just on the courtyard side so the arch never
	# cuts it. Once you are on the stairs it is behind you.
	title.position = Vector3(px, top + 7.0, -1.0)
	castle.add_child(title)
	var brief := Label3D.new()
	brief.text = "Surf down into the dungeon.\nKill everything.  Never slow down."
	brief.font_size = 72
	brief.outline_size = 20
	brief.pixel_size = 0.008
	brief.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	brief.position = Vector3(px, top + 5.2, -1.0)
	castle.add_child(brief)
	# The run board, on the wall to your left as you spawn (+X: you face +Z).
	var plaque := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(0.4, 10.5, 16.5)
	plaque.mesh = slab
	plaque.material_override = _flat(Color(0.18, 0.12, 0.08))
	plaque.position = Vector3(px + 9.85, top + 6.5, -16.0)
	castle.add_child(plaque)
	# Two columns: names on the left, values right-aligned on the right.
	# Two columns: names from the left edge, values up to the right edge.
	# Label3D anchors left-aligned text at its origin and right-aligned text
	# ends there, so each column sits at its edge of the plaque. Its +X runs
	# along +Z here.
	for col: Array in [["RunBoard", HORIZONTAL_ALIGNMENT_LEFT, -7.4], ["RunValues", HORIZONTAL_ALIGNMENT_RIGHT, 7.4]]:
		var board := Label3D.new()
		board.name = col[0]
		board.font_size = 44
		board.outline_size = 10
		board.pixel_size = 0.012
		board.line_spacing = 6.0
		board.modulate = Color(1.0, 0.88, 0.6)
		board.horizontal_alignment = col[1]
		board.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		board.rotation.y = -PI * 0.5
		board.position = Vector3(px + 9.6, top + 11.0, -16.0 + float(col[2]))
		castle.add_child(board)
	show_stats(_board_text)


func _stone(c: Color) -> StandardMaterial3D:
	return Cobble.material(c)


## A torch bracketed to a wall, flame and light, facing `inward`.
func _sconce(at: Vector3, inward: Vector3) -> Node3D:
	var torch := Node3D.new()
	torch.position = at
	var bracket := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.6, 2.2)
	bracket.mesh = box
	bracket.material_override = _stone(Color(0.15, 0.13, 0.12))
	bracket.position = inward * 1.0
	if inward.length() > 0.01:
		bracket.basis = Basis.looking_at(inward, Vector3.UP)
	torch.add_child(bracket)
	var flame := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.7
	sphere.height = 1.6
	flame.mesh = sphere
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.albedo_color = Color(1.0, 0.6, 0.22)
	flame.material_override = fmat
	flame.position = inward * 2.0 + Vector3.UP * 0.9
	torch.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.58, 0.28)
	light.light_energy = 5.0
	light.omni_range = 36.0
	light.omni_attenuation = 1.2
	light.position = inward * 2.5 + Vector3.UP * 1.5
	torch.add_child(light)
	return torch


## A cobblestone wall across the channel partway down a wave, with the hole
## on the left face, the right face, or high in the middle. Holes shrink with
## depth. See blocks/breach_wall.gd.
func _breach(piece: Node3D, ramps: Array[SurfRamp], length: float, gap: float, depth: float) -> void:
	var ramp := ramps[0] as SurfCurvedRamp
	var along := length * _rng.randf_range(0.45, 0.6)
	var at := ramp.centre_point(along)
	var run := ramp.centre_point(along + 2.0) - ramp.centre_point(along - 2.0)
	run.y = 0.0
	var wall: BreachWall = BREACH.new()
	var rise := ramp_width * sin(deg_to_rad(ramp_angle))
	wall.width = 2.0 * (gap + ramp_width * cos(deg_to_rad(ramp_angle))) + 14.0
	wall.height = rise + 12.0
	wall.hole_radius = lerpf(8.5, 6.0, depth)
	wall.tint = Color(0.46, 0.44, 0.45).lerp(Color(0.22, 0.19, 0.17), depth)
	# +Z along the track.
	wall.transform = Transform3D(Basis.looking_at(-run.normalized(), Vector3.UP), at)
	var lane := _rng.randi() % 3
	var target: Vector3
	match lane:
		0:
			target = ramps[0].surface_point(along, ramp_width * 0.5, 3.0)
		1:
			target = ramps[1].surface_point(along, ramp_width * 0.5, 3.0)
		_:
			target = at + Vector3.UP * rise * 0.85
	var local := wall.transform.affine_inverse() * target
	wall.hole = Vector2(local.x, local.y)
	piece.add_child(wall)


## Everything a boulder must not land on: goblins, chests and camp props, in
## piece space.
func _blockers(piece: Node3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for child in piece.get_children():
		if child is GoblinArcher or child is Chest or child is Rock:
			out.append((child as Node3D).position)
		elif String(child.name).begins_with("Camp"):
			for prop in child.get_children():
				out.append((child as Node3D).position + (prop as Node3D).position)
	return out


func _rock_tint(y: float) -> Color:
	return Color(0.46, 0.44, 0.42).lerp(Color(0.2, 0.17, 0.15), depth_at(y))
