extends Node
## Screenshots of each zone, a fork and a Warchief arena, for review.
## Windowed only (headless cannot render). Writes PNGs to OUT_DIR env or user://.

const SEED := 77777
var _fork_prow := Vector3.ZERO
var _town := Vector3.ZERO
var _warrens := {}

func _ready() -> void:
	var out := OS.get_environment("OUT_DIR")
	if out == "":
		out = OS.get_user_data_dir()
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	await get_tree().process_frame
	main.get_node("Menu").close()
	var player: SurfPlayer = main.get_node("Player")
	var course: SurfCourse = main.get_node("Course")
	course.build_map(course.index_of("Endless"))
	await get_tree().physics_frame
	var level: SurfEndless = course.get_child(0)
	level.track_seed = SEED
	level.lock_seed = true
	level.village_layout = OS.get_environment("VILLAGE_LAYOUT")
	level.warren_recipe = OS.get_environment("WARREN_RECIPE")
	level.swarm = false
	level.build_ahead = 9000.0
	level._ready()
	player.god = true
	player.noclip = true
	player._set_third_person(false)
	# Pick a checkpoint a few in from the start of each zone, plus a fork and a boss.
	var wanted := {}
	var seen := {}
	for i in course.checkpoints.size():
		var cp: Vector3 = course.checkpoints[i]
		var z := level.zone_at(cp)
		seen[z] = seen.get(z, 0) + 1
		if seen[z] == 3 and not wanted.has(z):
			wanted[z] = i
	for piece in level.get_children():
		for key in ["fork", "boss", "drawbridge"]:
			if piece.has_meta(key) and not wanted.has(key):
				wanted[key] = piece.get_meta("cp")
				if key == "fork":
					_fork_prow = (piece.get_node("Splitter").get_child(0) as Node3D).global_position
		if piece.get_meta("chest_spot", "") == "village" and not wanted.has("village"):
			_town = (piece.get_node("CampVillage") as Node3D).global_position
			var near := 0
			for i in course.checkpoints.size():
				if course.checkpoints[i].distance_to(_town) < course.checkpoints[near].distance_to(_town):
					near = i
			wanted["village"] = near
			wanted["village_street"] = near
	# The first warren arena, and one deep in the run (bigger, taller).
	for piece in level.get_children():
		if not piece.has_meta("warren") or not piece.has_node("CampWarren"):
			continue
		var n := int(String(piece.name).trim_prefix("Piece"))
		var key := "warren_early" if not _warrens.has("warren_early") else ("warren_late" if n > 45 else "")
		if key == "" or _warrens.has(key):
			continue
		var w := piece.get_node("CampWarren") as Node3D
		_warrens[key] = [w.global_position, piece.get_meta("warren"), w.get_meta("size")]
		var near := 0
		for i in course.checkpoints.size():
			if course.checkpoints[i].distance_to(w.global_position) < course.checkpoints[near].distance_to(w.global_position):
				near = i
		wanted[key] = near
	print("warrens: ", _warrens)
	if OS.get_environment("ONLY") != "":
		for k in wanted.keys():
			if not String(k).begins_with(OS.get_environment("ONLY")):
				wanted.erase(k)
	print("shots: ", wanted)
	# In track order: riding forward frees what is behind.
	var keys := wanted.keys()
	keys.sort_custom(func(a, b) -> bool: return wanted[a] < wanted[b])
	for key: String in keys:
		player.respawn(wanted[key])
		player.global_position += Vector3.UP * (14.0 if key in ["fork", "boss", "drawbridge"] else 4.0)
		player._pitch = -0.25 if key in ["fork", "boss", "drawbridge"] else -0.05
		if key == "fork":
			# From where you come in off the last wave, looking at the split.
			player.global_position = _fork_prow + player.global_basis.z * 60.0 + Vector3.UP * 8.0
			player._pitch = -0.2
		if _warrens.has(key):
			var size: float = _warrens[key][2]
			player.global_position = _warrens[key][0] + player.global_basis.z * (12.0 + 20.0 * size) + Vector3.UP * (12.0 + 18.0 * size)
			player._pitch = -0.5
		if key == "village":
			# From above the landing, looking down the street.
			player.global_position = _town + player.global_basis.z * 14.0 + Vector3.UP * 22.0
			player._pitch = -0.5
		elif key == "village_street":
			player.global_position = _town - player.global_basis.z * 14.0 + Vector3.UP * 1.0
			player._pitch = 0.0
		player._cam_pivot.rotation.x = player._pitch
		for t in 200:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := out.path_join("zone_%s.png" % key)
		img.save_png(path)
		print("saved ", path)
	get_tree().quit()
