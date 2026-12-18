extends Node
# The menu is built in code, so the risks are wiring: a button bound to a
# missing level, open() not pausing, close() leaving the game paused forever.

var _failures: Array[String] = []


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var course: SurfCourse = main.get_node("Course")
	var menu: CanvasLayer = main.get_node("Menu")
	await get_tree().physics_frame

	_check("menu starts closed in headless", not menu.visible)

	menu.open()
	_check("open() pauses the tree", get_tree().paused)
	_check("open() shows the menu", menu.visible)

	menu._play(course.index_of("Castle Approach"))
	_check("quickplay lands on Castle Approach", course.map_name() == "Castle Approach")
	_check("_play() unpauses", not get_tree().paused)
	_check("_play() hides the menu", not menu.visible)

	# One button per level, so every map is reachable from the menu.
	var map_buttons: int = menu._maps.get_child_count()
	_check("a button per level (%d/%d)" % [map_buttons, course.level_count()],
		map_buttons == course.level_count())

	print("")
	if _failures.is_empty():
		print("PASS")
	else:
		for f in _failures:
			print("FAIL: " + f)
	get_tree().quit()


func _check(what: String, ok: bool) -> void:
	print("  %s: %s" % [what, str(ok)])
	if not ok:
		_failures.append(what)
