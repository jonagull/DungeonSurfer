extends Node
## Screenshots of the Speedrunners' Guild yard (Endless courtyard). Windowed
## only. Writes guild_*.png to OUT_DIR.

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
	var yard: Node3D = course.get_child(0).get_node("Castle/Guild")
	var o := yard.global_position
	var px: float = course.get_child(0).get_node("Castle/Board").global_position.x - 9.85
	# [name, position offset from (px, yard y), yaw]
	for shot: Array in [["stall", Vector3(3, 2, -8), -PI * 0.25], ["back", Vector3(0, 3, -14), 0.0],
			["fire", Vector3(2, 2, -32), 0.35]]:
		player.global_position = Vector3(px, o.y, o.z) + (shot[1] as Vector3) + Vector3(0, course.get_child(0).get_node("Castle/Board").global_position.y - o.y, 0)
		player.rotation.y = shot[2]
		player._pitch = 0.0
		player._cam_pivot.rotation.x = 0.0
		for t in 40:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png(out.path_join("guild_%s.png" % shot[0]))
	print("saved")
	get_tree().quit()
