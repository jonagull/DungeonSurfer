extends Node3D
## Renders the double barrel at key moments to PNGs, for checking the model
## and animation without playing. ./run.sh shots [out_dir]

var _out := "user://gun_shots"


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.09, 0.08, 0.12)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.48, 0.6)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 1.3
	add_child(sun)
	var torch := OmniLight3D.new()
	torch.position = Vector3(-1.5, 0.8, -1.0)
	torch.light_color = Color(1.0, 0.6, 0.3)
	torch.light_energy = 2.0
	torch.omni_range = 5.0
	add_child(torch)
	# A floor and, in the last shot, a wall right in your face (depth check).
	var floor_mesh := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	floor_mesh.mesh = pm
	floor_mesh.position = Vector3(0, -1.6, 0)
	add_child(floor_mesh)
	var wall := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(4, 4, 0.1)
	wall.mesh = wm
	wall.position = Vector3(0, 0, -0.25)
	wall.visible = false
	add_child(wall)
	var cam := Camera3D.new()
	cam.fov = 78.0
	cam.near = 0.05
	add_child(cam)
	var vm: Node3D = load("res://player/viewmodel.tscn").instantiate()
	cam.add_child(vm)
	await get_tree().process_frame
	vm.set_weapon("shotgun")
	var db: DoubleBarrel = vm._db
	db.set_process(false)
	var turn := OS.get_environment("TURN")
	if turn != "":
		var v := turn.split(",")
		db.reload_turn = Vector3(float(v[0]), float(v[1]), float(v[2]))
		db.reload_shift = Vector3(float(v[3]), float(v[4]), float(v[5]))
	var shots := [
		["idle", -1.0, 0.0, false],
		["fire", -1.0, 0.55, true],
		["open", 0.2, 0.0, false],
		["eject", 0.3, 0.0, false],
		["reach", 0.46, 0.0, false],
		["load", 0.62, 0.0, false],
		["seated", 0.7, 0.0, false],
		["snap", 0.86, 0.0, false],
	]
	for s in shots:
		var u: float = s[1]
		db._kx = s[2]
		db._flash_t = [0.0, 1.0] if s[3] else [1.0, 1.0]
		db.loaded = [u < 0.0 or u >= 0.68, u < 0.0 or u >= 0.68]
		db._update_lamps()
		for r in db._rims:
			r.visible = u < 0.24 or u >= 0.68
		if u >= 0.24 and db._spent.is_empty():
			db._pose(0.24)
			db._eject()
			for i in 6:
				db._tick_spent(1.0 / 60.0)
		db._pose(u)
		await _save(s[0])
	# Momentum magic at full charge (_glow is eased in-game, set it outright).
	for sp in db._spent:
		sp[0].queue_free()
	db._spent.clear()
	db.charge = 1.0
	db._glow = 1.0
	db._pose(-1.0)
	await _save("charged")
	db.charge = 0.0
	db._glow = 0.0
	wall.visible = true
	db._pose(-1.0)
	await _save("wall")
	get_tree().quit()


func _save(name: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(name + ".png"))
