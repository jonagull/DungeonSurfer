extends Node
## Screenshot of the Hall of Runs board in the Endless courtyard, with sample
## stats. Windowed only. Writes board.png to OUT_DIR.

func _ready() -> void:
	var out := OS.get_environment("OUT_DIR")
	if out == "":
		out = OS.get_user_data_dir()
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.get_node("Menu").close()
	var course: SurfCourse = main.get_node("Course")
	course.build_map(course.index_of("Endless"))
	await get_tree().physics_frame
	var player: SurfPlayer = main.get_node("Player")
	player.noclip = true
	course.show_stats("HALL OF RUNS|\n|\nAttempts|42\nBest score|18450\nFurthest|2310 m\nMost slain|187\nLifetime slain|1234\nNext unlock|Phoenix Feather at 2500\n|\nLAST RUNS|\n18450 pts|2310 m   187 slain   4:12\n9200 pts|1405 m   96 slain   2:40\n4100 pts|880 m   51 slain   1:31\n0 pts|312 m   14 slain   0:48\n2200 pts|640 m   33 slain   1:05\n700 pts|210 m   9 slain   0:30")
	var board: Node3D = course.get_child(0).get_node("Castle/Board")
	player.global_position = board.global_position + Vector3(-16.0, 7.0, 0.0)
	player.rotation.y = -PI * 0.5
	player._pitch = 0.0
	player._cam_pivot.rotation.x = 0.0
	for t in 40:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out.path_join("board.png"))
	print("saved")
	get_tree().quit()
