extends Node
## A line-up of every swarm creature and a skeleton archer, for review.
## Windowed only. Writes creatures.png to OUT_DIR.

func _ready() -> void:
	var out := OS.get_environment("OUT_DIR")
	if out == "":
		out = OS.get_user_data_dir()
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.get_node("Menu").close()
	var player: SurfPlayer = main.get_node("Player")
	player.god = true
	player.noclip = true
	player._set_third_person(false)
	await get_tree().physics_frame
	var host := Node3D.new()
	main.add_child(host)
	var eye := player.global_position + Vector3.UP * 1.5
	var fwd := -player.global_basis.z
	var right := player.global_basis.x
	var kinds := ["wisp", "bat", "imp", "wraith", "vulture", "glider", "bomber"]
	for i in kinds.size():
		var w := Wisp.new()
		w.kind = kinds[i]
		w.patrol_range = 0.0
		w.home = eye + fwd * 9.0 + right * (i - 3) * 2.6 + Vector3.DOWN * 0.8
		host.add_child(w)
		w.global_position = w.home
		w.set_physics_process(false)
		w.look_at(eye, Vector3.UP)
	var skel: GoblinArcher = load("res://blocks/goblin_archer.tscn").instantiate()
	skel.undead = true
	skel.skin = Color(0.86, 0.83, 0.74)
	skel.cloth = Color(0.22, 0.22, 0.25)
	skel.fire_range = 0.0
	host.add_child(skel)
	skel.global_position = eye + fwd * 6.0 + right * 3.5 + Vector3.DOWN * 3.0
	for t in 60:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(out.path_join("creatures.png"))
	print("saved")
	get_tree().quit()
