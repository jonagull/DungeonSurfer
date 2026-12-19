extends Node
class_name Flow

## Run score and the flow multiplier.
##
## Flow is "how long have you been fast". It builds while you are in the air
## above `flow_speed`, drains whenever you are slow or standing, and multiplies
## every kill. So the score rewards killing *while surfing well*, not camping a
## pad and picking goblins off.

signal scored(points: int)

@export var max_flow := 8.0
## Horizontal m/s; above this, in the air, flow builds.
@export var flow_speed := 18.0
## Per second while fast.
@export var flow_gain := 0.35
## Per second while slow, back toward 1.0.
@export var flow_decay := 1.2
## Added per kill.
@export var kill_flow := 0.5
## Removed per arrow hit.
@export var hit_flow := 1.0
@export var kill_base := 100

var flow := 1.0
var score := 0
var last_kill_points := 0
var best_flow := 1.0

@onready var _player: SurfPlayer = get_parent() as SurfPlayer


func _physics_process(delta: float) -> void:
	if _player == null:
		return
	if _player.get_horizontal_speed() >= flow_speed and not _player.is_on_floor():
		_set_flow(flow + flow_gain * delta)
	else:
		_set_flow(flow - flow_decay * pow(0.7, _player.item("flow_keeper")) * delta)


func on_kill() -> void:
	var tier := _player.get_multiplier() if _player != null else 1
	var points := roundi(kill_base * flow * tier)
	score += points
	last_kill_points = points
	_set_flow(flow + kill_flow)
	scored.emit(points)


func on_hit() -> void:
	_set_flow(flow - hit_flow)


func on_fall() -> void:
	flow = 1.0


func reset() -> void:
	flow = 1.0
	score = 0
	last_kill_points = 0
	best_flow = 1.0


func _set_flow(v: float) -> void:
	flow = clampf(v, 1.0, max_flow)
	best_flow = maxf(best_flow, flow)
