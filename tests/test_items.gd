extends Node
# Chests and items. Each effect lives in a different file and reads its stack
# count from the inventory, so the risk is one quietly doing nothing.

var _main: Node
var _player: SurfPlayer
var _loot: LootRoll
var _failures: Array[String] = []


func _ready() -> void:
	seed(4242)
	_main = load("res://main.tscn").instantiate()
	add_child(_main)
	_player = _main.get_node("Player")
	_loot = _main.get_node("LootRoll")
	await get_tree().physics_frame

	_check_odds()
	await _check_chest_gives_item()
	await _check_roll_screen()
	_check_stat_items()
	await _check_double_jump()
	await _check_pierce_and_chain()
	await _check_endless_has_chests()
	_check_run_reset()
	_check_batch3_items()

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


## Rarity odds land near the table, and luck shifts them upward.
func _check_odds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var tally := {"common": 0, "rare": 0, "epic": 0, "legendary": 0}
	var lucky := tally.duplicate()
	for i in 4000:
		tally[Items.ITEMS[Items.roll(rng, 0.0)].rarity] += 1
		lucky[Items.ITEMS[Items.roll(rng, 0.8)].rarity] += 1
	print("  odds: %s   with luck: %s" % [str(tally), str(lucky)])
	_check("common is the most frequent", tally.common > tally.rare and tally.rare > tally.epic)
	_check("legendary is rare (1-6%)", tally.legendary > 40 and tally.legendary < 240)
	_check("luck raises legendary odds", lucky.legendary > tally.legendary * 1.5)


## Riding into a chest hands over one item.
func _check_chest_gives_item() -> void:
	_player.reset_score()
	var chest: Chest = load("res://blocks/chest.tscn").instantiate()
	get_tree().current_scene.add_child(chest)
	chest.global_position = _player.global_position + Vector3(0, -0.8, 0)
	for tick in 5:
		await get_tree().physics_frame
	var total := 0
	for id: String in _player.inventory().counts:
		total += _player.inventory().count(id)
	_check("touching a chest gives exactly one item", total == 1)
	_check("the chest is used up", not is_instance_valid(chest) or chest._opened)


## The full roll: pauses, spins, charges, reveals, awards, unpauses.
func _check_roll_screen() -> void:
	_player.reset_score()
	_loot.show_in_headless = true
	_loot.open_chest(0.0)
	_check("roll pauses the game", get_tree().paused and _loot.is_rolling())
	var waited := 0.0
	while _loot._state != "reveal" and waited < 8.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	_check("reel stops and reveals within 8 s", _loot._state == "reveal")
	var won := _loot.last_prize
	_check("the card under the marker is the prize",
		_loot._cards[LootRoll.WIN_INDEX].get_meta("item") == won)
	_check("the prize is in the inventory", _player.item(won) == 1)
	_loot._close()
	_check("closing unpauses", not get_tree().paused and not _loot.is_rolling())
	_loot.show_in_headless = false


func _check_stat_items() -> void:
	_player.reset_score()
	var cd0: float = _player._weapon_cooldown()
	var boots0: float = _player._boots()
	_player.inventory().add("quick_cast")
	_player.inventory().add("swift_boots")
	_player.inventory().add("swift_boots")
	_check("Quick Cast shortens the cooldown", _player._weapon_cooldown() < cd0 * 0.95)
	_check("Swift Boots stack (+8% at x2)", is_equal_approx(_player._boots(), boots0 + 0.08))

	_player.velocity = Vector3(0, 0, 30)
	_player.take_hit(0.4)
	var plain := _player.velocity.z
	_player.inventory().add("thick_robe")
	_player.velocity = Vector3(0, 0, 30)
	_player.take_hit(0.4)
	_check("Thick Robe softens arrow hits", _player.velocity.z > plain + 1.0)

	var bolt: Fireball = load("res://player/fireball.tscn").instantiate()
	var r0 := bolt.enemy_radius
	_player.inventory().add("big_bolts")
	_player._apply_bolt_items(bolt)
	_check("Big Bolts widen the hit radius", bolt.enemy_radius > r0 * 1.3)
	bolt.free()


func _check_double_jump() -> void:
	_player.reset_score()
	_player.global_position = Vector3(0, 400, 0)
	_player.velocity = Vector3(0, -5, 0)
	await get_tree().physics_frame
	var without := await _tap_jump()
	await get_tree().physics_frame
	_player.inventory().add("double_jump")
	_player.velocity = Vector3(0, -5, 0)
	var with_item := await _tap_jump()
	print("  double jump: vy %.1f without, %.1f with" % [without, with_item])
	_check("Double Jump launches upward in the air", with_item > 5.0 and without < 0.0)


## A press registers as "just pressed" on the next physics tick, so hold it
## for a few before reading the result.
func _tap_jump() -> float:
	Input.action_press("jump")
	for i in 3:
		await get_tree().physics_frame
	Input.action_release("jump")
	return _player.velocity.y


## Two goblins in a line: a piercing bolt kills both. A third off to the side
## dies to Chain Lightning.
func _check_pierce_and_chain() -> void:
	_player.reset_score()
	var host := get_tree().current_scene
	var at := Vector3(0, 300, 0)
	var line: Array = []
	for z: float in [-20.0, -32.0]:
		line.append(_goblin(host, at + Vector3(0, 0, z)))
	var side := _goblin(host, at + Vector3(12, 0, -26))
	await get_tree().physics_frame

	_player.inventory().add("piercing")
	_player.inventory().add("chain_lightning")
	var bolt: Fireball = load("res://player/fireball.tscn").instantiate()
	_player._apply_bolt_items(bolt)
	host.add_child(bolt)
	bolt.global_position = at + Vector3(0, 0.9, -5)
	bolt.look_at(at + Vector3(0, 0.9, -60), Vector3.UP)
	for tick in 60:
		await get_tree().physics_frame
	var dead := 0
	for g in line:
		if not is_instance_valid(g) or g._dying:
			dead += 1
	_check("Piercing bolt kills both goblins in a line", dead == 2)
	_check("Chain Lightning kills the goblin beside them",
		not is_instance_valid(side) or side._dying)


func _goblin(host: Node, at: Vector3) -> Node3D:
	var g: Node3D = load("res://blocks/goblin_archer.tscn").instantiate()
	host.add_child(g)
	g.global_position = at
	g.process_mode = Node.PROCESS_MODE_DISABLED
	return g


func _check_endless_has_chests() -> void:
	var course: SurfCourse = _main.get_node("Course")
	course.build_map(course.index_of("Endless"))
	await get_tree().physics_frame
	var chests := get_tree().get_nodes_in_group("chest").size()
	print("  endless: %d chests in the first stretch" % chests)
	_check("endless track places chests", chests >= 1)


func _check_run_reset() -> void:
	_player.inventory().add("magnet")
	_main._start_run()
	_check("a new run clears the inventory", _player.inventory().order.is_empty())


## The batch 3 items: each one actually changes what it says.
func _check_batch3_items() -> void:
	var inv := _player.inventory()
	_player.reset_score()
	var area0: float = _player.arsenal()._area()
	inv.add("glass_cannon")
	_check("Glass Cannon cuts max HP to 70", _player.max_hp() == 70.0)
	_check("Glass Cannon widens weapon area", _player.arsenal()._area() > area0 * 1.4)

	_player.reset_score()
	_player.health = 50.0
	inv.add("vampiric")
	_player.add_kill()
	_check("Vampiric Bolts heal on a kill", _player.health > 50.0)

	_player.reset_score()
	inv.add("phoenix_feather")
	var died := [false]
	var on_died := func() -> void: died[0] = true
	_player.died.connect(on_died)
	_player.take_hit(0.0, 999.0)
	_check("Phoenix Feather saves you once at 30 HP", not died[0] and _player.health == 30.0)
	_player._since_hit = 99.0
	_player.take_hit(0.0, 999.0)
	_check("Phoenix Feather only works once", died[0])
	_player.died.disconnect(on_died)

	_player.reset_score()
	_player.velocity = Vector3(0, 0, 50)
	var slow_k: float = _player.fire_rate_scale()
	inv.add("momentum")
	_check("Momentum speeds fire above 40 m/s", _player.fire_rate_scale() < slow_k * 0.85)
	_player.velocity = Vector3.ZERO
	_check("Momentum does nothing when slow", is_equal_approx(_player.fire_rate_scale(), 1.0))
	_player.reset_score()
	for id in ["ember_boots", "second_wind", "rune_breaker", "lucky_coin"]:
		_check("%s has an icon" % id, Icons.texture(id) != null)
