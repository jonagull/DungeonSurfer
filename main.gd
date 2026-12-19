extends Node3D

## Run state only: the clock, best times, and the map-cycling key.
##
## The world itself is authored in main.tscn -- WorldEnvironment points at
## world/sky.tres, and the Sun is a DirectionalLight3D you can select and
## adjust. Nothing here builds scenery.

@onready var _player: SurfPlayer = $Player
@onready var _course: SurfCourse = $Course
@onready var _hud: CanvasLayer = $HUD

## Run state. The timer runs from the moment a level starts, including the walk
## off the platform -- starting it on first contact with a ramp would reward
## dawdling at the top to line up a perfect drop-in.
var _run_time := 0.0
var _running := false
var _best: Dictionary = {}

## Story mode respawns you and keeps no score. Arcade scores kills (see
## player/flow.gd) against a clock: a fall sends you back to the last
## checkpoint and wipes your flow, which is the real cost.
var _arcade := false
var _best_score: Dictionary = {}
var _popup := 0

## Bests survive a restart of the game. Keyed by level name, not index, so
## reordering the maps never hands one level another's record. Headless runs
## (the tests) neither read nor write it, so they never touch your scores.
var save_path := "" if DisplayServer.get_name() == "headless" else "user://scores.cfg"

## Length of an arcade run. Ignored when `fall_ends_run` is on.
@export var arcade_run_seconds := 180.0
## Arcade rule: a fall ends the run and you start over on the start platform,
## with no clock. Off: a fall costs only your flow, and a clock ends the run.
@export var fall_ends_run := true
## How long the score stays up after a fall before the new run takes over.
@export var fell_screen_seconds := 2.5


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_player.course = _course
	_hud.player = _player
	_hud.course = _course
	_course.reached_goal.connect(_on_reached_goal)
	# Portals and the map key both land here, so a fresh level always means a
	# fresh run.
	_course.level_changed.connect(_start_run)
	_player.fell.connect(_on_player_fell)
	_player.flow().scored.connect(func(points: int) -> void: _popup = points)
	var sfx := Sfx.new()
	sfx.name = "Sfx"
	add_child(sfx)
	var atmosphere := preload("res://world/atmosphere.gd").new()
	atmosphere.name = "Atmosphere"
	atmosphere.player = _player
	atmosphere.course = _course
	atmosphere.environment = ($WorldEnvironment as WorldEnvironment).environment
	atmosphere.sun = $Sun
	add_child(atmosphere)
	var loot := LootRoll.new()
	loot.name = "LootRoll"
	add_child(loot)
	loot.set_player(_player)
	var menu := preload("res://ui/menu.gd").new()
	menu.name = "Menu"
	menu.course = _course
	menu.main = self
	add_child(menu)
	_load_bests()
	# Course built its checkpoints during its own _ready, so this is safe here.
	_start_run()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("cycle_map"):
		_course.next_map()
	elif event.is_action_pressed("go_lobby"):
		_course.build_map(_course.index_of("Lobby"))
	elif event.is_action_pressed("restart_course"):
		_start_run()
	elif event.is_action_pressed("toggle_mode"):
		set_arcade(not _arcade)


func set_arcade(on: bool) -> void:
	_arcade = on
	_start_run()


func is_arcade() -> bool:
	return _arcade


func _start_run() -> void:
	# The endless track frees what is behind you, so a fresh run rebuilds it.
	for level in _course.get_children():
		if level.has_method("restart"):
			level.restart()
	_player.respawn(0)
	_player.reset_score()
	_run_time = 0.0
	_running = true
	_hud.clear_finish()


## A run ends one of two ways: you clear the gate, or you fall.
func _on_reached_goal() -> void:
	if not _running:
		return
	_running = false
	var previous: float = _best.get(_key(), 0.0)
	var is_record: bool = previous <= 0.0 or _run_time < previous
	if is_record:
		_best[_key()] = _run_time
		_save_bests()
	_hud.show_finish("GATE CLEARED", _run_time, is_record, _summary(), _arcade)


func _on_player_fell() -> void:
	_player.flow().on_fall()
	Sfx.play(self, "fall")
	if not (_running and _arcade and fall_ends_run):
		_player.respawn(_player.get_checkpoint())
		return
	# Score the run, then start over straight away on the start platform --
	# same seed, so the track you just learned is the one you retry.
	_end_arcade_run("YOU FELL")
	var title_screen: String = _hud.get_finish_text()
	_start_run()
	_hud.show_text(title_screen, true)
	# Compare against what is on screen now: show_text rewrites the footer, so
	# the text from before it never matches and the screen would never clear.
	var shown: String = _hud.get_finish_text()
	get_tree().create_timer(fell_screen_seconds).timeout.connect(func() -> void:
		if _hud.get_finish_text() == shown:
			_hud.clear_finish())


func _end_arcade_run(title: String) -> void:
	_running = false
	var score := _score()
	var previous: int = _best_score.get(_key(), 0)
	if score > previous:
		_best_score[_key()] = score
		_save_bests()
	_hud.show_finish(title, _run_time, score > previous, _summary(), _arcade)


func _key() -> String:
	return _course.map_name()


func _load_bests() -> void:
	var cfg := ConfigFile.new()
	if save_path == "" or cfg.load(save_path) != OK:
		return
	for level in cfg.get_section_keys("score") if cfg.has_section("score") else []:
		_best_score[level] = int(cfg.get_value("score", level, 0))
	for level in cfg.get_section_keys("time") if cfg.has_section("time") else []:
		_best[level] = float(cfg.get_value("time", level, 0.0))


func _save_bests() -> void:
	if save_path == "":
		return
	var cfg := ConfigFile.new()
	for level: String in _best_score:
		cfg.set_value("score", level, _best_score[level])
	for level: String in _best:
		cfg.set_value("time", level, _best[level])
	cfg.save(save_path)


func _uses_clock() -> bool:
	return _arcade and not fall_ends_run


## One number to beat: kills, weighted by flow and speed at the moment of the
## kill. Distance and gold are stats now, not score.
func _score() -> int:
	return _player.flow().score


func _summary() -> String:
	var lines := "%dm travelled    %d slain    %d gold" % [
		int(_player.get_distance()), _player.get_kills(), _player.get_coins()]
	lines += "\ntop speed %d u/s    best flow x%.1f" % [
		roundi(_player.get_best_speed() * 39.37), _player.flow().best_flow]
	if _arcade:
		var best: int = _best_score.get(_key(), 0)
		lines += "\n\nSCORE %d" % _score()
		if best > 0:
			lines += "    (best %d)" % best
	return lines


func _process(delta: float) -> void:
	if _running:
		_run_time += delta
		if _uses_clock() and _run_time >= arcade_run_seconds:
			_run_time = arcade_run_seconds
			_end_arcade_run("TIME")
	_hud.set_run(_run_time, _running, _best.get(_key(), 0.0), _arcade)
	if _arcade:
		var left := arcade_run_seconds - _run_time if _uses_clock() else -1.0
		_hud.set_score(_score(), _player.flow().flow, _popup, left, _running,
			_best_score.get(_key(), 0))
	else:
		_hud.hide_score()
	_popup = 0
