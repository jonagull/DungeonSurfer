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

## 0 rolls a new seed every time the level loads.
@export var track_seed := 0
@export var ramp_angle := 50.0
@export var ramp_width := 60.0
## Pieces are built this far ahead of the player and freed this far behind.
## ponytail: float32 world coords, fine to ~50 km of track; add origin
## shifting if runs ever get that long.
@export var build_ahead := 1500.0
@export var keep_behind := 400.0

var _rng := RandomNumberGenerator.new()
var _seed := 0
var _pieces: Array[Node3D] = []
var _count := 0
## Low edge of where the previous piece ended, and what it was.
var _end_z := 0.0
var _end_y := 0.0
var _prev := ""
var _last_single := ""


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


func _start_pad() -> void:
	var a := deg_to_rad(ramp_angle)
	var start_x := -9.0 - ramp_width * cos(a)
	var start_y := ramp_width * sin(a)
	var pad: SurfPlatform = PLATFORM.instantiate()
	pad.name = "StartPad"
	pad.size = Vector3(30.0, 3.0, 40.0)
	pad.position = Vector3(start_x - 6.0, start_y, -20.0)
	add_child(pad)
	checkpoints.append(Vector3(start_x + 4.0, start_y + 2.0, -16.0))


func _wave(piece: Node3D, d: float) -> void:
	var z := _end_z if _prev == "pad" else _end_z + 25.0
	var y := _end_y if _prev == "pad" else _end_y - _rng.randf_range(25.0, 35.0)
	var length := _rng.randf_range(140.0, 260.0)
	var pitch := deg_to_rad(_rng.randf_range(3.0, 6.0 + 6.0 * d))
	var gap := _rng.randf_range(8.0, 9.0 + 3.0 * d)

	var walls := "both"
	if _count > 3 and _rng.randf() < 0.25 + 0.35 * d:
		# Riding a left wall slides you right, so the next single must be the
		# right wall, and vice versa. Get it backwards and the ramp throws you
		# away from the one you are meant to land on.
		walls = {"left": "right", "right": "left"}.get(_last_single, "left")
		_last_single = walls
	else:
		_last_single = ""

	var ridden: SurfRamp = null
	if walls != "right":
		ridden = _ramp(piece, Vector3(-gap, y, z), pitch, length, SurfRamp.LEFT_WALL)
	if walls != "left":
		var r := _ramp(piece, Vector3(gap, y, z), pitch, length, SurfRamp.RIGHT_WALL)
		ridden = ridden if ridden != null else r
	# Respawn just inboard of the ramp's top edge, measured on the actual
	# (pitched) ramp rather than estimated.
	var local := ridden.up_slope() * (ramp_width - 4.0) + Vector3(0.0, 0.0, 25.0) \
		+ ridden.face_normal() * 3.0
	checkpoints.append(ridden.to_global(local))

	var decor: SurfDecor = DECOR.instantiate()
	decor.count = 6
	decor.rng_seed = _rng.randi()
	decor.inner_x = gap + ramp_width + 40.0
	decor.outer_x = gap + ramp_width + 170.0
	decor.extent = Vector3(0.0, 120.0, length)
	decor.position = Vector3(0.0, y, z)
	piece.add_child(decor)

	_end_z = z + length * cos(pitch)
	_end_y = y - length * sin(pitch)
	_prev = walls


## Same layout as Castle Approach: the pad catches you falling off the ramp,
## and its far end butts directly against the next ramp so a player who stops
## on it is never stranded.
func _pad(piece: Node3D) -> void:
	var length := 45.0
	var width := 42.0
	var z := _end_z + 15.0
	var top := _end_y - 24.0
	var pad: SurfPlatform = PLATFORM.instantiate()
	pad.size = Vector3(width, 4.0, length)
	pad.position = Vector3(0.0, top, z + length * 0.5)
	piece.add_child(pad)
	checkpoints.append(Vector3(-width * 0.28, top + 2.0, z + 6.0))

	if _rng.randf() < 0.5:
		var goblin: Node3D = GOBLIN.instantiate()
		goblin.position = Vector3(_rng.randf_range(-1.0, 1.0) * (width * 0.5 - 4.0), top, z + length - 5.0)
		piece.add_child(goblin)

	_end_z = z + length
	_end_y = top - 22.0
	_prev = "pad"


func _ramp(piece: Node3D, pos: Vector3, pitch: float, length: float, side: int) -> SurfRamp:
	var ramp: SurfRamp = RAMP.instantiate()
	ramp.position = pos
	ramp.rotation.x = pitch
	ramp.angle = ramp_angle
	ramp.width = ramp_width
	ramp.length = length
	ramp.side = side
	piece.add_child(ramp)
	return ramp
