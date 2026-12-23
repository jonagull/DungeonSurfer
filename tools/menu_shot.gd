extends Node
## Screenshots of the menu, closed and with Settings open. Windowed only.

func _ready() -> void:
	var out := OS.get_environment("OUT_DIR")
	if out == "":
		out = OS.get_user_data_dir()
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var menu: CanvasLayer = main.get_node("Menu")
	for t in 30:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out.path_join("menu.png"))
	menu._settings.visible = true
	for t in 10:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out.path_join("menu_settings.png"))
	print("saved")
	get_tree().quit()
