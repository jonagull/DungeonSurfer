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
	# Track checks only. With 80 pieces built at once the crowds and the auto
	# weapons scanning them all would make this take many minutes.
	player.arsenal().enabled = false

	for s in SEEDS:
		var level: SurfEndless = course.get_child(0)
		level.track_seed = s
		level.lock_seed = true
		level.swarm = false
		level.build_ahead = 14000.0   # past piece 40 plus 10+ more
		level._ready()   # re-roll with the fixed seed
		# Before the catch check: riding the checkpoints frees early pieces.
		_check_clear_of_channel(level, s)
		_check_enemies_grow(level, s)
		_check_bottom_below_track(level, s)
		_check_descent(level, s)
		_check_roof_clear(level, s)
		_check_floating_chests(level, s)
		_check_slalom(level, s)
		await _check_checkpoints_catch(player, course, s)
	await _check_drop_respawns(player, course)
	await _check_no_snags(player, course)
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
		if piece is Node3D:
			out.append(["frame", (piece as Node3D).transform])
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
		level.swarm = false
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
		# Exactly what a respawn does: placed, standing still. (A forward push
		# would carry you straight off a wave that bends sideways.)
		player.respawn(i)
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
	# The first track piece: the start pad and the castle never stream out.
	var first: Node = null
	for c in level.get_children():
		if c.name.begins_with("Piece"):
			first = c
			break
	# Teleport far down the track and let it catch up.
	var far: Vector3 = course.checkpoints[-1]
	var far_t: float = level.checkpoint_z[-1]
	player.global_position = far
	for tick in 5:
		await get_tree().physics_frame
	var ahead: float = level.checkpoint_z[-1]
	print("streaming: player at track z=%.0f, track built to z=%.0f, %d pieces live" % [
		far_t, ahead, level.get_child_count()])
	if ahead < far_t + 1000.0:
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
			# Clear if it is above every wall's top edge, or (towers) outside
			# the x span every wall covers there -- never over a face or in the
			# channel between walls. Works for ridges, whose top edges meet in
			# the middle and whose low edges are the outside.
			var outboard_any := false
			var above_all := true
			var lo := INF
			var hi := -INF
			for ramp in ramps:
				# A fork has two lanes side by side: judge each tower or skiff
				# against its own lane only.
				if piece.has_meta("fork") and absf(ramp.position.x - n.position.x) > 45.0:
					continue
				var along: float = n.position.z - ramp.position.z
				var edge: Vector3 = ramp.edge_point(along)
				var low: Vector3 = ramp.bottom_point(along)
				lo = minf(lo, minf(edge.x, low.x))
				hi = maxf(hi, maxf(edge.x, low.x))
				if bottom <= edge.y:
					above_all = false
			if n is SurfPlatform and (n.position.x - half > hi or n.position.x + half < lo):
				outboard_any = true
			if not (outboard_any or above_all):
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
					var p: Vector3 = ramp.bottom_point(along)
					samples += 1
					if level.kill_height(piece.to_global(p)) > p.y - 5.0:
						bad += 1
			elif n is SurfPlatform and not n.is_in_group("tower"):
				samples += 1
				if level.kill_height(piece.to_global(n.position)) > n.position.y - 5.0:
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
	var mid: Vector3 = (ramp as SurfCurvedRamp).centre_point(ramp.length * 0.5)
	var fell := [false]
	var on_fell := func() -> void: fell[0] = true
	player.fell.connect(on_fell)
	player.global_position = piece.to_global(mid) + Vector3(0.0, -2.0, 0.0)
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
		# Track pieces only: the castle's gate braziers are meant to be there.
		if not piece.name.begins_with("Piece"):
			continue
		# Torches only: a chest's glow or a camp's fire is not a torch.
		var lights := 0
		for light in piece.find_children("*", "OmniLight3D", true, false):
			var in_chest := false
			var n: Node = light.get_parent()
			while n != null and n != piece:
				if n is Chest or n.is_in_group("camp"):
					in_chest = true
					break
				n = n.get_parent()
			if not in_chest:
				lights += 1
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



## Ride every wave shape and fail on any snag: a one-tick loss of a big chunk
## of speed while on the ramp is what an edge between two collision triangles
## feels like -- an invisible wall. Rides a third of the way up each wall with
## a push down the curve, which is what a rider does.
func _check_no_snags(player: SurfPlayer, course: SurfCourse) -> void:
	var level: SurfEndless = course.get_child(0)
	var main: Node = player.get_parent()
	main.fall_ends_run = false
	var rides := 0
	var snags := 0
	var shapes := {}
	var low_exit := 0
	var fell := [false]
	var on_fell := func() -> void: fell[0] = true
	player.fell.connect(on_fell)
	for piece in level.get_children():
		# Slalom pillars stand on the face on purpose: hitting one is the
		# player's mistake, not a seam in the ramp.
		if not piece.has_meta("shape") or piece.has_meta("slalom") or rides >= 40:
			continue
		for n in piece.get_children():
			# Goblins die to the auto weapons mid-ride, so a child can be gone.
			if not is_instance_valid(n) or not (n is SurfCurvedRamp):
				continue
			var ramp: SurfCurvedRamp = n
			rides += 1
			shapes[piece.get_meta("shape")] = true
			var start: Vector3 = piece.to_global(ramp.surface_point(6.0, ramp.width * 0.35, 1.2))
			var ahead: Vector3 = piece.to_global(ramp.surface_point(12.0, ramp.width * 0.35, 1.2))
			player.global_position = start
			player.velocity = (ahead - start).normalized() * 25.0
			player._air_time = 0.0
			fell[0] = false
			var last := player.get_horizontal_speed()
			# Track space, so a wave that turns is measured along the turn.
			var end_z: float = ramp.bottom_point(ramp.length).z
			for tick in 120 * 12:
				await get_tree().physics_frame
				# This rider never strafes, so it slides off the face sooner or
				# later; once it has fallen the ride is over, not stalled.
				if fell[0]:
					break
				var v := player.get_horizontal_speed()
				# Only a stop against the ramp being ridden is a snag: a rider
				# tumbling off it can hit anything.
				var on_ramp := false
				for c in player.get_slide_collision_count():
					if player.get_slide_collision(c).get_collider() == ramp:
						on_ramp = true
				if on_ramp and last > 10.0 and v < last * 0.6:
					snags += 1
					var hit := ""
					for c in player.get_slide_collision_count():
						var col := player.get_slide_collision(c)
						hit += " %s/%s n=%s" % [col.get_collider().get_parent().name, col.get_collider().name, str(col.get_normal().snapped(Vector3.ONE * 0.01))]
					print("  SNAG on %s (%s): %.1f -> %.1f m/s at %s hit%s" % [
						piece.name, piece.get_meta("shape"), last, v, str(player.global_position.snapped(Vector3.ONE)), hit])
					break
				last = v
				if level.track_z(player.global_position) > end_z:
					break
				if not player.is_surfing() and not player.is_on_floor() and player._air_time > 1.0:
					break
			if not fell[0] and level.track_z(player.global_position) < end_z - 5.0 \
					and player.get_horizontal_speed() < 5.0:
				low_exit += 1
	player.fell.disconnect(on_fell)
	print("snag check: %d rides over shapes %s, %d snags, %d stalled" % [
		rides, str(shapes.keys()), snags, low_exit])
	if snags > 0:
		_failures.append("%d snags (sudden stops) riding curved ramps" % snags)
	if shapes.size() < 3:
		_failures.append("only saw shapes %s, expected banana, bend and coaster" % str(shapes.keys()))


## The dungeon roof must stay well clear of every wave under it -- including
## ridges, whose crest is their highest point. 20 m: room to kick off a top
## edge without your head in the stone.
func _check_roof_clear(level: SurfEndless, s: int) -> void:
	var slabs := 0
	var worst := INF
	for piece in level.get_children():
		if not piece.name.begins_with("Piece"):
			continue
		var ramps: Array = []
		var roofs: Array = []
		for n in piece.get_children():
			if n is SurfRamp:
				ramps.append(n)
			elif n is MeshInstance3D and n.has_meta("roof"):
				roofs.append(n)
		for roof: MeshInstance3D in roofs:
			slabs += 1
			var size: Vector3 = (roof.mesh as BoxMesh).size
			var underside := roof.position.y - size.y * 0.5
			for ramp: SurfRamp in ramps:
				for k in 41:
					var edge: Vector3 = ramp.edge_point(ramp.length * k / 40.0)
					var local := roof.transform.affine_inverse() * edge
					if absf(local.x) <= size.x * 0.5 and absf(local.z) <= size.z * 0.5:
						worst = minf(worst, underside - edge.y)
	print("seed %d: %d roof slabs, closest wave edge %.1f m below a roof" % [s, slabs, worst])
	if worst < 20.0:
		_failures.append("seed %d: the roof comes within %.1f m of a wave" % [s, worst])


## Floating chests turn up, hang above the channel floor, and never sit in
## the roof.
func _check_floating_chests(level: SurfEndless, s: int) -> void:
	var found := 0
	for piece in level.get_children():
		for c in piece.get_children():
			if not c.is_in_group("floating_chest"):
				continue
			found += 1
			var y: float = (c as Node3D).position.y
			var floor_y: float = level._profile_y(piece.get_meta("profile"), (c as Node3D).position.z)
			if y < floor_y + 5.0:
				_failures.append("seed %d: floating chest at the channel floor" % s)
			for r in piece.find_children("*", "MeshInstance3D", false, false):
				if r.get_meta("roof", false) and absf(r.position.z - c.position.z) < 12.0 \
						and r.position.y - 3.0 < y:
					_failures.append("seed %d: floating chest inside the roof" % s)
	print("seed %d: %d floating chests" % [s, found])
	if found == 0:
		_failures.append("seed %d: no floating chests in a long track" % s)


## Slalom pillars: some get built, each leaves at least 12 m of open face on
## one side (measured on the ramp it stands on), and none blocks a respawn.
func _check_slalom(level: SurfEndless, s: int) -> void:
	var pillars := 0
	for piece in level.get_children():
		if not piece.has_meta("slalom"):
			continue
		var ramps: Array[SurfRamp] = []
		for n in piece.get_children():
			if n is SurfRamp:
				ramps.append(n)
		for n in piece.get_children():
			if not n.is_in_group("slalom_pillar"):
				continue
			pillars += 1
			var r: float = n.get_meta("radius")
			var p: Vector3 = n.position
			# Best open run of face beside this pillar, over the walls here.
			var best := 0.0
			var touches := false
			for ramp in ramps:
				# Every slice the pillar spans, not just its centre: on a face
				# that drifts sideways the footprint smears up or down it.
				var hits: Array[float] = []
				for k in 9:
					var along: float = p.z - ramp.position.z + lerpf(-r, r, k / 8.0)
					for i in 57:
						var up := ramp.width * i / 56.0
						var q: Vector3 = ramp.surface_point(along, up)
						if Vector2(q.x - p.x, q.z - p.z).length() < r + 1.0:   # + the rider
							hits.append(up)
				if hits.is_empty():
					continue
				touches = true
				best = maxf(best, maxf(hits.min(), ramp.width - hits.max()))
			# One that stands clear of every face blocks none of it.
			if touches and best < 12.0:
				_failures.append("seed %d: pillar in %s leaves only %.1f m of face open" % [s, piece.name, best])
		for c in level.checkpoints:
			for n in piece.get_children():
				if n.is_in_group("slalom_pillar"):
					var g: Vector3 = (n as Node3D).global_position
					if Vector2(c.x - g.x, c.z - g.z).length() < float(n.get_meta("radius")) + 2.0:
						_failures.append("seed %d: pillar in %s stands on a respawn" % [s, piece.name])
	print("seed %d: %d slalom pillars, all with an open side" % [s, pillars])
	if pillars == 0:
		_failures.append("seed %d: no slalom pillars in 14 km" % s)
