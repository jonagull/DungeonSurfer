extends SurfLevel
class_name SurfEndless

## An endless arcade track, generated from a seed while you ride.
##
## Same seed, same track. Every run rolls a new seed unless `lock_seed` is on
## (console: `seed 1234` locks, `seed new` unlocks). Pieces are laid out by the rules in LEVELS.md -- ramps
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
## Keep the same seed across runs, to practise one track.
@export var lock_seed := false
## Every arena past piece 8 is this village layout ("street", "plaza",
## "blocks", "terrace"). Empty: villages roll, half the arenas. For screenshots.
@export var village_layout := ""
## Every camp is this warren recipe (course/warren.gd: hamlet, grove, heap,
## marsh, fort, wild), or "town" for the street villages. Empty: they roll.
## The console's `camp` command sets it.
@export var warren_recipe := ""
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
## Forks, the Warchief and camp variants roll here, so adding them never
## shifts the track a seed builds before they first appear.
var _feat_rng := RandomNumberGenerator.new()
## Zone of the piece being built (course/zones.gd).
var _zone := "dungeon"
var _last_fork := 0
var _boss_zone := -1
## Under the vault you can kick high but never fly out through the roof.
@export var soft_ceiling := true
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
## Scenery for pieces already built, run one job per physics tick. Building a
## whole piece in one tick was a 15-50 ms hitch, felt as stutter mid-surf.
## Only jobs that never touch _rng go here, so a seed builds the same level.
var _jobs: Array = []
var _deferring := false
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
	_jobs.clear()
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
	_feat_rng.seed = _seed * 49979687 + 17
	_zone = "dungeon"
	_last_fork = 0
	_boss_zone = -1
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
## line is "name|value": the halves go in the board's two columns. A line
## "LAST RUNS|" starts the second section; the title line is drawn by the
## board itself and skipped here.
func show_stats(text: String) -> void:
	_board_text = text
	var board := get_node_or_null("Castle/Board")
	if board == null:
		return
	var cols := [PackedStringArray(), PackedStringArray(), PackedStringArray(), PackedStringArray()]
	var section := 0
	for line in text.split("\n"):
		var parts := line.split("|")
		var name := parts[0]
		var value := parts[1] if parts.size() > 1 else ""
		if name == "HALL OF RUNS" or (name == "" and value == ""):
			continue
		if name == "LAST RUNS":
			section = 2
			continue
		cols[section].append(name)
		cols[section + 1].append(value)
	for i in 4:
		(board.get_child(i) as Label3D).text = "\n".join(cols[i])
	(board.get_node("RunsTitle") as Label3D).visible = not cols[2].is_empty()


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
	if not _jobs.is_empty():
		_run_job(_jobs.pop_front())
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
	_deferring = budget == 1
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
		_zone = Zones.at(_seed, _count)
		piece.set_meta("zone", _zone)
		# Before building: the canyon job can run straight away and reads it.
		piece.set_meta("depth", Zones.depth(_count))
		var arena_odds: float = Zones.get_value(_zone, "arena_odds", 0.5)
		# The Warchief holds the end of every Warcamp.
		if _zone == "warcamp" and Zones.step(_count) >= Zones.LENGTH - 6 and _prev == "both" \
				and _boss_zone != Zones.zone_index(_count):
			_boss_zone = Zones.zone_index(_count)
			_boss_arena(piece, d)
			_last_arena = _count
		elif _count > 10 and _prev == "both" and _count - _last_fork >= 14 \
				and _feat_rng.randf() < 0.3:
			_fork(piece, d)
			_last_fork = _count
		elif _count > 6 and _prev == "both" and _count - _last_arena >= 4 and _rng.randf() < arena_odds:
			_arena(piece, d)
			_last_arena = _count
		elif _count > 2 and _prev == "both" and _rng.randf() < 0.2:
			if _count > 8 and _feat_rng.randf() < 0.4:
				_drawbridge(piece)
			else:
				_pad(piece)
		else:
			_wave(piece, d)
		if _zone == "crypt":
			_raise_dead(piece)
		_toughen(piece, Zones.grunt_hp(Zones.depth(_count)))
		piece.set_meta("end_z", _end_z)
		_pieces.append(piece)
		_cull(piece)
	# A catch-up build (start, teleport, tests) wants the whole track now.
	if not _deferring:
		while not _jobs.is_empty():
			_run_job(_jobs.pop_front())


func _later(piece: Node3D, job: Callable) -> void:
	if _deferring:
		_jobs.append([piece, job])
	else:
		job.call()


func _run_job(j: Array) -> void:
	var piece := j[0] as Node3D
	if not is_instance_valid(piece):
		return
	(j[1] as Callable).call()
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
	# Depth 3+: now and then a shieldbearer on a platform in the gap you fly
	# across from the last wave to this one.
	if _prev != "pad" and Zones.depth(_count) >= 3 and _feat_rng.randf() < 0.3:
		_shieldbearer(piece, Vector3(_cx + (7.0 if _feat_rng.randf() < 0.5 else -7.0), _end_y - 7.0, _end_z + 9.0))
	var z := _end_z if _prev == "pad" else _end_z + 18.0
	var y := _end_y if _prev == "pad" else _end_y - _rng.randf_range(14.0, 20.0)
	var shape := _shape(d)
	shape.length *= _stretch()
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
		# Depth 2+: an archer in a niche cut into one of the pillars.
		if not pillars.is_empty() and Zones.depth(_count) >= 2 and _feat_rng.randf() < 0.85:
			_alcove(piece, pillars[_feat_rng.randi() % pillars.size()], cx)
	# Ice and Crypt: things crawling up the faces toward your line.
	if (_zone == "ice" or _zone == "crypt") and _feat_rng.randf() < 0.45:
		for i in 1 + _feat_rng.randi() % 2:
			var crawler := FaceCrawler.new()
			crawler.ramp = ramps[_feat_rng.randi() % ramps.size()]
			crawler.along = _feat_rng.randf_range(0.25, 0.7) * length
			crawler.up = 2.0
			crawler.bone = _zone == "crypt"
			crawler.hp = Zones.grunt_hp(Zones.depth(_count))
			piece.add_child(crawler)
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
	var depth := depth_at(y)
	_later(piece, _canyon.bind(piece, ramps, length, depth, _zone))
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
		decor.color = Zones.get_value(_zone, "wall",
			Color(0.30, 0.33, 0.38).lerp(Color(0.09, 0.08, 0.08), depth_at(y)))
		_later(piece, piece.add_child.bind(decor))

	_later(piece, _torches.bind(piece, ramps, length, depth, _zone))
	_later(piece, _arch.bind(piece, ramps, depth))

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
	var lowest := INF
	for q in profile:
		lowest = minf(lowest, q.y)
	_later(piece, ZoneDressing.below.bind(piece, _zone, centre_line, lowest))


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
	pad.color = _pad_color(top, Color(0.62, 0.58, 0.52), Color(0.24, 0.2, 0.17))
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
	_pad_camp(piece, Vector3(cx, top, z), Vector2(width, length))
	if Zones.depth(_count) >= 4 and _feat_rng.randf() < 0.4:
		_brute(piece, Vector3(cx + _feat_rng.randf_range(-5.0, 5.0), top, z + length - 7.0))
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
	ramp.material_override_color = Zones.get_value(_zone, "stone", STONE_TOP.lerp(STONE_DEEP, depth_at(pos.y)))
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
func _torches(piece: Node3D, ramps: Array[SurfRamp], length: float, d: float, zone := "dungeon") -> void:
	if d < torch_depth:
		return
	var spacing := lerpf(60.0, 32.0, clampf((d - torch_depth) / 0.5, 0.0, 1.0))
	for ramp in ramps:
		var out := -1.0 if ramp.side == SurfRamp.LEFT_WALL else 1.0
		var along := 10.0
		while along < length - 5.0:
			var at := _outer_rim(ramp, along) + Vector3(out * 2.5, 0.0, 0.0)
			piece.add_child(_brazier(at, Zones.get_value(zone, "light", Color(1.0, 0.6, 0.3))))
			along += spacing


func _brazier(at: Vector3, color := Color(1.0, 0.6, 0.3)) -> Node3D:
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
	fmat.albedo_color = color.lightened(0.1)
	flame.material_override = fmat
	flame.position = Vector3(0.0, 4.8, 0.0)
	torch.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = color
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
	# Arenas are goblin warrens (course/warren.gd), small early on -- you are
	# not fast enough yet to hop through a big one -- and bigger, taller and
	# more tangled the deeper you go. A fifth stay tiny patches throughout.
	# Now and then, deeper in, a street village instead. The camp is rolled
	# first and the pad is cut to fit it: 14 m to land on in front, a margin
	# round the sides and back.
	var town := warren_recipe == "town" or village_layout != "" \
		or (warren_recipe == "" and _count > 20 and _camp_rng.randf() < 0.15)
	var recipe := ""
	var k := {}
	var area := Vector2.ZERO
	var length := 80.0
	var width := 64.0
	if not town:
		recipe = warren_recipe if warren_recipe != "" else Warren.pick_recipe(_zone, _camp_rng)
		k = Warren.roll_knobs(recipe, _camp_rng, clampf((_count - 7) / 45.0, 0.0, 1.0))
		var ks: float = k.size
		area = Vector2(22.0 + 38.0 * ks, 20.0 + 38.0 * ks)
		width = maxf(area.x + 6.0, 28.0)
		length = 14.0 + area.y + 6.0
	var z := _end_z + 14.0
	var top := _end_y - 24.0
	var cx := _cx
	piece.set_meta("cx", cx)
	var pad: SurfPlatform = PLATFORM.instantiate()
	pad.size = Vector3(width, 3.0, length)
	pad.color = _pad_color(top, Color(0.55, 0.42, 0.36), Color(0.24, 0.16, 0.13))
	pad.cobble = true
	pad.position = Vector3(cx, top, z + length * 0.5)
	piece.add_child(pad)
	_checkpoint(piece, Vector3(cx - width * 0.3, top + 2.0, z + 5.0))
	# More of them the further you get; slow to shoot, or a crowd this size
	# would pin you to the floor with arrows.
	# First arena (piece ~7) is ~5 goblins; ~16 by piece 30, capped by 60.
	# Rolled on _camp_rng so the crowd size can be tuned without changing the
	# track a seed builds.
	var crowd := mini(3 + _count / 3 + int(10.0 * d), 32)
	# ponytail: burns the draws the old crowd took from _rng, so every seed
	# keeps the track it had. Drop when breaking old seeds is fine.
	for i in mini(10 + _count / 4 + int(6.0 * d), 32) * 3:
		_rng.randf()
	if not town:
		var ks: float = k.size
		var at := Vector3(cx + _camp_rng.randf_range(-0.4, 0.4) * (width - area.x), top, z + 14.0)
		Warren.build(self, piece, at, area, recipe, _zone, k,
			maxi(3, roundi(crowd * (0.45 + 0.55 * ks))), _camp_rng, true)
		piece.set_meta("chest_spot", "warren")
		_arena_brutes(piece, cx, top, z, width)
		piece.set_meta("warren", recipe)
		_end_z = z + length
		_end_y = top - 22.0
		_prev = "pad"
		_mark(piece, PackedVector2Array([Vector2(z, top), Vector2(z + length, top)]))
		piece.set_meta("line", PackedVector3Array([Vector3(cx, top, z), Vector3(cx, top, z + length)]))
		return
	if _count > 8:
		_village(piece, Vector3(cx, top, z), Vector2(width, length), crowd)
		piece.set_meta("chest_spot", "village")
		_arena_brutes(piece, cx, top, z, width)
		_end_z = z + length
		_end_y = top - 22.0
		_prev = "pad"
		_mark(piece, PackedVector2Array([Vector2(z, top), Vector2(z + length, top)]))
		piece.set_meta("line", PackedVector3Array([Vector3(cx, top, z), Vector3(cx, top, z + length)]))
		return
	for i in crowd:
		var goblin := _goblin(_camp_rng)
		goblin.fire_interval *= _camp_rng.randf_range(2.0, 3.2)
		goblin.position = Vector3(cx + _camp_rng.randf_range(-1.0, 1.0) * (width * 0.5 - 5.0), top,
			z + _camp_rng.randf_range(14.0, length - 4.0))
		piece.add_child(goblin)
	_camp(piece, Vector3(cx, top, z), Vector2(width, length), true)
	_arena_brutes(piece, cx, top, z + length * 0.6 - 8.0, width)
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


const VILLAGE_LAYOUTS := ["street", "plaza", "blocks", "terrace"]


## A goblin, sometimes not the plain archer. Scouts (from piece 8) are small
## and shoot fast, light arrows; brutes (from piece 15) are big, take two hits
## and fire a three-arrow volley, slowly. Rolls on `rng`.
func _goblin(rng: RandomNumberGenerator) -> GoblinArcher:
	var g: GoblinArcher = GOBLIN.instantiate()
	var r := rng.randf()
	if _count >= 15 and r < 0.15:
		g.scale = Vector3.ONE * 1.45
		g.health = 2
		g.volley = 3
		g.fire_interval = 3.4
		g.coin_drop = 12
		g.skin = Color(0.36, 0.48, 0.26)
		g.cloth = Color(0.22, 0.2, 0.24)
	elif _count >= 8 and r < 0.4:
		g.scale = Vector3.ONE * 0.8
		g.fire_interval = 1.0
		g.arrow_speed = 58.0
		g.lead = 0.35
		g.coin_drop = 3
		g.skin = Color(0.55, 0.68, 0.32)
		g.cloth = Color(0.25, 0.4, 0.5)
	return g


## A goblin village on an arena pad, in one of four layouts:
##   street   -- a main street, houses flush along both sides, side alleys
##   plaza    -- houses ringing a square with a fire and a totem in the middle
##   blocks   -- a grid of city blocks cut by narrow alleys both ways
##   terrace  -- a street whose one side climbs in 1.1 m steps to the chest
## Roofs are flat and solid: low huts you hop onto (a jump is ~1.4 m), tall
## houses you land on swooping in from the wave above. Extras roll on top: a
## walkway across the street, watchtowers, rooftop banners. The chest is a
## choice: the tallest roof (take the high line) or a dead-end alley or yard
## (costs you speed). The front, where you land, and the back, which butts the
## next ramp, stay open.
## Rolls on _camp_rng, so a village never changes the track a seed builds.
## The Goblin Town Planner artifact draws the same layouts from above.
func _village(piece: Node3D, at: Vector3, size: Vector2, crowd: int) -> void:
	var rng := _camp_rng
	var town := Node3D.new()
	town.name = "CampVillage"
	town.add_to_group("camp")
	town.position = at
	piece.add_child(town)
	var layout: String = village_layout if village_layout != "" \
		else VILLAGE_LAYOUTS[rng.randi() % VILLAGE_LAYOUTS.size()]
	town.set_meta("layout", layout)
	var t := {"rng": rng, "size": size, "hw": size.x * 0.5, "front": 16.0, "back": 12.0,
		"houses": [], "alleys": [], "street_x": 0.0, "street_half": 0.0,
		"centre": Vector3.INF, "summit": -1}
	match layout:
		"plaza":
			_lay_plaza(t)
		"blocks":
			_lay_blocks(t)
		"terrace":
			_lay_street(t, true)
		_:
			_lay_street(t, false)
	_lay_towers(t)

	var hw: float = t.hw
	var walls := [Color(0.42, 0.30, 0.19), Color(0.36, 0.33, 0.27), Color(0.47, 0.38, 0.27),
		Color(0.30, 0.25, 0.22), Color(0.40, 0.27, 0.24)]
	var cloth := [Color(0.55, 0.20, 0.14), Color(0.42, 0.36, 0.22), Color(0.30, 0.34, 0.22)]
	var depth := depth_at(at.y)
	var lots: Array[Rect2] = []
	var roofs: Array[Vector3] = []
	var lookouts: Array[Vector3] = []
	for hs: Array in t.houses:
		var r: Rect2 = hs[0]
		var h: float = hs[1]
		var face: Vector3 = hs[2]
		var tower: bool = hs.size() > 3
		var centre := Vector3(r.get_center().x, 0.0, r.get_center().y)
		var house: SurfPlatform = PLATFORM.instantiate()
		house.size = Vector3(r.size.x, h, r.size.y)
		var wall: Color = Color(0.36, 0.35, 0.34) if tower else walls[rng.randi() % walls.size()]
		house.color = wall.lerp(Color(0.16, 0.12, 0.1), depth * 0.6)
		house.cobble = tower
		house.position = centre + Vector3(0.0, h, 0.0)
		town.add_child(house)
		lots.append(r)
		var roof := centre + Vector3(0.0, h, 0.0)
		if tower:
			lookouts.append(roof)
			town.add_child(_pole(roof + Vector3(1.0, 0.0, 1.0), cloth[0], wall))
			continue
		roofs.append(roof)
		var banner: Color = cloth[rng.randi() % cloth.size()] if h > 4.0 and rng.randf() < 0.3 else Color.BLACK
		_later(piece, _house_dressing.bind(town, centre, house.size, face, house.color, banner))
		# A step in front of a low hut, so you can hop up from the ground.
		if h > 1.8 and h < 2.6 and rng.randf() < 0.7:
			var reach := (r.size.x if face.x != 0.0 else r.size.y) * 0.5 + 1.3
			var sp := centre + face * reach
			if absf(sp.x) < hw - 1.5 and sp.z > 2.0:
				var step: SurfPlatform = PLATFORM.instantiate()
				step.size = Vector3(2.4, 1.1, 2.4)
				step.color = Color(0.42, 0.29, 0.16)
				step.position = sp + Vector3(0.0, 1.1, 0.0)
				town.add_child(step)

	# A walkway across the street between tall houses: duck under or run over.
	if t.street_half > 0.0:
		var tall := roofs.filter(func(r: Vector3) -> bool: return r.y > 5.0)
		if tall.size() >= 2 and rng.randf() < 0.6:
			var bridge: SurfPlatform = PLATFORM.instantiate()
			bridge.size = Vector3(t.street_half * 2.0 + 1.0, 0.7, 3.5)
			bridge.color = Color(0.32, 0.22, 0.13)
			bridge.position = Vector3(t.street_x, 5.0, (tall[rng.randi() % tall.size()] as Vector3).z)
			town.add_child(bridge)
		for i in 2:
			var bz := lerpf(t.front, size.y - t.back, (i + 0.5) / 2.0)
			town.add_child(_brazier(Vector3(t.street_x + (t.street_half - 1.2) * (1.0 if i % 2 == 0 else -1.0), 0.0, bz)))
	if t.centre != Vector3.INF:
		var c: Vector3 = t.centre
		town.add_child(_campfire(c, 1.3))
		town.add_child(_totem(c + Vector3(3.5, 0.0, 2.5), cloth[rng.randi() % cloth.size()]))

	# The chest: the terrace's summit (towers are laid last, so a house's
	# index is its roof's), else the tallest roof or an alley.
	if t.summit >= 0:
		_chest(piece, at + roofs[mini(t.summit, roofs.size() - 1)])
	else:
		var best := Vector3.ZERO
		for r in roofs:
			if r.y > best.y:
				best = r
		var alleys: Array = t.alleys
		if (rng.randf() < 0.5 or alleys.is_empty()) and best.y > 0.0:
			_chest(piece, at + best)
			(piece.get_child(-1) as Chest).magnet_range = 8.0
		elif not alleys.is_empty():
			_chest(piece, at + (alleys[rng.randi() % alleys.size()] as Vector3))
		else:
			_chest(piece, at + Vector3(0.0, 0.0, size.y - t.back * 0.5))

	# Goblins: one atop every watchtower, a share round the plaza fire and on
	# roofs, the rest on the ground clear of the houses.
	for i in crowd:
		var goblin := _goblin(rng)
		goblin.fire_interval *= rng.randf_range(2.0, 3.2)
		var p := Vector3.ZERO
		if i < lookouts.size():
			p = lookouts[i]
		elif t.centre != Vector3.INF and rng.randf() < 0.35:
			var a := rng.randf() * TAU
			p = (t.centre as Vector3) + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(4.0, 6.0)
		elif not roofs.is_empty() and rng.randf() < 0.4:
			p = roofs[rng.randi() % roofs.size()] + Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-2.0, 2.0))
		else:
			for tries in 12:
				p = Vector3(rng.randf_range(-hw + 3.0, hw - 3.0), 0.0, rng.randf_range(t.front, size.y - t.back))
				var free := true
				for lot in lots:
					if lot.grow(1.2).has_point(Vector2(p.x, p.z)):
						free = false
						break
				if free:
					break
		goblin.position = at + p
		piece.add_child(goblin)


## street / terrace: a main street, a row of houses down each side. On a
## terrace one row is a staircase instead, rising 1.1 m a house to the chest.
func _lay_street(t: Dictionary, terrace: bool) -> void:
	var rng: RandomNumberGenerator = t.rng
	t.street_x = rng.randf_range(-0.12, 0.12) * (t.size as Vector2).x
	t.street_half = rng.randf_range(4.0, 7.0)
	var climb_side := -1.0 if rng.randf() < 0.5 else 1.0
	for side: float in [-1.0, 1.0]:
		_lay_row(t, side, t.street_x + side * t.street_half, terrace and side == climb_side)


func _lay_row(t: Dictionary, side: float, inner: float, climb: bool) -> void:
	var rng: RandomNumberGenerator = t.rng
	var size: Vector2 = t.size
	var houses: Array = t.houses
	var span := absf(side * (float(t.hw) - 1.0) - inner)
	var z: float = t.front + (0.0 if climb else rng.randf_range(0.0, 4.0))
	var steps := 0
	var face := Vector3(-side, 0.0, 0.0)
	while true:
		var d := rng.randf_range(5.0, 6.5) if climb else rng.randf_range(7.0, 14.0)
		if z + d > size.y - t.back:
			break
		var w := minf(rng.randf_range(9.0, 15.0), span)
		var h := 0.0
		if climb:
			steps += 1
			h = 1.1 * steps
		else:
			h = rng.randf_range(1.9, 2.4) if rng.randf() < 0.35 else rng.randf_range(4.5, 9.0)
		houses.append([Rect2(inner if side > 0.0 else inner - w, z, w, d), h, face])
		if climb:
			t.summit = houses.size() - 1
			z += d
			continue
		# Behind it, toward the pad's edge, sometimes a low shed.
		var left := span - w - 3.0
		if left > 5.0 and rng.randf() < 0.6:
			var sw := minf(rng.randf_range(5.0, 9.0), left)
			var sd := d * rng.randf_range(0.5, 0.9)
			var sx := inner + side * (w + 3.0) + (0.0 if side > 0.0 else -sw)
			houses.append([Rect2(sx, z + rng.randf_range(0.0, d - sd), sw, sd),
				rng.randf_range(2.0, 3.4), face])
		z += d
		# A side alley to the next house, out to the pad's edge. Not every
		# gap: some houses share a wall.
		var gap := rng.randf_range(3.5, 6.0) if rng.randf() < 0.7 else 0.4
		if gap > 1.0:
			(t.alleys as Array).append(Vector3(side * (float(t.hw) - 3.0), 0.0, z + gap * 0.5))
		z += gap


## plaza: houses in a ring round a square, the way through left open.
func _lay_plaza(t: Dictionary) -> void:
	var rng: RandomNumberGenerator = t.rng
	var size: Vector2 = t.size
	var hw: float = t.hw
	var houses: Array = t.houses
	var c := Vector2(rng.randf_range(-6.0, 6.0), lerpf(t.front, size.y - t.back, 0.5))
	t.centre = Vector3(c.x, 0.0, c.y)
	var radius := rng.randf_range(8.0, 11.0)
	var n := 10 + rng.randi() % 3
	var taken: Array[Rect2] = []
	for i in n:
		var a := TAU * (i + rng.randf_range(-0.15, 0.15)) / n
		var dir := Vector2(sin(a), cos(a))
		# Nothing square in front of or behind the square: that is the way through.
		if absf(dir.x) < 0.38:
			continue
		var w := rng.randf_range(6.0, 9.0)
		var d := rng.randf_range(6.0, 9.0)
		var p := c + dir * (radius + maxf(w, d) * 0.5)
		var r := Rect2(p.x - w * 0.5, p.y - d * 0.5, w, d)
		if not _lot_fits(t, r, taken):
			continue
		taken.append(r)
		var to_c := c - p
		var face := Vector3(signf(to_c.x), 0.0, 0.0) if absf(to_c.x) > absf(to_c.y) \
			else Vector3(0.0, 0.0, signf(to_c.y))
		var h := rng.randf_range(1.9, 2.4) if rng.randf() < 0.3 else rng.randf_range(4.0, 8.0)
		houses.append([r, h, face])
		# Behind each house, out toward the edge: the dead ends.
		var back := c + dir * (radius + maxf(w, d) + 4.0)
		if absf(back.x) < hw - 2.0 and back.y > t.front and back.y < size.y - t.back:
			(t.alleys as Array).append(Vector3(back.x, 0.0, back.y))
	# Sheds in the corners outside the ring.
	for i in 16:
		var w := rng.randf_range(5.0, 8.0)
		var d := rng.randf_range(5.0, 8.0)
		var r := Rect2(rng.randf_range(-hw + 1.0, hw - 1.0 - w),
			rng.randf_range(t.front, size.y - t.back - d), w, d)
		if r.get_center().distance_to(c) < radius + 10.0 or not _lot_fits(t, r, taken):
			continue
		taken.append(r)
		houses.append([r, rng.randf_range(2.0, 3.4), Vector3(-signf(r.get_center().x), 0.0, 0.0)])


## blocks: a grid of 3-4 by 3-4 city blocks with 3.5-5 m alleys both ways.
## Some blocks are yards (open, where a chest may hide); some split in two
## houses of different heights, so a roof steps down mid-block.
func _lay_blocks(t: Dictionary) -> void:
	var rng: RandomNumberGenerator = t.rng
	var size: Vector2 = t.size
	var hw: float = t.hw
	var houses: Array = t.houses
	var cols := 3 + rng.randi() % 2
	var rows := 3 + rng.randi() % 2
	var alley := rng.randf_range(3.5, 5.0)
	var x0 := -hw + 2.0
	var z0: float = t.front
	var cw: float = (hw * 2.0 - 4.0 - alley * (cols - 1)) / cols
	var rh: float = (size.y - t.back - z0 - alley * (rows - 1)) / rows
	for ci in cols:
		for ri in rows:
			var r := Rect2(x0 + ci * (cw + alley), z0 + ri * (rh + alley), cw, rh)
			var c := r.get_center()
			var face := Vector3(-signf(c.x), 0.0, 0.0) if absf(c.x) > 4.0 else Vector3(0.0, 0.0, -1.0)
			var roll := rng.randf()
			if roll < 0.18:
				(t.alleys as Array).append(Vector3(c.x, 0.0, c.y))
				continue
			var h := rng.randf_range(1.9, 2.4) if rng.randf() < 0.3 else rng.randf_range(3.5, 8.5)
			if roll < 0.45:
				var cut := r.size.x * rng.randf_range(0.35, 0.65)
				houses.append([Rect2(r.position, Vector2(cut, r.size.y)), h, face])
				houses.append([Rect2(r.position + Vector2(cut, 0.0), Vector2(r.size.x - cut, r.size.y)),
					maxf(h + rng.randf_range(-3.0, 3.0), 1.9), face])
			else:
				houses.append([r, h, face])


## Watchtowers on any layout: tall and thin by the pad's edge, a goblin on top.
func _lay_towers(t: Dictionary) -> void:
	var rng: RandomNumberGenerator = t.rng
	if rng.randf() > 0.4:
		return
	var taken: Array[Rect2] = []
	for hs: Array in t.houses:
		taken.append(hs[0])
	for i in 1 + rng.randi() % 2:
		for tries in 8:
			var side := -1.0 if rng.randf() < 0.5 else 1.0
			var p := Vector2(side * (float(t.hw) - 2.5),
				rng.randf_range(t.front, (t.size as Vector2).y - t.back - 3.0))
			var r := Rect2(p.x - 1.6, p.y - 1.6, 3.2, 3.2)
			if _lot_fits(t, r, taken):
				taken.append(r)
				(t.houses as Array).append([r, rng.randf_range(10.0, 14.0), Vector3(-side, 0.0, 0.0), "tower"])
				break


## Inside the town's build area and clear of `taken` by a 1.5 m alley.
func _lot_fits(t: Dictionary, r: Rect2, taken: Array[Rect2]) -> bool:
	var size: Vector2 = t.size
	var hw: float = t.hw
	if r.position.x < -hw + 1.0 or r.end.x > hw - 1.0 or r.position.y < t.front \
			or r.end.y > size.y - t.back:
		return false
	for o in taken:
		if o.grow(1.5).intersects(r):
			return false
	return true


## A carved totem: stacked blocks with a skull-pale top and a banner.
func _totem(at: Vector3, cloth: Color) -> Node3D:
	var totem := Node3D.new()
	totem.position = at
	var wood := _flat(Color(0.33, 0.2, 0.12))
	var y := 0.0
	for i in 4:
		var s := 1.3 - i * 0.15
		var block := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(s, 1.3, s)
		block.mesh = box
		block.material_override = wood if i < 3 else _flat(Color(0.82, 0.78, 0.66))
		block.position.y = y + 0.65
		block.rotation.y = i * 0.4
		totem.add_child(block)
		y += 1.3
	totem.add_child(_pole(Vector3(0.9, 0.0, 0.0), cloth, Color(0.33, 0.2, 0.12)))
	return totem


## Doors, glowing windows, an overhanging roof slab and maybe a banner on one
## house. Scenery only, built a tick later. `face` is the way the front looks.
func _house_dressing(town: Node3D, centre: Vector3, size: Vector3, face: Vector3, wall: Color,
		banner: Color) -> void:
	if not is_instance_valid(town):
		return
	var slab := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(size.x + 0.8, 0.35, size.z + 0.8)
	slab.mesh = sb
	slab.material_override = _flat(wall.darkened(0.45))
	slab.position = centre + Vector3(0.0, size.y - 0.17, 0.0)
	town.add_child(slab)
	if banner != Color.BLACK:
		town.add_child(_pole(centre + Vector3(size.x * 0.35, size.y, size.z * 0.35), banner, wall))
	if size.y < 1.8:
		return
	# The front wall, and the axis that runs along it.
	var half := (size.x if face.x != 0.0 else size.z) * 0.5
	var front := centre + face * (half + 0.05)
	var along := Vector3(0.0, 0.0, 1.0) if face.x != 0.0 else Vector3(1.0, 0.0, 0.0)
	var length := size.z if face.x != 0.0 else size.x
	var flat := Vector3(0.2, 1.0, 1.0) if face.x != 0.0 else Vector3(1.0, 1.0, 0.2)
	if size.y > 3.5:
		var door := MeshInstance3D.new()
		var db := BoxMesh.new()
		db.size = flat * Vector3(1.6, 2.6, 1.6)
		door.mesh = db
		door.material_override = _flat(Color(0.1, 0.07, 0.05))
		door.position = front + Vector3(0.0, 1.3, 0.0)
		town.add_child(door)
	var lit := _village_window()
	var rows := 1 if size.y < 5.5 else 2
	for row in rows:
		for col: float in [-0.3, 0.3]:
			var win := MeshInstance3D.new()
			var wb := BoxMesh.new()
			wb.size = flat * Vector3(0.8, 0.9, 0.8)
			win.mesh = wb
			win.material_override = lit
			win.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			win.position = front + along * col * length + Vector3(0.0, minf(2.2 + row * 2.4, size.y - 0.9), 0.0)
			town.add_child(win)


static var _window_mat: StandardMaterial3D


func _village_window() -> StandardMaterial3D:
	if _window_mat == null:
		_window_mat = StandardMaterial3D.new()
		_window_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_window_mat.albedo_color = Color(1.0, 0.68, 0.3)
	return _window_mat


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
		var ring := clampi(1 + _count / 12, 1, 3) + rng.randi() % 3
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
## `clear_of`: ramps the roof must clear as well (a fork's inner lanes).
func _canyon(piece: Node3D, ramps: Array[SurfRamp], length: float, depth: float, zone := "dungeon",
		clear_of: Array[SurfRamp] = []) -> void:
	if not canyon_walls:
		return
	var mat := Cobble.material(Zones.get_value(zone, "wall",
		Color(0.40, 0.41, 0.46).lerp(Color(0.17, 0.14, 0.13), depth)))
	var light: Color = Zones.get_value(zone, "light", Color(1.0, 0.58, 0.28))
	var roof_line := PackedVector2Array()
	var step := 24.0
	# The roof comes down as you go deeper, measured from the highest point of
	# the wave under it -- never less than 26 m, so a kick off the top edge
	# never meets it.
	var roof_up := lerpf(55.0, 26.0, depth)
	var cloth := _stone(Zones.get_value(zone, "cloth", Color(0.45, 0.08, 0.07)))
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
			var roof_y := INF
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
				for r in ramps + clear_of:
					for k in 7:
						top = maxf(top, r.edge_point(lerpf(along - 4.0, to + 4.0, k / 6.0)).y)
				# On a bend the slab, square to the curve, also reaches over
				# stretches of the wave well before or after its own: clear
				# every edge that falls inside its z span too.
				var z_lo := minf(a.z, b.z) - 6.0
				var z_hi := maxf(a.z, b.z) + 6.0
				for r in ramps + clear_of:
					var t := 0.0
					while t <= length:
						var e: Vector3 = r.edge_point(t)
						if e.z > z_lo and e.z < z_hi:
							top = maxf(top, e.y)
						t += 4.0
				roof.position = c + out * (span * 0.5)
				roof.position.y = top + roof_up + 2.0
				roof.set_meta("roof", true)
				roof_y = roof.position.y - 2.0
				roof_line.append(Vector2(roof.position.z, roof_y))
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
				if (depth > torch_depth or zone != "dungeon") and (seg + ramp.side) % 2 == 0:
					piece.add_child(_sconce(face + Vector3.UP * 9.0, -out, light))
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
				ZoneDressing.segment(piece, zone, seg, face, out, run.normalized(), c, roof_y)
				# Depth 4+: an arrow slit in the wall now and then.
				if int(piece.get_meta("depth", 1)) >= 4 and (seg * 7 + int(face.z)) % 12 == 0:
					var slit := WallSlit.new()
					slit.position = face + Vector3.UP * 13.0
					slit.basis = Basis.looking_at(-out, Vector3.UP)
					piece.add_child(slit)
				# Depth 2+: an archer in a niche cut into the wall.
				elif int(piece.get_meta("depth", 1)) >= 2 and (seg * 5 + int(face.z)) % 17 == 4:
					_wall_alcove(piece, face, out)
			along = to
	if roof_line.size() > 1:
		var pts := Array(roof_line)
		pts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		piece.set_meta("roof", PackedVector2Array(pts))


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
	castle.add_child(_run_board(Vector3(px + 9.85, top, -16.0)))
	castle.add_child(Guild.build(self, px, top))
	show_stats(_board_text)


func _stone(c: Color) -> StandardMaterial3D:
	return Cobble.material(c)


## A torch bracketed to a wall, flame and light, facing `inward`.
func _sconce(at: Vector3, inward: Vector3, color := Color(1.0, 0.58, 0.28)) -> Node3D:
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
	fmat.albedo_color = color.lightened(0.15)
	flame.material_override = fmat
	flame.position = inward * 2.0 + Vector3.UP * 0.9
	torch.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = color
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
	var wall: Variant = Zones.get_value(_zone, "wall")
	if wall != null:
		return (wall as Color).lightened(0.15)
	return Color(0.46, 0.44, 0.42).lerp(Color(0.2, 0.17, 0.15), depth_at(y))


func _pad_color(y: float, top: Color, deep: Color) -> Color:
	return Zones.get_value(_zone, "pad", top.lerp(deep, depth_at(y)))


## Depth tier at a track-space z (course/zones.gd), without moving the cursor.
func depth_tier_at_z(tz: float) -> int:
	for piece in _pieces:
		if float(piece.get_meta("end_z", INF)) >= tz:
			return piece.get_meta("depth", 1)
	return Zones.depth(_count)


## Depth tier where p is.
func depth_tier(p: Vector3) -> int:
	if _pieces.is_empty():
		return 1
	track_z(p)
	return _pieces[_cur].get_meta("depth", 1)


## Zone at a track-space z, without moving the player's piece cursor.
func zone_at_z(tz: float) -> String:
	for piece in _pieces:
		if float(piece.get_meta("end_z", INF)) >= tz:
			return piece.get_meta("zone", "dungeon")
	return _zone


## The zone you are in at p.
func zone_at(p: Vector3) -> String:
	if _pieces.is_empty():
		return "dungeon"
	track_z(p)
	return _pieces[_cur].get_meta("zone", "dungeon")


## How high p may go here: just under the vault. INF where there is none.
func ceiling_height(p: Vector3) -> float:
	if not soft_ceiling or _pieces.is_empty():
		return INF
	track_z(p)
	var lowest := INF
	for i in range(maxi(_cur - 1, 0), mini(_cur + 2, _pieces.size())):
		var piece := _pieces[i]
		if not piece.has_meta("roof"):
			continue
		var line: PackedVector2Array = piece.get_meta("roof")
		var z := piece.to_local(p).z
		if z < line[0].x - 6.0 or z > line[-1].x + 6.0:
			continue
		lowest = minf(lowest, _profile_y(line, z))
	return lowest


## Waves stretch when you are fast, so you land on them instead of flying
## clean over: 1x up to 35 m/s, 1.8x by 80. Reads your speed as the piece is
## built (~build_ahead in front of you).
func _stretch() -> float:
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer if is_inside_tree() else null
	if player == null:
		return 1.0
	return 1.0 + clampf((player.get_horizontal_speed() - 35.0) / 45.0, 0.0, 1.0) * 0.8


## A pad rolls one of a few camps, so they are not all the same lookout. The
## goblins the pad itself placed are always there; these add to them.
func _pad_camp(piece: Node3D, at: Vector3, size: Vector2) -> void:
	# A third of pads get a tiny warren: a few huts, a mushroom or two.
	if warren_recipe != "town" and _camp_rng.randf() < 0.33:
		var recipe := "hamlet" if _camp_rng.randf() < 0.6 else "grove"
		var k := Warren.roll_knobs(recipe, _camp_rng, 0.0)
		k.size = 0.0
		Warren.build(self, piece, at + Vector3(0.0, 0.0, 6.0), Vector2(size.x - 6.0, size.y - 8.0),
			recipe, _zone, k, 1, _camp_rng, false)
		return
	var war := _zone == "warcamp"
	var r := _feat_rng.randf()
	if r < (0.15 if war else 0.4):
		_camp(piece, at, size, false)
	elif r < (0.55 if war else 0.65):
		var side := 1.0 if _feat_rng.randf() < 0.5 else -1.0
		_nest(piece, at + Vector3(side * (size.x * 0.5 - 5.0), 0.0, size.y - 7.0),
			2 + _feat_rng.randi() % 2)
	elif r < 0.85:
		_palisade(piece, at, size)
	else:
		_ruins(piece, at, size)


## An archer nest: a deck on stilts with archers on it, shooting down.
func _nest(piece: Node3D, at: Vector3, archers: int) -> void:
	var nest := Node3D.new()
	nest.name = "CampNest"
	nest.add_to_group("camp")
	nest.position = at
	piece.add_child(nest)
	var wood := _flat(Color(0.36, 0.24, 0.14))
	var h := 7.0
	for c: Vector2 in [Vector2(-2.2, -2.2), Vector2(2.2, -2.2), Vector2(-2.2, 2.2), Vector2(2.2, 2.2)]:
		nest.add_child(_part_box(Vector3(c.x, h * 0.5, c.y), Vector3(0.5, h, 0.5), wood))
	nest.add_child(_part_box(Vector3(0.0, h, 0.0), Vector3(6.0, 0.6, 6.0), wood))
	for side: float in [-1.0, 1.0]:
		nest.add_child(_part_box(Vector3(side * 2.9, h + 0.8, 0.0), Vector3(0.3, 1.2, 6.0), wood))
	for i in archers:
		var goblin: Node3D = GOBLIN.instantiate()
		goblin.position = at + Vector3(-1.6 + 1.6 * i, h + 0.3, 0.5)
		piece.add_child(goblin)


## Sharpened stakes down both sides, two goblins dug in behind them.
func _palisade(piece: Node3D, at: Vector3, size: Vector2) -> void:
	var camp := Node3D.new()
	camp.name = "CampPalisade"
	camp.add_to_group("camp")
	camp.position = at
	piece.add_child(camp)
	var wood := _flat(Color(0.36, 0.24, 0.14))
	var hw := size.x * 0.5
	for side: float in [-1.0, 1.0]:
		var z := 3.0
		while z < size.y - 3.0:
			var stake := MeshInstance3D.new()
			var cone := CylinderMesh.new()
			cone.top_radius = 0.0
			cone.bottom_radius = 0.45
			cone.height = 3.2
			cone.radial_segments = 6
			stake.mesh = cone
			stake.material_override = wood
			stake.position = Vector3(side * (hw - 1.2), 1.3, z)
			stake.rotation.z = -side * 0.45
			camp.add_child(stake)
			z += 1.6
	for i in 2:
		var goblin: Node3D = GOBLIN.instantiate()
		goblin.position = at + Vector3((1.0 if i == 0 else -1.0) * (hw - 3.0), 0.0,
			_feat_rng.randf_range(5.0, size.y - 5.0))
		piece.add_child(goblin)


## No camp at all: broken pillars, and sometimes a chest someone left behind.
func _ruins(piece: Node3D, at: Vector3, size: Vector2) -> void:
	var camp := Node3D.new()
	camp.name = "CampRuins"
	camp.add_to_group("camp")
	camp.position = at
	piece.add_child(camp)
	var stone := _stone(_rock_tint(at.y))
	for i in 3:
		var side := 1.0 if i % 2 == 0 else -1.0
		var h := _feat_rng.randf_range(2.0, 7.0)
		camp.add_child(_part_box(Vector3(side * (size.x * 0.5 - 2.5), h * 0.5,
			_feat_rng.randf_range(3.0, size.y - 3.0)), Vector3(2.2, h, 2.2), stone))
	if _feat_rng.randf() < 0.5:
		_chest(piece, at + Vector3(_feat_rng.randf_range(-5.0, 5.0), 0.0, size.y * 0.5))


func _part_box(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	m.mesh = box
	m.material_override = mat
	m.position = pos
	return m


## The track splits mid-surf. Off the last wave you drop onto a wedge: the
## two lanes' inner walls meet in a crest, and a wall rises out of it, so you
## pick a side as you land. SAFE is gentle and empty; PERIL is a steep double
## dip with towers, pillars and a rich chest. A wide pad catches both.
func _fork(piece: Node3D, d: float) -> void:
	var cx := _cx
	piece.set_meta("cx", cx)
	piece.set_meta("fork", true)
	var z := _end_z + 18.0
	var y := _end_y - _feat_rng.randf_range(14.0, 18.0)
	var length := 120.0 * _stretch()
	var reach := ramp_width * cos(deg_to_rad(ramp_angle))
	var rise := ramp_width * sin(deg_to_rad(ramp_angle))
	# Each lane sits so its inner top edge lands on the centre line: the two
	# inner walls make one wedge there.
	var safe_gap := 7.0
	var peril_gap := 5.0
	var safe_x := cx - (safe_gap + reach)
	var peril_x := cx + (peril_gap + reach)
	var easy := {"name": "banana", "length": length, "drop": 10.0, "dip": 11.0, "dips": 1,
		"kick": 0.55, "bend": 0.0}
	var hard := {"name": "coaster", "length": length, "drop": 10.0, "dip": 15.0 + 4.0 * d,
		"dips": 2, "kick": 0.6, "bend": 0.0}
	var safe_out := _ramp(piece, Vector3(safe_x, y, z), easy, safe_gap, SurfRamp.LEFT_WALL)
	var safe_in := _ramp(piece, Vector3(safe_x, y, z), easy, safe_gap, SurfRamp.RIGHT_WALL)
	var peril_in := _ramp(piece, Vector3(peril_x, y, z), hard, peril_gap, SurfRamp.LEFT_WALL)
	var peril_out := _ramp(piece, Vector3(peril_x, y, z), hard, peril_gap, SurfRamp.RIGHT_WALL)
	piece.set_meta("cp", checkpoints.size())
	_checkpoint(piece, safe_out.surface_point(15.0, ramp_width - 4.0, 3.0))

	# The splitter: a wall up out of the crest, starting a little way in so
	# you land on the wedge and slide off it before it rises. It collides.
	var start := 22.0
	var wall := StaticBody3D.new()
	wall.name = "Splitter"
	var stone := _stone(_rock_tint(y).darkened(0.15))
	var step := 12.0
	var along := start
	while along < length - 4.0:
		var to := minf(along + step, length - 4.0)
		var a: Vector3 = safe_in.edge_point(along)
		var b: Vector3 = safe_in.edge_point(to)
		var crest := maxf(a.y, b.y)
		var h := 26.0
		var mid := Vector3(cx, crest + h * 0.5 - 2.0, (a.z + b.z) * 0.5)
		var box := BoxShape3D.new()
		box.size = Vector3(4.0, h, to - along + 0.5)
		var shape := CollisionShape3D.new()
		shape.shape = box
		shape.position = mid
		wall.add_child(shape)
		var mesh := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = box.size
		mesh.mesh = bm
		mesh.material_override = stone
		mesh.position = mid
		wall.add_child(mesh)
		along = to
	piece.add_child(wall)
	# The prow: the wall's front edge, with the choice written on each side.
	var prow: Vector3 = safe_in.edge_point(start)
	_fork_sign(piece, Vector3(cx - 9.0, prow.y + 6.0, prow.z - 2.0), "SAFE", Color(0.55, 0.95, 0.6))
	_fork_sign(piece, Vector3(cx + 9.0, prow.y + 6.0, prow.z - 2.0), "PERIL", Color(1.0, 0.4, 0.3))
	# A banner down each side of the prow, in its lane's colour. Riding +Z,
	# -X (SAFE) is on your right.
	for side: float in [-1.0, 1.0]:
		var drape := MeshInstance3D.new()
		var cloth := BoxMesh.new()
		cloth.size = Vector3(0.3, 16.0, 6.0)
		drape.mesh = cloth
		drape.material_override = _flat(Color(0.25, 0.6, 0.3) if side < 0.0 else Color(0.65, 0.12, 0.08))
		drape.position = Vector3(cx + side * 2.2, prow.y + 12.0, prow.z + 4.0)
		piece.add_child(drape)

	# Peril earns its name: towers and skiffs at full difficulty (outboard of
	# its outer wall only, never over the splitter), a pillar slalom, and a
	# floating chest that rolls like one 40 waves further on.
	var peril: Array[SurfRamp] = [peril_out, peril_in]
	_enemies(piece, [peril_out] as Array[SurfRamp], length, 1.0)
	EndlessDressing.slalom(piece, _slalom_rng, peril, length, _blockers(piece),
		_rock_tint(y).darkened(0.1), ramp_angle, [])
	var mid_p := (peril_out as SurfCurvedRamp).centre_point(length * 0.6)
	_chest(piece, mid_p + Vector3.UP * rise * 0.7)
	var prize := piece.get_child(-1) as Chest
	prize.luck = minf(prize.luck + 0.4, 1.0)
	prize.magnet_range = 12.0
	prize.add_to_group("floating_chest")

	# Canyon, roof and torches outboard of the two outer walls only.
	var outer: Array[SurfRamp] = [safe_out, peril_out]
	var all: Array[SurfRamp] = [safe_out, safe_in, peril_in, peril_out]
	var depth := depth_at(y)
	_later(piece, _canyon.bind(piece, outer, length, depth, _zone, all))
	_later(piece, _torches.bind(piece, outer, length, depth, _zone))

	# Both lanes end at the same height; one wide pad catches them.
	var end_safe := (safe_out as SurfCurvedRamp).centre_point(length)
	var end_peril := (peril_out as SurfCurvedRamp).centre_point(length)
	var mz := maxf(end_safe.z, end_peril.z) + 12.0
	var mtop := minf(end_safe.y, end_peril.y) - 22.0
	var merge_len := 40.0
	var width := (peril_x - safe_x) + 70.0
	_wide_pad(piece, Vector3(cx, mtop, mz), Vector2(width, merge_len))
	_checkpoint(piece, Vector3(cx, mtop + 2.0, mz + 8.0))

	# Respawn floor: the lower of the lanes' low edges, then the pad.
	var profile := PackedVector2Array()
	var line := PackedVector3Array()
	var steps := int(ceil(length / 5.0))
	for i in steps + 1:
		var t := length * i / steps
		var low := INF
		for ramp in all:
			low = minf(low, ramp.bottom_point(t).y)
		var c := (safe_out as SurfCurvedRamp).centre_point(t)
		profile.append(Vector2(c.z, low))
		line.append(Vector3(cx, c.y, c.z))
	profile.append(Vector2(mz, mtop))
	profile.append(Vector2(mz + merge_len, mtop))
	line.append(Vector3(cx, mtop, mz + merge_len))
	_mark(piece, profile)
	piece.set_meta("line", line)
	_end_z = mz + merge_len
	_end_y = mtop - 22.0
	_cx = cx
	_prev = "pad"


func _wide_pad(piece: Node3D, front: Vector3, size: Vector2) -> SurfPlatform:
	var pad: SurfPlatform = PLATFORM.instantiate()
	pad.size = Vector3(size.x, 3.0, size.y)
	pad.color = _pad_color(front.y, Color(0.6, 0.56, 0.5), Color(0.24, 0.2, 0.17))
	pad.cobble = true
	pad.position = front + Vector3(0.0, 0.0, size.y * 0.5)
	piece.add_child(pad)
	return pad


## A banner on a pole with a big word over it, so the choice reads from the air.
func _fork_sign(piece: Node3D, at: Vector3, text: String, color: Color) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 220
	label.outline_size = 24
	label.pixel_size = 0.02
	label.modulate = color
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.no_depth_test = true
	label.position = at + Vector3.UP * 10.0
	piece.add_child(label)


## The end of a Warcamp: a fortified arena held by the Warchief. A gate bars
## the far end until he falls; then it drops, a legendary chest appears where
## he fell and the track carries on.
func _boss_arena(piece: Node3D, d: float) -> void:
	var length := 90.0
	var width := 72.0
	var z := _end_z + 14.0
	var top := _end_y - 24.0
	var cx := _cx
	piece.set_meta("cx", cx)
	piece.set_meta("boss", true)
	var pad := _wide_pad(piece, Vector3(cx, top, z), Vector2(width, length))
	pad.color = Color(0.40, 0.30, 0.20)
	piece.set_meta("cp", checkpoints.size())
	_checkpoint(piece, Vector3(cx, top + 2.0, z + 6.0))
	_camp(piece, Vector3(cx, top, z), Vector2(width, length), true)

	# He has the run of the back of the arena, banners at its corners.
	var dais_at := Vector3(cx, top, z + length * 0.6)
	for side: float in [-1.0, 1.0]:
		piece.add_child(_pole(Vector3(cx + side * (width * 0.5 - 4.0), top, z + length - 8.0),
			Color(0.55, 0.1, 0.06), Color(0.3, 0.2, 0.12)))

	var chief: GoblinArcher = GOBLIN.instantiate()
	chief.name = "Warchief"
	chief.boss_name = "WARCHIEF"
	chief.health = 25 + int(15.0 * d)
	chief.volley = 5
	chief.fire_interval = 1.8
	chief.arrow_speed = 55.0
	chief.fire_range = 160.0
	chief.coin_drop = 60
	chief.skin = Color(0.34, 0.48, 0.24)
	chief.cloth = Color(0.45, 0.06, 0.05)
	chief.scale = Vector3.ONE * 3.0
	chief.position = dais_at
	chief.roam = Vector2(width * 0.38, length * 0.28)
	piece.add_child(chief)
	for i in 6:
		var guard: Node3D = GOBLIN.instantiate()
		var a := TAU * i / 6.0
		guard.position = dais_at + Vector3(cos(a) * 16.0, 0.0, sin(a) * 12.0)
		piece.add_child(guard)

	# The gate: a real wall across the exit, dropped when he dies.
	var gate := StaticBody3D.new()
	gate.name = "BossGate"
	gate.position = Vector3(cx, top, z + length - 1.5)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 30.0, 2.0)
	shape.shape = box
	shape.position.y = 15.0
	gate.add_child(shape)
	var iron := _flat(Color(0.16, 0.15, 0.15))
	var bar := 0.0
	while bar <= width:
		gate.add_child(_part_box(Vector3(-width * 0.5 + bar, 15.0, 0.0), Vector3(0.7, 30.0, 0.7), iron))
		bar += 3.0
	for y: float in [6.0, 16.0, 26.0]:
		gate.add_child(_part_box(Vector3(0.0, y, 0.0), Vector3(width, 0.8, 0.9), iron))
	piece.add_child(gate)
	chief.slain.connect(func() -> void:
		var chest_at := piece.to_local(chief.global_position)
		chest_at.y = top
		shape.set_deferred("disabled", true)
		var t := gate.create_tween()
		t.tween_property(gate, "position:y", gate.position.y - 34.0, 1.2) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		var announcer := get_tree().get_first_node_in_group("announcer")
		if announcer != null:
			announcer.announce("WARCHIEF SLAIN", Color(1.0, 0.75, 0.25))
		_chest(piece, chest_at)
		(piece.get_child(-1) as Chest).luck = 1.0)

	_end_z = z + length
	_end_y = top - 22.0
	_prev = "pad"
	_mark(piece, PackedVector2Array([Vector2(z, top), Vector2(z + length, top)]))
	piece.set_meta("line", PackedVector3Array([Vector3(cx, top, z), Vector3(cx, top, z + length)]))


## In the Crypt every goblin is a skeleton archer (blocks/goblin_archer.gd).
func _raise_dead(piece: Node3D) -> void:
	for g in piece.find_children("*", "GoblinArcher", true, false):
		var goblin := g as GoblinArcher
		if goblin.boss_name != "":
			continue
		goblin.undead = true
		goblin.skin = Color(0.86, 0.83, 0.74)
		goblin.cloth = Color(0.22, 0.22, 0.25)
		goblin._rebuild()


## A pad, a chasm, and a drawbridge raised on the far side (blocks/
## drawbridge.gd). Shoot its rune on the way in and it drops for you.
func _drawbridge(piece: Node3D) -> void:
	var cx := _cx
	piece.set_meta("cx", cx)
	piece.set_meta("drawbridge", true)
	var width := 26.0
	var near_len := 30.0
	var chasm := 26.0
	var far_len := 22.0
	var z := _end_z + 12.0
	var top := _end_y - 22.0
	_wide_pad(piece, Vector3(cx, top, z), Vector2(width, near_len))
	piece.set_meta("cp", checkpoints.size())
	_checkpoint(piece, Vector3(cx, top + 2.0, z + 6.0))
	var far := z + near_len + chasm
	_wide_pad(piece, Vector3(cx, top, far), Vector2(width, far_len))
	var bridge := Drawbridge.new()
	bridge.name = "Drawbridge"
	bridge.span = chasm
	bridge.stone = _rock_tint(top)
	bridge.position = Vector3(cx, top, far)
	piece.add_child(bridge)
	_end_z = far + far_len
	_end_y = top - 22.0
	_prev = "pad"
	# The chasm has no floor: drop in and you are back at the checkpoint.
	_mark(piece, PackedVector2Array([Vector2(z, top), Vector2(_end_z, top)]))
	piece.set_meta("line", PackedVector3Array([Vector3(cx, top, z), Vector3(cx, top, _end_z)]))


const DISPLAY_FONT := preload("res://art/fonts/GrenzeGotisch.ttf")
const MONO_FONT := preload("res://art/fonts/IBMPlexMono-Medium.ttf")


## The Hall of Runs: a framed plaque with the title in blackletter, stats in
## two aligned columns, then the last runs. `at` is the wall face, floor level.
## The board faces -X (into the courtyard); a Label3D's +X runs along +Z here.
## Children 0-3 are the four text columns show_stats() fills.
func _run_board(at: Vector3) -> Node3D:
	var board := Node3D.new()
	board.name = "Board"
	board.position = at
	var w := 18.0
	var h := 15.0
	var base := 0.8
	var gold := Color(0.95, 0.75, 0.35)
	var title_font := FontVariation.new()
	title_font.base_font = DISPLAY_FONT
	title_font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): 700}
	# Four text columns first, so show_stats can find them by index.
	var stats_top := base + h - 3.3
	var runs_top := base + 5.2
	for col: Array in [[-1, stats_top, 52], [1, stats_top, 52], [-1, runs_top, 46], [1, runs_top, 46]]:
		var l := _board_label(MONO_FONT, col[2], Color(1.0, 0.9, 0.72) if col[0] < 0 else gold)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if col[0] < 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.position = Vector3(-0.3, col[1], col[0] * (w * 0.5 - 1.1))
		board.add_child(l)
	# Backing, then a gold frame proud of it.
	var back := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(0.4, h, w)
	back.mesh = slab
	back.material_override = _flat(Color(0.10, 0.07, 0.05))
	back.position = Vector3(0.0, base + h * 0.5, 0.0)
	board.add_child(back)
	var trim := _flat(gold.darkened(0.25))
	for e: Array in [[Vector3(0, base + h, 0), Vector3(0.6, 0.35, w + 0.4)],
			[Vector3(0, base, 0), Vector3(0.6, 0.35, w + 0.4)],
			[Vector3(0, base + h * 0.5, -w * 0.5), Vector3(0.6, h, 0.35)],
			[Vector3(0, base + h * 0.5, w * 0.5), Vector3(0.6, h, 0.35)],
			[Vector3(-0.25, base + h - 2.6, 0), Vector3(0.1, 0.08, w - 2.0)],
			[Vector3(-0.25, runs_top + 1.5, 0), Vector3(0.1, 0.08, w - 2.0)]]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = e[1]
		bar.mesh = bm
		bar.material_override = trim
		bar.position = e[0]
		board.add_child(bar)
	var title := _board_label(title_font, 120, gold)
	title.text = "Hall of Runs"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.position = Vector3(-0.3, base + h - 1.3, 0.0)
	board.add_child(title)
	var runs := _board_label(title_font, 80, gold)
	runs.name = "RunsTitle"
	runs.text = "Last Runs"
	runs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	runs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	runs.position = Vector3(-0.3, runs_top + 0.75, 0.0)
	board.add_child(runs)
	# A warm light on it, so it reads in the courtyard gloom.
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.55)
	lamp.light_energy = 1.6
	lamp.omni_range = 16.0
	lamp.position = Vector3(-6.0, base + h * 0.7, 0.0)
	board.add_child(lamp)
	return board


func _board_label(font: Font, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.font = font
	l.font_size = size
	l.outline_size = 6
	l.outline_modulate = Color(0, 0, 0, 0.7)
	l.pixel_size = 0.01
	l.line_spacing = 4.0
	l.modulate = color
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.rotation.y = -PI * 0.5
	l.shaded = false
	return l


## Deeper goblins take more hits (Zones.grunt_hp). Bosses set their own.
func _toughen(piece: Node3D, hp: int) -> void:
	if hp <= 1:
		return
	for g in piece.find_children("*", "GoblinArcher", true, false):
		var goblin := g as GoblinArcher
		if goblin.boss_name == "":
			goblin.health = hp
			goblin._max_health = hp


## A shieldbearer on a little floating platform, shield toward the oncoming
## rider (-Z in track space). Get past him, then hit him from behind.
func _shieldbearer(piece: Node3D, at: Vector3) -> void:
	var deck := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(5.0, 0.8, 5.0)
	deck.mesh = box
	deck.material_override = _flat(Color(0.36, 0.27, 0.18))
	deck.position = at - Vector3.UP * 0.4
	piece.add_child(deck)
	for side: float in [-1.0, 1.0]:
		var chain := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.08
		cyl.bottom_radius = 0.08
		cyl.height = 30.0
		chain.mesh = cyl
		chain.material_override = _flat(Color(0.3, 0.3, 0.33))
		chain.position = at + Vector3(side * 2.2, 15.0, 0.0)
		piece.add_child(chain)
	var g: GoblinArcher = GOBLIN.instantiate()
	g.shielded = true
	g.fire_interval = 2.6
	g.position = at
	piece.add_child(g)


## An archer in a niche cut into a slalom pillar, facing the channel.
func _alcove(piece: Node3D, at: Vector3, cx: float) -> void:
	var r := 4.0
	for n in piece.get_children():
		if n.is_in_group("slalom_pillar") and Vector2(n.position.x - at.x, n.position.z - at.z).length() < 0.5:
			r = float(n.get_meta("radius", 4.0))
	var inward := Vector3(cx - at.x, 0.0, 0.0)
	inward = inward.normalized() if inward.length() > 0.1 else Vector3.RIGHT
	var spot := at + inward * (r + 0.4) + Vector3.UP * 7.0
	var niche := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.6, 3.6, 2.6)
	niche.mesh = box
	niche.material_override = _flat(Color(0.06, 0.05, 0.07))
	niche.position = at + inward * (r - 0.9) + Vector3.UP * 8.6
	piece.add_child(niche)
	var ledge := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(2.4, 0.4, 2.4)
	ledge.mesh = lb
	ledge.material_override = _flat(_rock_tint(at.y).darkened(0.2))
	ledge.position = spot - Vector3.UP * 0.2
	piece.add_child(ledge)
	var g: GoblinArcher = GOBLIN.instantiate()
	g.position = spot
	g.fire_interval = 2.2
	piece.add_child(g)


## A brute, tougher the deeper you are.
func _brute(piece: Node3D, at: Vector3) -> void:
	var b := Brute.new()
	b.position = at
	b.health = 3 + Zones.depth(_count)
	piece.add_child(b)


## Depth 4+: brutes hold an arena's front corners, two from Depth 6.
func _arena_brutes(piece: Node3D, cx: float, top: float, z: float, width: float) -> void:
	if Zones.depth(_count) < 4:
		return
	for i in (2 if Zones.depth(_count) >= 6 else 1):
		_brute(piece, Vector3(cx + (i * 2 - 1) * width * 0.35, top, z + 8.0))


## An archer in a niche in the canyon wall, on a ledge, facing the channel.
func _wall_alcove(piece: Node3D, face: Vector3, out: Vector3) -> void:
	var niche := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(3.0, 4.0, 3.0)
	niche.mesh = box
	niche.material_override = _flat(Color(0.06, 0.05, 0.07))
	niche.position = face + out * 1.0 + Vector3.UP * 13.6
	niche.basis = Basis.looking_at(-out, Vector3.UP)
	piece.add_child(niche)
	var ledge := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(3.2, 0.4, 2.2)
	ledge.mesh = lb
	ledge.material_override = _flat(Color(0.25, 0.22, 0.2))
	ledge.position = face - out * 0.8 + Vector3.UP * 11.8
	ledge.basis = niche.basis
	piece.add_child(ledge)
	var g: GoblinArcher = GOBLIN.instantiate()
	g.position = face - out * 0.6 + Vector3.UP * 12.0
	g.fire_interval = 2.2
	# Built after the piece's toughen and crypt passes ran: do both here.
	var hp := Zones.grunt_hp(int(piece.get_meta("depth", 1)))
	g.health = hp
	if piece.get_meta("zone", "") == "crypt":
		g.undead = true
		g.skin = Color(0.86, 0.83, 0.74)
		g.cloth = Color(0.22, 0.22, 0.25)
	piece.add_child(g)
	g._max_health = hp
