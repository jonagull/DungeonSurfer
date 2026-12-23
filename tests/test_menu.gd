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

	# Tuning sliders write straight through to the player.
	var player: SurfPlayer = main.get_node("Player")
	var cap: HSlider = menu._tuning["max_velocity"]
	cap.value = 55.0
	_check("top-speed slider sets player.max_velocity", is_equal_approx(player.max_velocity, 55.0))
	_check("a slider per tuning row", menu._tuning.size() == menu.TUNING.size())

	# Rain toggle reaches the atmosphere.
	var atmosphere: Node = main.get_node("Atmosphere")
	menu.rain_toggle.button_pressed = false
	_check("rain toggle turns rain off", atmosphere.rain_enabled == false)
	menu.rain_toggle.button_pressed = true
	_check("rain toggle turns rain back on", atmosphere.rain_enabled == true)

	# First person shows the hand and staff; third person hides them.
	var vm: Node3D = player.get_node("CamPivot/SpringArm3D/Camera3D/Viewmodel")
	player._set_third_person(false)
	_check("first person shows the staff", vm.visible and not player.get_node("Wizard").visible)
	player._set_third_person(true)
	_check("third person hides the staff", not vm.visible)

	# One way in: Play starts scored Endless. The rest is under Settings.
	menu.open()
	menu.play_button.emit_signal("pressed")
	_check("Play starts Endless", course.map_name() == "Endless" and main.is_arcade())
	_check("Play closes the menu", not menu.visible and not get_tree().paused)
	_check("weather lives under Settings", menu.rain_toggle.get_parent() == menu._settings)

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
