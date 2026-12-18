extends Node
# The endless track: same seed must give the same track, it must keep building
# ahead of you and free what is behind, and -- the one that matters -- every
# checkpoint it generates must catch a player who falls from it, across seeds.
# A generator bug otherwise shows up as one unlucky run in fifty.

const SEEDS := [1, 4821, 77777]
var _failures: Array[String] = []


func _ready() -> void:
	_check_deterministic()
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var player: SurfPlayer = main.get_node("Player")
	var course: SurfCourse = main.get_node("Course")
	await get_tree().physics_frame
	course.build_map(course.index_of("Endless"))
	await get_tree().physics_frame

	for s in SEEDS:
		var level: SurfEndless = course.get_child(0)
		level.track_seed = s
		level.build_ahead = 9000.0   # reach the full-difficulty pieces
		level._ready()   # re-roll with the fixed seed
		await _check_checkpoints_catch(player, course, s)
	await _check_streaming(player, course)

	print("")
	if _failures.is_empty():
		print("PASS")
	else:
		for f in _failures:
			print("FAIL: " + f)
	get_tree().quit()


func _ramps(level: Node) -> Array:
	var out := []
	for piece in level.get_children():
		for n in piece.get_children():
			if n is SurfRamp:
				out.append([n.position, n.length, n.side])
	return out


func _check_deterministic() -> void:
	var scene: PackedScene = load("res://levels/endless.tscn")
	var tracks := []
	for s in [4821, 4821, 4822]:
		var level: SurfEndless = scene.instantiate()
		level.track_seed = s
		add_child(level)
		tracks.append(_ramps(level))
		level.free()
	print("ramps built: %d" % tracks[0].size())
	if tracks[0].is_empty() or tracks[0] != tracks[1]:
		_failures.append("same seed built different tracks")
	if tracks[0] == tracks[2]:
		_failures.append("different seeds built the same track")


func _check_checkpoints_catch(player: SurfPlayer, course: SurfCourse, s: int) -> void:
	var dropped := 0
	var n: int = mini(course.checkpoints.size(), 60)
	for i in n:
		player.respawn(i)
		player.velocity = Vector3(0.0, 0.0, 18.0)
		var caught := false
		for tick in 300:
			await get_tree().physics_frame
			if player.is_on_floor() or player.is_surfing():
				caught = true
				break
		if not caught:
			dropped += 1
			_failures.append("seed %d checkpoint %d drops the player into nothing" % [s, i])
	print("seed %d: %d/%d checkpoints catch" % [s, n - dropped, n])


func _check_streaming(player: SurfPlayer, course: SurfCourse) -> void:
	var level: SurfEndless = course.get_child(0)
	level.build_ahead = 1500.0
	var first := level.get_child(1)   # child 0 is the start pad
	# Teleport far down the track and let it catch up.
	var far: Vector3 = course.checkpoints[-1]
	player.global_position = far
	for tick in 5:
		await get_tree().physics_frame
	var ahead: float = course.checkpoints[-1].z
	print("streaming: player z=%.0f, track built to z=%.0f, %d pieces live" % [
		far.z, ahead, level.get_child_count()])
	if ahead < far.z + 1000.0:
		_failures.append("track did not extend ahead of the player")
	if is_instance_valid(first) and not first.is_queued_for_deletion():
		_failures.append("pieces behind the player were not freed")
