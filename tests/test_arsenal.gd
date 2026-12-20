extends Node
# The arcade loop: auto weapons kill on their own, gold levels you up into a
# pick, wisps chase you, and Endless really turns and has mob pads. Each of
# these fails silently in play -- a weapon that never fires looks exactly like
# one with nothing in range.

const GOBLIN := preload("res://blocks/goblin_archer.tscn")
var _main: Node
var _player: SurfPlayer
var _course: SurfCourse
var _failures: Array[String] = []


func _ready() -> void:
	_main = load("res://main.tscn").instantiate()
	add_child(_main)
	_player = _main.get_node("Player")
	_course = _main.get_node("Course")
	_course.build_map(_course.index_of("Castle Approach"))
	_player.respawn(0)
	await get_tree().physics_frame

	for weapon in ["bolt", "orbit", "nova", "storm", "trail", "cone"]:
		await _check_weapon_kills(weapon)
	await _check_level_up()
	await _check_wisp_chases()
	_check_elite()
	await _check_bomber()
	_check_kill_boost()
	_check_callouts()
	await _check_breach_wall()
	await _check_rune()
	await _check_fire_wave()
	await _check_swarm_grows()
	await _check_endless_turns()

	print("")
	if _failures.is_empty():
		print("PASS")
	else:
		for f in _failures:
			print("FAIL: " + f)
	get_tree().quit()


## Only `weapon`, at level 1, against one goblin a few metres off.
func _check_weapon_kills(weapon: String) -> void:
	var a := _player.arsenal()
	a.reset()
	a.levels = {weapon: 1}
	a._sync_orbs()
	_player.respawn(0)
	_player.velocity = Vector3.ZERO
	var goblin: GoblinArcher = GOBLIN.instantiate()
	goblin.fire_interval = 99.0
	_course.add_child(goblin)
	# Orbit flames circle at ~5 m, so put it on the circle; the rest, further.
	var off: Vector3 = {"orbit": Vector3(5.1, 0, 0), "trail": Vector3(1.5, 0, 0), "cone": Vector3(0, 0, 8)}.get(weapon, Vector3(6, 0, 8))
	goblin.global_position = _player.global_position + off - Vector3(0, 0.9, 0)
	var kills := _player.get_kills()
	var dead := false
	for tick in 120 * 5:
		await get_tree().physics_frame
		if _player.get_kills() > kills:
			dead = true
			break
	print("  %s: %s" % [weapon, "killed" if dead else "NO KILL"])
	if not dead:
		_failures.append("%s never killed a goblin in reach" % weapon)
	if is_instance_valid(goblin):
		goblin.queue_free()
	a.reset()


func _check_level_up() -> void:
	var a := _player.arsenal()
	a.reset()
	var items_before := _player.inventory().order.size()
	while a.level < 2:
		_player.add_kill()
	# The level-up screen takes the first card itself when headless.
	for tick in 5:
		await get_tree().process_frame
	var took := a.levels.size() > 0 \
		or _player.inventory().order.size() > items_before
	print("  level up: LV %d, pending %d, picked: %s" % [a.level, a.pending, str(took)])
	if a.level != 2:
		_failures.append("kills did not level the arsenal up")
	if a.pending != 0 or not took:
		_failures.append("a level-up was never picked")
	# The offer is three distinct cards.
	var rng := RandomNumberGenerator.new()
	var ids := {}
	for o in a.offers(rng):
		ids[o.id] = true
	if ids.size() != 3:
		_failures.append("level-up offered %d distinct cards, not 3" % ids.size())


func _check_wisp_chases() -> void:
	_player.arsenal().enabled = false
	_player.respawn(0)
	_player.velocity = Vector3.ZERO
	# Its patrol swings straight through where the player stands.
	var wisp := Wisp.new()
	wisp.home = _player.global_position + Vector3(4.0, 0.2, 0.0)
	wisp.axis = Vector3.RIGHT
	wisp.patrol_range = 6.0
	wisp.patrol_speed = 3.0
	_course.add_child(wisp)
	wisp.global_position = wisp.home
	var hit := false
	for tick in 120 * 4:
		await get_tree().physics_frame
		if _player.get_hit_fx() > 0.5:
			hit = true
			break
	print("  wisp: %s" % ("caught a standing player" if hit else "NEVER ARRIVED"))
	if not hit:
		_failures.append("a wisp never reached a standing player")
	_player.arsenal().enabled = true


func _check_swarm_grows() -> void:
	var d := SwarmDirector.new()
	var early := 0.0
	var late := 0.0
	for k in 200:
		early += d.pack_size(0.0) / d.spacing(0.0)
		late += d.pack_size(3000.0) / d.spacing(3000.0)
	d.free()
	print("  swarm: %.1f wisps per 100 m at the start, %.1f at 3 km" % [early / 2.0, late / 2.0])
	if late <= early * 3.0:
		_failures.append("the swarm does not grow with distance")
	await _check_swarm_patrols()


## On Endless, packs hang over the track ahead and do not chase.
func _check_swarm_patrols() -> void:
	_course.build_map(_course.index_of("Endless"))
	_player.respawn(0)
	_player.arsenal().enabled = false
	for k in 10:
		await get_tree().physics_frame
	var swarm := _course.get_child(0).get_node_or_null("Swarm")
	var wisps: Array = swarm.get_children() if swarm != null else []
	var drift := 0.0
	for k in 120:
		await get_tree().physics_frame
	for w in wisps:
		if is_instance_valid(w):
			var wisp: Wisp = w
			drift = maxf(drift, wisp.global_position.distance_to(wisp.home) - wisp.patrol_range - 1.5)
	print("  swarm on Endless: %d wisps placed, furthest off its patrol: %.1f m" % [wisps.size(), drift])
	if wisps.is_empty():
		_failures.append("no wisps were placed along Endless")
	if drift > 0.5:
		_failures.append("a wisp left its patrol (%.1f m) -- it is chasing" % drift)
	_player.arsenal().enabled = true


## Seeded Endless must contain real turns (pieces in a rotated frame, never
## past the heading limit), mob pads, and track z that keeps increasing.
func _check_endless_turns() -> void:
	var level: SurfEndless = load("res://levels/endless.tscn").instantiate()
	level.track_seed = 4821
	level.build_ahead = 9000.0
	level.swarm = false
	add_child(level)
	var turned := 0
	var widest := 0.0
	var arenas := 0
	for piece in level.get_children():
		if not piece.name.begins_with("Piece"):
			continue
		var yaw: float = absf((piece as Node3D).transform.basis.get_euler().y)
		widest = maxf(widest, rad_to_deg(yaw))
		if yaw > 0.01:
			turned += 1
		if piece.find_children("*", "GoblinArcher", true, false).size() >= 6 \
				and piece.find_children("*", "SurfCurvedRamp", true, false).is_empty():
			arenas += 1
	var increasing := true
	for i in range(1, level.checkpoint_z.size()):
		if level.checkpoint_z[i] <= level.checkpoint_z[i - 1]:
			increasing = false
	print("  endless: %d pieces in a turned frame (widest %.0f deg), %d mob pads, track z increasing: %s" % [
		turned, widest, arenas, str(increasing)])
	if turned == 0:
		_failures.append("Endless never turns")
	if widest > level.max_heading + 0.5:
		_failures.append("Endless turned past its heading limit (%.0f)" % widest)
	if arenas == 0:
		_failures.append("Endless has no mob pads")
	if not increasing:
		_failures.append("checkpoints do not run forward along the track")
	level.free()


## An elite soaks hits, then drops a chest where it died.
func _check_elite() -> void:
	var e := Wisp.new()
	e.kind = "elite"
	_course.add_child(e)
	e.global_position = _player.global_position + Vector3(0, 20, 60)
	var kills := _player.get_kills()
	var hits := 0
	while is_instance_valid(e) and not e._dying and hits < 20:
		e.die()
		hits += 1
	var chests := get_tree().get_nodes_in_group("chest").size()
	for c in get_tree().root.find_children("*", "Chest", true, false):
		chests += 1
	print("  elite: died after %d hits, chest dropped: %s" % [hits, str(chests > 0)])
	if hits < 4:
		_failures.append("an elite died in %d hits" % hits)
	if _player.get_kills() != kills + 1:
		_failures.append("an elite counted %d kills" % (_player.get_kills() - kills))
	if chests == 0:
		_failures.append("an elite dropped no chest")
	Engine.time_scale = 1.0


## A bomber that reaches you throws you sideways; its blast takes the swarm
## around it.
func _check_bomber() -> void:
	_player.arsenal().enabled = false
	_player.respawn(0)
	_player.velocity = Vector3.ZERO
	var bystander := Wisp.new()
	bystander.patrol_range = 0.0
	_course.add_child(bystander)
	var b := Wisp.new()
	b.kind = "bomber"
	_course.add_child(b)
	b.global_position = _player.global_position + Vector3(0, 0, 3.0)
	bystander.global_position = b.global_position + Vector3(2, 0, 0)
	var kills := _player.get_kills()
	await get_tree().physics_frame
	await get_tree().physics_frame
	var pushed := Vector2(_player.velocity.x, _player.velocity.z).length()
	var cleared := not is_instance_valid(bystander) or bystander._dying
	print("  bomber: knocked to %.0f m/s, bystander cleared: %s" % [pushed, str(cleared)])
	if pushed < 10.0:
		_failures.append("a bomber blast barely moved the player (%.1f m/s)" % pushed)
	if not cleared:
		_failures.append("a bomber blast left the wisp beside it alive")
	if _player.get_kills() <= kills:
		_failures.append("enemies caught in a bomber blast did not count as kills")
	_player.arsenal().enabled = true


func _check_kill_boost() -> void:
	_player.velocity = Vector3(0, 0, 20)
	_player.add_kill()
	var v := Vector2(_player.velocity.x, _player.velocity.z).length()
	print("  kill boost: 20.0 -> %.1f m/s" % v)
	if v <= 20.0:
		_failures.append("a kill did not speed the player up")


## Speed milestones and the distance record are called out once each.
func _check_callouts() -> void:
	var lu: LevelUp = _main.get_node("LevelUp")
	_main._start_run()
	_player.velocity = Vector3(0, 0, 30)    # ~1180 u/s
	_main._callouts()
	var speed_call := lu.last_announcement
	_main._best_at_start = 150.0
	_main._best_distance[_main._key()] = 150.0
	_player._distance = 200.0
	_main._callouts()
	var record_call := lu.last_announcement
	lu.last_announcement = ""
	_main._callouts()
	print("  callouts: '%s', then '%s', repeat: '%s'" % [speed_call, record_call, lu.last_announcement])
	if speed_call != "1000 u/s!":
		_failures.append("no 1000 u/s callout at 30 m/s")
	if record_call != "NEW RECORD":
		_failures.append("passing the best distance did not call NEW RECORD")
	if lu.last_announcement != "":
		_failures.append("a callout repeated within one run")


## Threading a breach wall's hole boosts you; hitting the stone costs speed.
## Both by crossing the wall's plane -- there is no collision to stop you.
func _check_breach_wall() -> void:
	_course.build_map(_course.index_of("Castle Approach"))
	_player.arsenal().enabled = false
	var results := []
	for through_hole in [true, false]:
		_player.respawn(0)
		var wall := BreachWall.new()
		wall.hole = Vector2(0.0, 6.0)
		wall.hole_radius = 5.0
		_course.add_child(wall)
		# Facing +Z, 10 m ahead; the player flies straight at the hole or 12 m
		# left of it, at the hole's height.
		var start := _player.global_position + Vector3(0.0 if through_hole else 12.0, 6.0, 0.0)
		wall.global_position = Vector3(_player.global_position.x, _player.global_position.y, start.z + 10.0)
		await get_tree().physics_frame
		_player.global_position = start - Vector3(0, 0.9, 0)
		_player.velocity = Vector3(0, 0, 30)
		var before := 30.0
		var after := 0.0
		for t in 60:
			await get_tree().physics_frame
			_player.velocity.y = 0.0
			if wall._used:
				after = Vector2(_player.velocity.x, _player.velocity.z).length()
				break
		results.append([wall._used, after - before])
		wall.queue_free()
	print("  breach wall: hole %s (%+.1f m/s), stone %s (%+.1f m/s)" % [
		str(results[0][0]), results[0][1], str(results[1][0]), results[1][1]])
	if not results[0][0] or results[0][1] <= 0.0:
		_failures.append("threading a breach wall's hole gave no boost")
	if not results[1][0] or results[1][1] >= 0.0:
		_failures.append("smashing through a breach wall cost no speed")
	_player.arsenal().enabled = true


## A fireball at the rune blows the wall open: used, no smash, rune gone.
func _check_rune() -> void:
	_course.build_map(_course.index_of("Castle Approach"))
	_player.arsenal().enabled = false
	_player.respawn(0)
	var wall := BreachWall.new()
	_course.add_child(wall)
	wall.global_position = _player.global_position + Vector3(0, 0, 40)
	await get_tree().physics_frame
	var rune := wall.get_node("Rune") as Node3D
	var ball: Fireball = load("res://player/fireball.tscn").instantiate()
	_course.add_child(ball)
	ball.global_position = rune.global_position + Vector3(0, 0, -20)
	ball.look_at(rune.global_position, Vector3.UP)
	for t in 60:
		await get_tree().physics_frame
		if wall._used:
			break
	print("  rune: shot breaks the wall: %s" % str(wall._used))
	if not wall._used:
		_failures.append("shooting a breach wall rune did not break it")
	wall.queue_free()
	_player.arsenal().enabled = true


## Right mouse: the wave rolls ahead and burns a goblin 30 m in front, and
## a second cast inside the cooldown does nothing.
func _check_fire_wave() -> void:
	_course.build_map(_course.index_of("Castle Approach"))
	_player.arsenal().enabled = false
	_player.respawn(0)
	_player.reset_score()
	await get_tree().physics_frame
	var goblin: GoblinArcher = GOBLIN.instantiate()
	goblin.fire_interval = 99.0
	_course.add_child(goblin)
	var ahead := -_player.get_aim_basis().z
	ahead.y = 0.0
	goblin.global_position = _player.global_position + ahead.normalized() * 30.0
	var kills := _player.get_kills()
	var cast: bool = _player.fire_wave().cast()
	var again: bool = _player.fire_wave().cast()
	for t in 120:
		await get_tree().physics_frame
		if _player.get_kills() > kills:
			break
	var killed := _player.get_kills() > kills
	print("  fire wave: cast %s, recast blocked %s, killed %s" % [str(cast), str(not again), str(killed)])
	if not cast or again:
		_failures.append("fire wave cooldown wrong (cast %s, recast %s)" % [str(cast), str(again)])
	if not killed:
		_failures.append("fire wave did not burn a goblin 30 m ahead")
	if is_instance_valid(goblin):
		goblin.queue_free()
	_player.arsenal().enabled = true
