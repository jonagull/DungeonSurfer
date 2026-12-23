extends Node
## Perf bench: rides Endless at a fixed speed with every weapon maxed and
## prints, per second of game time, what the frame cost and what is alive.
## Headless measures CPU (scripts, physics) only. ./run.sh bench

const SPEED := 45.0
var SECONDS := int(OS.get_environment("BENCH_SECONDS")) if OS.get_environment("BENCH_SECONDS") != "" else 30

var _main: Node
var _player: SurfPlayer
var _level: SurfEndless
var _tz := -5.0
var _t := 0.0
var _acc := {"proc": 0.0, "phys": 0.0, "frames": 0, "worst": 0.0}
var _last_us := 0


func _ready() -> void:
	_main = load("res://main.tscn").instantiate()
	_main.save_path = ""
	add_child(_main)
	var course: SurfCourse = _main.get_node("Course")
	_player = _main.get_node("Player")
	course.build_map(course.index_of("Endless"))
	_main.set_arcade(true)
	_main.fall_ends_run = false
	await get_tree().physics_frame
	_level = course.get_child(0)
	_player.set_physics_process(false)
	var a := _player.arsenal()
	for w in Arsenal.WEAPONS:
		a.levels[w] = Arsenal.MAX_LEVEL
	a._sync_orbs()
	var off := OS.get_environment("BENCH_OFF")
	if "weapons" in off:
		a.enabled = false
	if "swarm" in off:
		_level.get_node("Swarm").queue_free()
	if "goblins" in off:
		set_meta("kill_goblins", true)
	_last_us = Time.get_ticks_usec()
	print("sec  frame_ms worst_ms  proc_ms phys_ms | nodes enemies coins arrows lights meshes")


func _physics_process(delta: float) -> void:
	if _level == null:
		return
	var freeze := OS.get_environment("BENCH_FREEZE")
	if freeze != "" and Engine.get_physics_frames() % 10 == 0:
		for cls in freeze.split(" "):
			for n in get_tree().root.find_children("*", cls, true, false):
				n.set_physics_process(false)
		if "Level" in freeze:
			_level.set_physics_process(false)
	if "all" in freeze and Engine.get_physics_frames() % 10 == 0:
		_main.propagate_call("set_physics_process", [false])
	if has_meta("kill_goblins"):
		for g in get_tree().get_nodes_in_group("enemies"):
			if g is GoblinArcher:
				g.queue_free()
	# BENCH_SHOOT=1: fire the shotgun the whole ride, the way a player does.
	if OS.get_environment("BENCH_SHOOT") != "" and Engine.get_physics_frames() % 100 == 0:
		_player.weapon = "shotgun"
		_player._shells = 2
		_player._shoot_fireball()
	_tz += SPEED * delta
	var at: Array = _level.centre_at(_tz)
	if not at.is_empty():
		var p: Vector3 = at[0] + Vector3.UP * 3.0
		_player.velocity = (p - _player.global_position) / delta
		_player.global_position = p


func _process(delta: float) -> void:
	if _level == null:
		return
	var now := Time.get_ticks_usec()
	var frame := (now - _last_us) / 1000.0
	_last_us = now
	_acc.frames += 1
	_acc.worst = maxf(_acc.worst, frame)
	_acc.proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_acc.phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_t += delta
	if _t >= 1.0:
		_t -= 1.0
		var n: int = _acc.frames
		var tree := get_tree()
		print("%3d  %7.2f %7.1f  %7.2f %7.2f | %5d %7d %5d %6d %6d %6d" % [
			int(Time.get_ticks_msec() / 1000.0), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0),
			_acc.worst, _acc.proc / n, _acc.phys / n,
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			tree.get_nodes_in_group("enemies").size(),
			tree.root.find_children("*", "Coin", true, false).size(),
			tree.root.find_children("*", "Area3D", true, false).size(),
			tree.root.find_children("*", "OmniLight3D", true, false).size(),
			tree.root.find_children("*", "MeshInstance3D", true, false).size()])
		_acc = {"proc": 0.0, "phys": 0.0, "frames": 0, "worst": 0.0}
		if Time.get_ticks_msec() > SECONDS * 1000:
			get_tree().quit()
