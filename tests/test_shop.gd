extends Node
# Grimwald's shop, banked gold, the loadout, depth toughness and the Loot Goblin.

var _failures: Array[String] = []


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var player: SurfPlayer = main.get_node("Player")
	var course: SurfCourse = main.get_node("Course")
	await get_tree().physics_frame

	# Buying: costs gold, refuses when short, ranks and relics stick.
	Profile.gold = 1000
	Profile.upgrades = {}
	Profile.relics = []
	Profile.loadout = []
	_check("buy Vitality", Profile.buy_upgrade("vitality") and Profile.gold == 800)
	_check("max hp +15", is_equal_approx(player.max_hp(), player.max_health + 15.0))
	_check("too poor for Fourth Card", not Profile.buy_upgrade("extra_card"))
	_check("buy a relic, auto-equipped", Profile.buy_relic("magnet") and Profile.loadout == ["magnet"])
	_check("cannot buy it twice", not Profile.buy_relic("magnet"))
	Profile.gold = 5000
	Profile.buy_relic("swift_boots")
	Profile.buy_relic("thick_robe")
	_check("loadout capped at slots", Profile.loadout.size() == Profile.slots())
	_check("unequip frees a slot", Profile.toggle_equip("magnet") and not Profile.loadout.has("magnet"))
	_check("equip into the freed slot", Profile.toggle_equip("thick_robe"))
	Profile.buy_upgrade("extra_card")
	var rng := RandomNumberGenerator.new()
	_check("Fourth Card offers four", player.arsenal().offers(rng).size() == 4)

	# The shop window builds a row per upgrade and relic.
	var shop: Shop = main.get_node("Shop")
	shop.open()
	_check("shop opens", shop.visible)
	_check("shop shows banked gold", shop._gold.text.begins_with(str(Profile.gold)))
	shop.close()

	# A run on Endless starts with the loadout; ending it banks the gold.
	course.build_map(course.index_of("Endless"))
	await get_tree().physics_frame
	_check("loadout carried into the run", player.item("swift_boots") > 0 and player.item("thick_robe") > 0)
	var before := Profile.gold
	player.collect_coin(40)
	main._start_run()
	_check("run gold is banked", Profile.gold >= before + 40)

	# Deeper goblins take more hits.
	_check("depth 1 grunts die in one", Zones.grunt_hp(1) == 1 and Zones.grunt_hp(3) == 2)
	var level: SurfEndless = course.get_child(0)
	level.track_seed = 77777
	level.lock_seed = true
	level.swarm = false
	level.build_ahead = 9000.0
	level._ready()
	var tough := false
	for piece in level.get_children():
		if int(piece.get_meta("depth", 1)) >= 3:
			for g in piece.find_children("*", "GoblinArcher", true, false):
				tough = tough or (g as GoblinArcher).health >= 2
	_check("depth 3 goblins take 2+ hits", tough)

	# Loot Goblin: wakes when you are near, runs, bleeds coins, dies.
	player.arsenal().enabled = false
	player.respawn(1)
	player.noclip = true
	var lg := LootGoblin.new()
	lg.level = level
	lg.tz = level.track_z(player.global_position) + 60.0
	lg.hp = 3
	level.add_child(lg)
	for i in 30:
		await get_tree().physics_frame
	_check("loot goblin bolts when you are close", lg._running and lg.tz > level.track_z(player.global_position) + 60.0)
	lg.die()
	_check("a hit does not kill him", is_instance_valid(lg) and not lg._dying)
	lg.die()
	lg.die()
	_check("third hit splits the sack", lg._dying)

	Profile.gold = 0
	Profile.upgrades = {}
	Profile.relics = []
	Profile.loadout = []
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
