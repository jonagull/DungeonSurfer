extends Node
## Screenshot of Grimwald's shop with sample purchases. Windowed only. Never
## saves: the profile path is cleared before anything is bought.

func _ready() -> void:
	var out := OS.get_environment("OUT_DIR")
	if out == "":
		out = OS.get_user_data_dir()
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.get_node("Menu").close()
	Profile.path = ""
	Profile.gold = 2650
	Profile.upgrades = {"vitality": 2, "gold_sense": 1}
	Profile.relics = ["magnet", "swift_boots", "slide_runes"]
	Profile.loadout = ["swift_boots", "slide_runes"]
	var shop: Shop = main.get_node("Shop")
	shop.lines = PackedStringArray(["Gold is worth more the faster you are moving when you take it."])
	shop.open()
	for t in 20:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out.path_join("shop.png"))
	print("saved")
	get_tree().quit()
