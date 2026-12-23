extends Node
# Zones, forks, the Warchief and Slide Runes: the wiring that breaks quietly.

var _failures: Array[String] = []


func _ready() -> void:
	# Zone order: Dungeon first, then every zone once per cycle, same per seed.
	_check("piece 1 is the Dungeon", Zones.at(5, 1) == "dungeon")
	var cycle := []
	for i in Zones.CYCLE.size():
		cycle.append(Zones.at(5, 1 + Zones.LENGTH * (i + 1)))
	cycle.sort()
	var want := Zones.CYCLE.duplicate()
	want.sort()
	_check("each zone once per cycle", cycle == want)
	_check("same seed, same order", Zones.at(5, 40) == Zones.at(5, 40))

	# Lifetime unlocks: a fresh save never rolls a locked item.
	Items.lifetime_kills = 0
	var rng := RandomNumberGenerator.new()
	var rolled_locked := false
	for i in 3000:
		if not Items.unlocked(Items.roll(rng, 1.0)):
			rolled_locked = true
	_check("locked items never roll", not rolled_locked)
	_check("next unlock is Slide Runes", Items.next_unlock(0) == ["slide_runes", 150])
	Items.lifetime_kills = 1 << 30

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

	var fork: Node3D = null
	var boss: Node3D = null
	var bridge: Drawbridge = null
	for piece in level.get_children():
		if piece.has_meta("drawbridge") and bridge == null:
			bridge = piece.get_node("Drawbridge")
		if piece.has_meta("fork") and fork == null:
			fork = piece
		if piece.has_meta("boss") and boss == null:
			boss = piece
	_check("a fork in 9 km", fork != null)
	_check("the fork splits with a wall", fork != null and fork.has_node("Splitter"))
	_check("a Warchief in 9 km", boss != null)

	if boss != null:
		var chief: GoblinArcher = boss.get_node("Warchief")
		var gate: StaticBody3D = boss.get_node("BossGate")
		var shape := gate.get_child(0) as CollisionShape3D
		# Stand within range: he should run around, and the HUD show his bar.
		player.noclip = true
		player.global_position = chief.global_position + Vector3(0, 6, -40)
		var was := chief.global_position
		for i in 90:
			await get_tree().physics_frame
		_check("the Warchief runs around", Vector2(chief.global_position.x - was.x,
			chief.global_position.z - was.z).length() > 2.0)
		await get_tree().process_frame
		_check("HUD shows the boss bar", main.get_node("HUD")._boss_bg.visible)
		player.noclip = false
		var hp := chief.health
		chief.die()
		_check("Warchief survives a hit", is_instance_valid(chief) and chief.health == hp - 1)
		for i in hp:
			chief.die()
		await get_tree().physics_frame
		_check("gate opens when he falls", shape.disabled)

	# Drawbridges are rarer: try a couple more seeds before calling it missing.
	for extra in [1, 4821]:
		if bridge != null:
			break
		level.track_seed = extra
		level._ready()
		for piece in level.get_children():
			if piece.has_meta("drawbridge"):
				bridge = piece.get_node("Drawbridge")
				break
	_check("a drawbridge turns up", bridge != null)
	if bridge != null:
		bridge.get_node("Rune").die()
		_check("shooting the rune drops the bridge", bridge.lowered)

	# Crypt goblins are skeletons: one hit drops them, they do not die.
	var skeleton: GoblinArcher = null
	for piece in level.get_children():
		if piece.get_meta("zone", "") == "crypt":
			var found := piece.find_children("*", "GoblinArcher", true, false)
			if not found.is_empty():
				skeleton = found[0]
				break
	_check("crypt goblins are undead", skeleton != null and skeleton.undead)
	if skeleton != null:
		skeleton.die()
		_check("a skeleton survives its first hit", is_instance_valid(skeleton) and not skeleton._dying)

	# Zone lookup from the player's side.
	var cp: Vector3 = course.checkpoints[2]
	_check("zone_at reaches the player", course.zone_at(cp) == level.zone_at(cp))

	# Slide steering needs Slide Runes.
	player.respawn(0)
	player.velocity = Vector3(0, 0, -20)
	player._slide(Vector3.RIGHT, 0.1)
	_check("no runes: slide holds its line", absf(player.velocity.x) < 0.01)
	player.inventory().add("slide_runes")
	player._slide(Vector3.RIGHT, 0.1)
	_check("with runes: slide steers", player.velocity.x > 0.5)

	# Ice pads are nearly frictionless.
	_check("ice friction is low", Zones.get_value("ice", "friction", 1.0) < 0.5)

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
