extends Node
# The new track enemies and the Arcane Greatsword: they exist, they get placed
# deep in a run, and they do what they say.

var _failures: Array[String] = []


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var player: SurfPlayer = main.get_node("Player")
	var course: SurfCourse = main.get_node("Course")
	await get_tree().physics_frame
	course.build_map(course.index_of("Endless"))
	await get_tree().physics_frame
	player.arsenal().enabled = false
	var level: SurfEndless = course.get_child(0)
	level.track_seed = 77777
	level.lock_seed = true
	level.swarm = false
	level.build_ahead = 9000.0
	level._ready()

	# Placement: deep in a long track, every new kind turns up somewhere.
	var found := {"shield": 0, "alcove": 0, "brute": 0, "slit": 0, "crawler": 0, "skeleton": 0}
	for piece in level.get_children():
		for n in piece.get_children():
			if n is GoblinArcher and (n as GoblinArcher).shielded:
				found.shield += 1
			elif n is GoblinArcher and (n as GoblinArcher).undead:
				found.skeleton += 1
			elif n is Brute:
				found.brute += 1
			elif n is WallSlit:
				found.slit += 1
			elif n is FaceCrawler:
				found.crawler += 1
		if piece.find_children("*", "MeshInstance3D", false, false).size() >= 0:
			pass
	for piece in level.get_children():
		for n in piece.get_children():
			if n is GoblinArcher and n.fire_interval == 2.2:
				found.alcove += 1
	print("  placed: ", found)
	for k: String in found:
		_check("%s placed in 9 km" % k, found[k] > 0)

	var arena := Node3D.new()
	add_child(arena)
	player.respawn(0)
	player.noclip = true
	player.god = false
	var here := player.global_position

	# Shieldbearer: a hit from the front glances off; from behind it lands.
	var sb: GoblinArcher = load("res://blocks/goblin_archer.tscn").instantiate()
	sb.shielded = true
	sb.health = 2
	arena.add_child(sb)
	sb.global_position = here + Vector3(0, 0, 10)
	sb.rotation.y = 0.0   # faces -Z
	player.global_position = sb.global_position + Vector3(0, 0, -8)
	await get_tree().physics_frame
	sb.die()
	_check("shield blocks a hit from the front", sb.health == 2)
	player.global_position = sb.global_position + Vector3(0, 0, 8)
	await get_tree().physics_frame
	sb.die()
	_check("a hit from behind lands", sb.health == 1)

	# Brute: soaks hits; its shockwave catches you on the ground.
	var b := Brute.new()
	b.health = 3
	arena.add_child(b)
	b.global_position = here + Vector3(40, 0, 0)
	b.die()
	_check("brute soaks a hit", is_instance_valid(b) and b.health == 2)

	# Wall slit dies to one hit.
	var slit := WallSlit.new()
	arena.add_child(slit)
	slit.global_position = here + Vector3(-40, 10, 0)
	slit.die()
	_check("wall slit shatters", slit._dying)

	# Sword: locked without the unlock; slash cuts what is in front.
	Profile.upgrades = {}
	var key := InputEventKey.new()
	key.pressed = true
	key.physical_keycode = KEY_3
	player._unhandled_input(key)
	_check("sword locked until bought", player.weapon != "sword")
	Profile.upgrades = {"greatsword": 1}
	player._unhandled_input(key)
	_check("key 3 draws the sword once bought", player.weapon == "sword")
	player.global_position = here
	player.velocity = Vector3.ZERO
	var target: GoblinArcher = load("res://blocks/goblin_archer.tscn").instantiate()
	arena.add_child(target)
	var look := -player._camera.global_basis.z
	target.global_position = player._cam_pivot.global_position + look * 10.0 - Vector3.UP * 0.9
	player._slash()
	_check("slash cuts a goblin in front", target._dying)
	# Cleave: fly fast past a goblin and it is cut.
	var passer: GoblinArcher = load("res://blocks/goblin_archer.tscn").instantiate()
	arena.add_child(passer)
	passer.global_position = player.global_position + Vector3(2, 0, 0)
	player.velocity = Vector3(0, 0, 40)
	player._cleave()
	_check("flying past cleaves", passer._dying)
	player.set_weapon("staff")
	Profile.upgrades = {}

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
