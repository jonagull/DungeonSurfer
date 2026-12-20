extends Node
# Story mode must respawn you; arcade must end the run (on the clock, or on a
# fall when fall_ends_run is set). The difference is
# the whole reason distance is a score at all, and both paths go through the
# same signal, so it is easy to break one while the other keeps working.

var _main: Node
var _player: SurfPlayer
var _failures: Array[String] = []


func _ready() -> void:
	_main = load("res://main.tscn").instantiate()
	add_child(_main)
	_player = _main.get_node("Player")
	await get_tree().physics_frame

	await _check_story_respawns()
	await _check_arcade_ends()
	await _check_distance()
	await _check_multiplier()
	await _check_slide()

	print("")
	if _failures.is_empty():
		print("PASS")
	else:
		for f in _failures:
			print("FAIL: " + f)
	get_tree().quit()


func _check_story_respawns() -> void:
	_main._arcade = false
	_main._start_run()
	await get_tree().physics_frame
	var spawn := _player.global_position
	# Drop into nothing and wait out the fall timeout.
	_player.global_position = Vector3(0, -6000, 0)
	for tick in 600:
		await get_tree().physics_frame
		if _player.global_position.y > -1000.0:
			break
	var back := _player.global_position.distance_to(spawn) < 5.0
	print("  story: respawned at checkpoint: %s   run still going: %s" % [
		str(back), str(_main._running)])
	if not back:
		_failures.append("story mode did not respawn the player")
	if not _main._running:
		_failures.append("story mode ended the run on a fall")


func _check_arcade_ends() -> void:
	# Clock arcade: a fall respawns you and wipes flow; the run goes on.
	_main._arcade = true
	_main.fall_ends_run = false
	_main._start_run()
	await get_tree().physics_frame
	_player.flow().flow = 4.0
	_player.global_position = Vector3(0, -6000, 0)
	for tick in 600:
		await get_tree().physics_frame
		if _player.global_position.y > -1000.0:
			break
	print("  arcade (clock): run still going after a fall: %s   flow reset: %s" % [
		str(_main._running), str(_player.flow().flow < 1.5)])
	if not _main._running:
		_failures.append("clock arcade ended the run on a fall")
	if _player.flow().flow >= 1.5:
		_failures.append("a fall did not reset flow")

	# The clock ends the run.
	_main._run_time = _main.arcade_run_seconds - 0.01
	for frame in 10:
		await get_tree().process_frame
		if not _main._running:
			break
	print("  arcade (clock): run ended on time: %s" % str(not _main._running))
	if _main._running:
		_failures.append("arcade clock did not end the run")

	# Default rule: a fall ends the run and restarts you on the start platform.
	_main.fall_ends_run = true
	_main._start_run()
	await get_tree().physics_frame
	var start := _player.global_position
	_player.flow().score = 500
	_main._run_time = 30.0
	_player.global_position = Vector3(0, -6000, 0)
	for tick in 600:
		await get_tree().physics_frame
		if _player.global_position.y > -1000.0:
			break
	var restarted: bool = _main._running and _main._run_time < 5.0 \
		and _player.global_position.distance_to(start) < 5.0 and _player.flow().score == 0
	print("  arcade (fall_ends_run): fall restarted the run on the start platform: %s" % str(restarted))
	if not restarted:
		_failures.append("arcade fall did not restart the run from the start")
	var best: int = _main._best_score.get(_main._key(), 0)
	if best != 500:
		_failures.append("the fallen run's score (500) was not recorded as best (%d)" % best)
	# The "YOU FELL" card shows, then clears by itself.
	var shown: bool = _main._hud.get_finish_text() != ""
	await get_tree().create_timer(_main.fell_screen_seconds + 0.3).timeout
	var cleared: bool = _main._hud.get_finish_text() == ""
	print("  arcade (fall_ends_run): fell card shown: %s   then cleared: %s" % [str(shown), str(cleared)])
	if not shown:
		_failures.append("no score card after a fall")
	if not cleared:
		_failures.append("the fall score card never went away")
	_main.fall_ends_run = true

	# Health: hits take it, running out ends the run like a fall.
	_main._start_run()
	await get_tree().physics_frame
	_player.take_hit(0.0, 30.0)
	var hurt := _player.health
	_player.take_hit(0.0, 999.0)   # inside the grace window: ignored
	var graced := _player.health == hurt
	await get_tree().create_timer(_player.hit_grace + 0.05).timeout
	_player.take_hit(0.0, 999.0)
	await get_tree().physics_frame
	var slain: bool = "SLAIN" in _main._hud.get_finish_text() and _player.health == _player.max_health
	print("  health: hit to %.0f, grace held: %s, slain restarts the run: %s" % [hurt, str(graced), str(slain)])
	if hurt >= _player.max_health:
		_failures.append("a hit with damage took no health")
	if not graced:
		_failures.append("two hits in one grace window both counted")
	if not slain:
		_failures.append("running out of health did not end and restart the run")


func _check_distance() -> void:
	_main._arcade = false
	_main._start_run()
	await get_tree().physics_frame
	var start := _player.global_position
	_player.global_position = start + Vector3(0, 0, 250.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var d := _player.get_distance()
	print("  distance after moving 250m down-course: %.0fm" % d)
	if absf(d - 250.0) > 12.0:
		_failures.append("distance read %.0f, expected ~250" % d)


func _check_multiplier() -> void:
	_player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	var slow := _player.get_multiplier()
	_player.global_position = Vector3(30000, 800, 30000)
	_player.velocity = Vector3(0, 0, 60.0)
	await get_tree().physics_frame
	var fast := _player.get_multiplier()
	print("  gold multiplier: x%d at rest, x%d at 60 m/s" % [slow, fast])
	if slow != 1 or fast <= slow:
		_failures.append("multiplier does not scale with speed (%d -> %d)" % [slow, fast])


## Shift at speed on a floor slides: speed holds far longer than a walk-stop,
## and the camera drops.
func _check_slide() -> void:
	_main._arcade = false
	_main._start_run()
	for i in 30:
		await get_tree().physics_frame
	var keep := func(press: bool) -> float:
		_player.respawn(0)
		for i in 10:
			await get_tree().physics_frame
		_player.velocity = -_player.global_basis.z * 15.0
		if press:
			Input.action_press("sprint")
		for i in 60:
			await get_tree().physics_frame
		Input.action_release("sprint")
		return _player.get_horizontal_speed()
	var walked: float = await keep.call(false)
	var slid: float = await keep.call(true)
	print("  slide: speed after 0.5 s -- walking %.1f, sliding %.1f m/s" % [walked, slid])
	if slid < 12.0 or slid < walked + 4.0:
		_failures.append("sliding did not hold speed (%.1f vs %.1f walking)" % [slid, walked])
