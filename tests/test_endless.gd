extends Node
# The endless track: same seed must give the same track, it must keep building
# ahead of you and free what is behind, and -- the one that matters -- every
# checkpoint it generates must catch a player who falls from it, across seeds.
# A generator bug otherwise shows up as one unlucky run in fifty.

const SEEDS := [1, 4821, 77777]
var _failures: Array[String] = []


func _ready() -> void:
	_check_deterministic()
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var player: SurfPlayer = main.get_node("Player")
	var course: SurfCourse = main.get_node("Course")
	await get_tree().physics_frame
	course.build_map(course.index_of("Endless"))
	await get_tree().physics_frame

	for s in SEEDS:
		var level: SurfEndless = course.get_child(0)
		level.track_seed = s
		level.build_ahead = 20000.0   # well past piece 40
		level._ready()   # re-roll with the fixed seed
		# Before the catch check: riding the checkpoints frees early pieces.
		_check_clear_of_channel(level, s)
		_check_enemies_grow(level, s)
		_check_bottom_below_track(level, s)
		_check_descent(level, s)
		await _check_checkpoints_catch(player, course, s)
	await _check_drop_respawns(player, course)
	await _check_streaming(player, course)

	print("")
	if _failures.is_empty():
		print("PASS")
	else:
		for f in _failures:
			print("FAIL: " + f)
	get_tree().quit()


## Everything the seed decides: ramps, towers, skiffs, goblins.
func _ramps(level: Node) -> Array:
	var out := []
	for piece in level.get_children():
		for n in piece.get_children():
			if n is SurfRamp:
				out.append([n.position, n.length, n.side])
			elif n is Skiff:
				out.append(["skiff", n.position, n.goblins, n.phase, n.speed])
			elif n is SurfPlatform or n is GoblinArcher:
				out.append([n.get_class(), n.position])
	return out


func _check_deterministic() -> void:
	var scene: PackedScene = load("res://levels/endless.tscn")
	var tracks := []
	for s in [4821, 4821, 4822]:
		var level: SurfEndless = scene.instantiate()
		level.track_seed = s
		add_child(level)
		tracks.append(_ramps(level))
		level.free()
	print("ramps built: %d" % tracks[0].size())
	if tracks[0].is_empty() or tracks[0] != tracks[1]:
		_failures.append("same seed built different tracks")
	if tracks[0] == tracks[2]:
		_failures.append("different seeds built the same track")


func _check_checkpoints_catch(player: SurfPlayer, course: SurfCourse, s: int) -> void:
	var dropped := 0
	var n: int = mini(course.checkpoints.size(), 60)
	for i in n:
		player.respawn(i)
		player.velocity = Vector3(0.0, 0.0, 18.0)
		var caught := false
		for tick in 300:
			await get_tree().physics_frame
			if player.is_on_floor() or player.is_surfing():
				caught = true
				break
		if not caught:
			dropped += 1
			_failures.append("seed %d checkpoint %d drops the player into nothing" % [s, i])
	print("seed %d: %d/%d checkpoints catch" % [s, n - dropped, n])


func _check_streaming(player: SurfPlayer, course: SurfCourse) -> void:
	var level: SurfEndless = course.get_child(0)
	level.build_ahead = 1500.0
	var first := level.get_child(1)   # child 0 is the start pad
	# Teleport far down the track and let it catch up.
	var far: Vector3 = course.checkpoints[-1]
	player.global_position = far
	for tick in 5:
		await get_tree().physics_frame
	var ahead: float = course.checkpoints[-1].z
	print("streaming: player z=%.0f, track built to z=%.0f, %d pieces live" % [
		far.z, ahead, level.get_child_count()])
	if ahead < far.z + 1000.0:
		_failures.append("track did not extend ahead of the player")
	if is_instance_valid(first) and not first.is_queued_for_deletion():
		_failures.append("pieces behind the player were not freed")


## No tower or skiff may sit in the channel between the walls below the ramps'
## top edge -- that is the space you surf through.
func _check_clear_of_channel(level: Node, s: int) -> void:
	var checked := 0
	for piece in level.get_children():
		var ramps: Array[SurfRamp] = []
		for n in piece.get_children():
			if n is SurfRamp:
				ramps.append(n)
		if ramps.is_empty():
			continue
		for n in piece.get_children():
			var half := 0.0
			var bottom := 0.0
			if n is SurfPlatform and n.is_in_group("tower"):
				half = n.size.x * 0.5
				bottom = n.position.y - n.size.y
			elif n is Skiff:
				half = n.deck.x * 0.5 + n.travel   # its whole swing
				bottom = n.position.y - n.deck.y
			else:
				continue
			checked += 1
			for ramp in ramps:
				var along: float = (n.position.z - ramp.position.z) / cos(ramp.rotation.x)
				var edge: Vector3 = ramp.transform * (ramp.up_slope() * ramp.width + Vector3(0, 0, along))
				var cx: float = piece.get_meta("cx", 0.0)
				var outboard: bool = absf(n.position.x - cx) - half > absf(edge.x - cx) and n is SurfPlatform
				var above: bool = bottom > edge.y
				if not (outboard or above):
					_failures.append("seed %d: %s in %s sits in the surf channel" % [s, n.name, piece.name])
	print("seed %d: %d towers/skiffs clear of the channel" % [s, checked])


## Enemy count per 10 pieces after piece 40 must beat pieces 10-20, so long
## runs keep getting harder once d has capped.
func _check_enemies_grow(level: Node, s: int) -> void:
	var early := 0
	var late := 0
	var late_pieces := 0
	for piece in level.get_children():
		if not piece.name.begins_with("Piece"):
			continue
		var i := int(piece.name.trim_prefix("Piece"))
		var goblins := piece.find_children("*", "GoblinArcher", true, false).size()
		if i >= 10 and i < 20:
			early += goblins
		elif i > 40:
			late += goblins
			late_pieces += 1
	var late_per_10 := late * 10.0 / maxi(late_pieces, 1)
	print("seed %d: goblins per 10 pieces: %d at 10-20, %.1f after 40 (%d pieces)" % [
		s, early, late_per_10, late_pieces])
	if late_pieces < 10 or late_per_10 <= early:
		_failures.append("seed %d: enemies do not grow after piece 40" % s)


## The respawn floor must sit below every ramp and pad, everywhere -- one spot
## where it pokes above the track teleports a rider who is doing fine.
func _check_bottom_below_track(level: SurfEndless, s: int) -> void:
	var bad := 0
	var samples := 0
	for piece in level.get_children():
		for n in piece.get_children():
			if n is SurfRamp:
				var ramp: SurfRamp = n
				for k in 11:
					var along := ramp.length * k / 10.0
					var p: Vector3 = ramp.transform * Vector3(0, 0, along)
					samples += 1
					if level.kill_height(p.z) > p.y - 5.0:
						bad += 1
			elif n is SurfPlatform and not n.is_in_group("tower"):
				samples += 1
				if level.kill_height(n.position.z) > n.position.y - 5.0:
					bad += 1
	print("seed %d: respawn floor below the track at %d/%d samples" % [s, samples - bad, samples])
	if bad > 0:
		_failures.append("seed %d: respawn floor is above the track at %d samples" % [s, bad])


## Dropping straight down the channel must respawn you within ~2 s.
func _check_drop_respawns(player: SurfPlayer, course: SurfCourse) -> void:
	var level: SurfEndless = course.get_child(0)
	var piece: Node3D = level.get_child(3)
	var ramp: SurfRamp = null
	for n in piece.get_children():
		if n is SurfRamp:
			ramp = n
	if ramp == null:
		return
	var mid: Vector3 = ramp.transform * Vector3(0, 0, ramp.length * 0.5)
	var fell := [false]
	var on_fell := func() -> void: fell[0] = true
	player.fell.connect(on_fell)
	player.global_position = Vector3(0.0, mid.y - 2.0, mid.z)
	player.velocity = Vector3.ZERO
	var ticks := 0
	for tick in 120 * 4:
		await get_tree().physics_frame
		ticks = tick
		if fell[0]:
			break
	player.fell.disconnect(on_fell)
	print("drop through the channel: respawned after %.2fs" % (ticks / 120.0))
	if not fell[0] or ticks > 120 * 2.5:
		_failures.append("dropping through the channel did not respawn within 2.5 s")


## The castle top is lit by the storm, the dungeon by torches: no torches on
## top, torches once deep, and the track really does get deep.
func _check_descent(level: SurfEndless, s: int) -> void:
	var top_torches := 0
	var deep_torches := 0
	var deepest := 0.0
	for piece in level.get_children():
		var lights := piece.find_children("*", "OmniLight3D", true, false).size()
		var y := float(piece.get_meta("y0", 0.0))
		var d := level.depth_at(y)
		deepest = maxf(deepest, d)
		if d < level.torch_depth:
			top_torches += lights
		elif d > 0.5:
			deep_torches += lights
	print("seed %d: deepest %.2f, torches on top %d, torches deep %d" % [s, deepest, top_torches, deep_torches])
	if deepest < 0.99:
		_failures.append("seed %d: the track never reaches the dungeon" % s)
	if top_torches > 0 or deep_torches == 0:
		_failures.append("seed %d: torches in the wrong place (top %d, deep %d)" % [s, top_torches, deep_torches])
