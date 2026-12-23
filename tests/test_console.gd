extends Node
# Console commands reach the game, and Tab completes like CS.

var _failures: Array[String] = []


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var course: SurfCourse = main.get_node("Course")
	var player: SurfPlayer = main.get_node("Player")
	var con: DevConsole = main.get_node("Console")
	await get_tree().physics_frame

	con.toggle()
	_check("open pauses", get_tree().paused)
	con.toggle()
	_check("close unpauses", not get_tree().paused)

	con.submit("sensitivity 2")
	_check("sensitivity 2 = 0.044 deg/count", is_equal_approx(player.mouse_sensitivity, deg_to_rad(0.044)))
	con.submit("stats")
	_check("stats shows the overlay", (main.get_node("Perf") as CanvasLayer).visible)
	con.submit("stats")
	_check("stats hides it again", not (main.get_node("Perf") as CanvasLayer).visible)
	con.submit("volume 0.5")
	_check("volume 0.5", is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.5))

	con._line.text = "sen"
	con.complete()
	_check("tab completes command", con._line.text == "sensitivity ")
	con._line.text = "map cas"
	con.complete()
	_check("tab completes map", con._line.text == "map castle_approach ")
	con._line.text = "re"
	con.complete()
	_check("ambiguous tab keeps prefix", con._line.text == "re")

	con.submit("map castle_approach")
	_check("map loads", course.map_name() == "Castle Approach")
	con.submit("reload")
	_check("reload keeps map", course.map_name() == "Castle Approach")
	con.submit("seed 1234")
	await get_tree().physics_frame
	var lvl = course.get_child(0)
	_check("seed loads Endless with seed", course.map_name() == "Endless" and lvl.get_seed() == 1234)
	con.main._start_run()
	_check("locked seed survives a restart", course.get_child(0).get_seed() == 1234)
	con.submit("seed new")
	_check("seed new rolls another", course.get_child(0).get_seed() != 1234)
	var s1: int = course.get_child(0).get_seed()
	con.main._start_run()
	_check("unlocked: every run is a new seed", course.get_child(0).get_seed() != s1)

	con.submit("god")
	var hp := player.health
	player.take_hit(0.5, 50.0)
	_check("god blocks damage", player.health == hp and player.god)
	con.submit("god")
	_check("god toggles off", not player.god)
	con.submit("noclip")
	var y := player.global_position.y
	for i in 30:
		await get_tree().physics_frame
	_check("noclip: no gravity", absf(player.global_position.y - y) < 0.01)
	con.submit("noclip")
	_check("noclip toggles off", not player.noclip)

	# Rebinding from Settings: the next key becomes the toggle.
	var menu: Node = main.get_node("Menu")
	menu.console_key_button.emit_signal("pressed")
	var f9 := InputEventKey.new()
	f9.pressed = true
	f9.keycode = KEY_F9
	f9.physical_keycode = KEY_F9
	con._input(f9)
	_check("rebind sets key", con.toggle_key == KEY_F9 and menu.console_key_button.text == "Console key: F9")
	con._input(f9)
	_check("new key opens console", con.visible)
	con.toggle()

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
