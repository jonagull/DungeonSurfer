extends Node
# Dust puffs: a jump must leave one, a landing after air time must leave a
# bigger one, and they must clean themselves up. A puff that never frees is a
# slow leak on an endless run -- you bhop thousands of times.

var _failures: Array[String] = []


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var player: SurfPlayer = main.get_node("Player")
	var course: SurfCourse = main.get_node("Course")
	await get_tree().physics_frame
	course.build_map(course.index_of("Castle Approach"))
	await get_tree().physics_frame
	player.respawn(0)
	for tick in 60:
		await get_tree().physics_frame
	_check("player starts on the floor", player.is_on_floor())

	Input.action_press("jump")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("jump")
	_check("a jump leaves a puff", _puffs() >= 1)

	# Drop from height: landing after air time puffs again.
	for tick in 120:
		await get_tree().physics_frame
	var before := _count_spawned
	player.global_position += Vector3(0, 6, 0)
	for tick in 240:
		await get_tree().physics_frame
		if player.is_on_floor():
			break
	await get_tree().physics_frame
	_check("landing after air time leaves a puff", _count_spawned > before)

	for tick in 120:
		await get_tree().physics_frame
	_check("puffs free themselves (%d left)" % _puffs(), _puffs() == 0)

	print("")
	if _failures.is_empty():
		print("PASS")
	else:
		for f in _failures:
			print("FAIL: " + f)
	get_tree().quit()


var _count_spawned := 0


func _enter_tree() -> void:
	get_tree().node_added.connect(func(n: Node) -> void:
		if n is DustPuff:
			_count_spawned += 1)


func _puffs() -> int:
	return get_tree().root.find_children("*", "DustPuff", true, false).size()


func _check(what: String, ok: bool) -> void:
	print("  %s: %s" % [what, str(ok)])
	if not ok:
		_failures.append(what)
