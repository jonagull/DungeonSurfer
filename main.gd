extends Node3D

## Run state only: the clock, best times, and the map-cycling key.
##
## The world itself is authored in main.tscn -- WorldEnvironment points at
## world/sky.tres, and the Sun is a DirectionalLight3D you can select and
## adjust. Nothing here builds scenery.

@onready var _player: SurfPlayer = $Player
@onready var _course: SurfCourse = $Course
@onready var _hud: CanvasLayer = $HUD

## Run state. The clock starts when you leave the start (on Endless: pass
## under the gate), not while you stand in the courtyard looking at the board.
var _run_time := 0.0
var _running := false
var _clock_on := false
## Per map: attempts, best kills and the last few runs, for the run board on
## the courtyard wall. Saved with the bests.
var _stats: Dictionary = {}
const RUNS_KEPT := 6
var _best: Dictionary = {}

## Story mode respawns you and keeps no score. Arcade scores kills (see
## player/flow.gd) against a clock: a fall sends you back to the last
## checkpoint and wipes your flow, which is the real cost.
var _arcade := false
var _best_score: Dictionary = {}
## Furthest distance per map, saved. Passing it mid-run calls out NEW RECORD.
var _best_distance: Dictionary = {}
## Goblins slain across every run, banked when a run ends. Unlocks items
## (player/items.gd UNLOCKS).
var _lifetime := 0
var _lifetime_seen := 0
var _best_at_start := 0.0
var _record_called := false
## Speed callouts already made this run, in thousands of u/s.
var _milestone := 0
var _level_up: LevelUp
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
	# Fill the screen. Set here rather than in project.godot so an open editor
	# can never overwrite it. F11 toggles true fullscreen.
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	_player.course = _course
	_hud.player = _player
	_hud.course = _course
	_course.reached_goal.connect(_on_reached_goal)
	# Portals and the map key both land here, so a fresh level always means a
	# fresh run.
	_course.level_changed.connect(_start_run)
	_player.fell.connect(_on_player_fell)
	_player.died.connect(_on_player_died)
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
	_level_up = LevelUp.new()
	_level_up.name = "LevelUp"
	add_child(_level_up)
	_level_up.set_player(_player)
	var console := DevConsole.new()
	console.name = "Console"
	console.main = self
	console.course = _course
	console.player = _player
	add_child(console)
	var perf := PerfOverlay.new()
	perf.name = "Perf"
	perf.player = _player
	add_child(perf)
	var shop := Shop.new()
	shop.name = "Shop"
	shop.closed.connect(_on_shop_closed)
	add_child(shop)
	var menu := preload("res://ui/menu.gd").new()
	menu.name = "Menu"
	menu.course = _course
	menu.main = self
	add_child(menu)
	Profile.load_profile()
	_load_bests()
	# Course built its checkpoints during its own _ready, so this is safe here.
	_start_run()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).physical_keycode == KEY_F11:
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if full
			else DisplayServer.WINDOW_MODE_FULLSCREEN)
	elif event.is_action_pressed("cycle_map"):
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
	# The endless track frees what is behind you, so a fresh run rebuilds it,
	# on a fresh seed unless one is locked.
	for level in _course.get_children():
		if level is SurfEndless and not level.lock_seed:
			level.set_seed(randi_range(1, 99999))
		if level.has_method("restart"):
			level.restart()
	_player.respawn(0)
	_bank_kills()
	_player.reset_score()
	_apply_loadout()
	_run_time = 0.0
	_running = true
	_clock_on = false
	# Keeps the best distance the last run reached, whichever map it was on.
	_save_bests()
	_best_at_start = _best_distance.get(_key(), 0.0)
	_record_called = false
	_milestone = 0
	_hud.clear_finish()
	_course.show_stats(_board_text())


## A run ends one of two ways: you clear the gate, or you fall.
func _on_reached_goal() -> void:
	if not _running:
		return
	_running = false
	var previous: float = _best.get(_key(), 0.0)
	var is_record: bool = previous <= 0.0 or _run_time < previous
	if is_record:
		_best[_key()] = _run_time
	_record_run()
	_save_bests()
	_hud.show_finish("GATE CLEARED", _run_time, is_record, _summary(), _arcade)


func _on_player_fell() -> void:
	_lose("YOU FELL")


## Health ran out: costs the same as a fall.
func _on_player_died() -> void:
	_lose("SLAIN")


func _lose(title: String) -> void:
	_player.flow().on_fall()
	Sfx.play(self, "fall")
	if not (_running and _arcade and fall_ends_run):
		_player.heal_full()
		_player.respawn(_player.get_checkpoint())
		return
	# Score the run, then start over straight away on the start platform, on
	# a new track (or the same one if the seed is locked).
	_end_arcade_run(title)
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
	_record_run()
	_save_bests()
	_hud.show_finish(title, _run_time, score > previous, _summary(), _arcade)


func _key() -> String:
	return _course.map_name()


## Adds this run's kills to the lifetime count and its gold to the bank
## (player/profile.gd), before they are reset.
func _bank_kills() -> void:
	_lifetime += _player.get_kills()
	Profile.bank(_player.get_coins())


## An Endless run starts with your relic loadout, and Head Start's weapon.
func _apply_loadout() -> void:
	if _course.map_name() != "Endless":
		return
	for id: String in Profile.loadout:
		_player.inventory().add(id)
	if Profile.rank("head_start") > 0:
		var ids := Arsenal.WEAPONS.keys()
		_player.arsenal().take({"kind": "weapon", "id": ids[randi() % ids.size()]})


## Shopping in the guild yard before you set off: relics just equipped come
## with you on this run. ponytail: re-adds the relics only; upgrades like
## Vitality land on the next run.
func _on_shop_closed() -> void:
	if _course.map_name() != "Endless" or _player.get_kills() > 0:
		return
	_player.inventory().reset()
	for id: String in Profile.loadout:
		_player.inventory().add(id)


## Quitting (window, menu or console) banks the run so far.
func _exit_tree() -> void:
	if save_path != "" and is_instance_valid(_player):
		_bank_kills()
		_save_bests()


func get_lifetime_kills() -> int:
	return _lifetime + _player.get_kills()


func _load_bests() -> void:
	var cfg := ConfigFile.new()
	if save_path == "":
		return
	Items.lifetime_kills = 0
	if cfg.load(save_path) != OK:
		return
	_lifetime = int(cfg.get_value("lifetime", "kills", 0))
	_lifetime_seen = _lifetime
	Items.lifetime_kills = _lifetime
	for level in cfg.get_section_keys("score") if cfg.has_section("score") else []:
		_best_score[level] = int(cfg.get_value("score", level, 0))
	for level in cfg.get_section_keys("time") if cfg.has_section("time") else []:
		_best[level] = float(cfg.get_value("time", level, 0.0))
	for level in cfg.get_section_keys("distance") if cfg.has_section("distance") else []:
		_best_distance[level] = float(cfg.get_value("distance", level, 0.0))
	for level in cfg.get_section_keys("stats") if cfg.has_section("stats") else []:
		var st: Variant = cfg.get_value("stats", level, {})
		if st is Dictionary:
			_stats[level] = st


func _save_bests() -> void:
	if save_path == "":
		return
	var cfg := ConfigFile.new()
	for level: String in _best_score:
		cfg.set_value("score", level, _best_score[level])
	for level: String in _best:
		cfg.set_value("time", level, _best[level])
	for level: String in _best_distance:
		cfg.set_value("distance", level, _best_distance[level])
	for level: String in _stats:
		cfg.set_value("stats", level, _stats[level])
	cfg.set_value("lifetime", "kills", _lifetime)
	cfg.save(save_path)


func _map_stats() -> Dictionary:
	if not _stats.has(_key()):
		_stats[_key()] = {"attempts": 0, "best_kills": 0, "runs": []}
	return _stats[_key()]


## A run only counts once the clock has started -- restarting from the
## courtyard is not an attempt.
func _record_run() -> void:
	if not _clock_on:
		return
	var st := _map_stats()
	var kills := _player.get_kills()
	st["best_kills"] = maxi(int(st.get("best_kills", 0)), kills)
	var runs: Array = st.get("runs", [])
	runs.push_front({"score": _score() if _arcade else 0, "distance": int(_player.get_distance()),
		"kills": kills, "time": _run_time})
	st["runs"] = runs.slice(0, RUNS_KEPT)
	_course.show_stats(_board_text())


## What the run board on the wall says.
func get_stats() -> Dictionary:
	return _map_stats()


func _board_text() -> String:
	var st := _map_stats()
	var lines := "HALL OF RUNS|\n|\n"
	lines += "Attempts|%d\n" % int(st.get("attempts", 0))
	lines += "Best score|%d\n" % int(_best_score.get(_key(), 0))
	lines += "Furthest|%d m\n" % int(_best_distance.get(_key(), 0.0))
	lines += "Most slain|%d\n" % int(st.get("best_kills", 0))
	lines += "Lifetime slain|%d\n" % get_lifetime_kills()
	var next := Items.next_unlock(get_lifetime_kills())
	if not next.is_empty():
		lines += "Next unlock|%s at %d\n" % [Items.ITEMS[next[0]].name, next[1]]
	var runs: Array = st.get("runs", [])
	if not runs.is_empty():
		lines += "|\nLAST RUNS|\n"
		for r: Dictionary in runs:
			var t := float(r.get("time", 0.0))
			lines += "%d pts|%d m   %d slain   %d:%02d\n" % [int(r.get("score", 0)),
				int(r.get("distance", 0)), int(r.get("kills", 0)), int(t) / 60, int(t) % 60]
	return lines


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


## Speed milestones and the distance record, called out as they happen.
func _callouts() -> void:
	if _level_up == null:
		return
	# Crossing a lifetime milestone unlocks an item for every chest after.
	var total := get_lifetime_kills()
	if total != _lifetime_seen:
		for id: String in Items.UNLOCKS:
			var need: int = Items.UNLOCKS[id]
			if _lifetime_seen < need and total >= need and save_path != "":
				_level_up.announce("UNLOCKED: " + String(Items.ITEMS[id].name).to_upper(),
					Items.color(id))
		_lifetime_seen = total
		if save_path != "":
			Items.lifetime_kills = total
	if not _running:
		return
	var ups := _player.get_horizontal_speed() * 39.37
	if ups >= (_milestone + 1) * 1000.0:
		_milestone = int(ups / 1000.0)
		_level_up.announce("%d u/s!" % (_milestone * 1000), Color(0.5, 0.85, 1.0))
		_player.shake(0.3)
	var d := _player.get_distance()
	if d > _best_distance.get(_key(), 0.0):
		_best_distance[_key()] = d
		# Only a record worth the name: there has to be a previous best.
		if not _record_called and _best_at_start > 100.0:
			_record_called = true
			_level_up.announce("NEW RECORD", Color(1.0, 0.8, 0.25))
			_player.shake(0.4)


func _process(delta: float) -> void:
	_callouts()
	if _running and not _clock_on and _course.left_start(_player.global_position):
		_clock_on = true
		var st := _map_stats()
		st["attempts"] = int(st.get("attempts", 0)) + 1
		_course.show_stats(_board_text())
	if _running and _clock_on:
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
