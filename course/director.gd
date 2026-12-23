extends Node3D
class_name SwarmDirector

## Hangs packs of wisps over the track ahead of you. They never chase: each
## patrols back and forth across the track where it was placed, so a pack is
## a set of moving targets to shoot or thread between. Packs come closer
## together and bigger the further you get. Not seeded: the track is the same
## per seed, the swarm is not.

const WISP := preload("res://blocks/wisp.gd")

## A pack every this many metres at the start, tightening to min_spacing.
@export var start_spacing := 65.0
@export var min_spacing := 22.0
## Metres of distance over which spacing tightens and packs grow.
@export var ramp_up := 3000.0
## Packs are placed this far ahead and cleared this far behind.
@export var place_ahead := 350.0
@export var clear_behind := 150.0
## No packs before this far down the track (the castle and first drop).
@export var first_pack := 110.0
## Elites at fixed distances; bombers become common after bomber_from.
@export var elite_every := 400.0
@export var bomber_from := 250.0
@export var bomber_chance := 0.35

var _next_z := 0.0
var _next_elite := 0.0


func pack_size(distance: float) -> int:
	return 2 + mini(int(distance / 450.0), 5) + (1 if randf() < 0.5 else 0)


func spacing(distance: float) -> float:
	return lerpf(start_spacing, min_spacing, clampf(distance / ramp_up, 0.0, 1.0))


func _physics_process(_delta: float) -> void:
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer
	var level := get_parent()
	if player == null or not level.has_method("centre_at"):
		return
	var tz: float = level.track_z(player.global_position)
	if _next_z <= 0.0:
		_next_z = first_pack
		_next_elite = elite_every
	for w in get_children():
		if float(w.get_meta("tz", 0.0)) < tz - clear_behind:
			w.queue_free()
	var distance := player.get_distance()
	while _next_z < tz + place_ahead:
		var at: Array = level.centre_at(_next_z)
		if not at.is_empty():
			if _next_z >= _next_elite:
				_next_elite += elite_every
				_loot_goblin(_next_z)
			elif _next_z > bomber_from and randf() < bomber_chance * minf(_next_z / 1500.0, 1.0):
				_pack(at, _next_z, "bomber", randi_range(1, 2))
			else:
				_zone_pack(at, _next_z, level, pack_size(distance))
		_next_z += spacing(distance) * randf_range(0.8, 1.2)


## Each zone brings its own creatures (blocks/wisp.gd). Shooters come in
## smaller packs: three imps at once is a wall of fire.
const NATIVE := {"forge": "imp", "ice": "wraith", "crypt": "vulture", "warcamp": "glider"}


func _zone_pack(at: Array, tz: float, level: Node, size: int) -> void:
	var zone: String = level.zone_at_z(tz) if level.has_method("zone_at_z") else "dungeon"
	if zone == "dungeon" or (zone == "crypt" and randf() < 0.3):
		if randf() < 0.45:
			_pack(at, tz, "bat", size + 3, true)
		else:
			_pack(at, tz, "wisp", size)
		return
	var kind: String = NATIVE[zone]
	if randf() < 0.3:
		_pack(at, tz, "wisp", size)
	elif kind == "imp" or kind == "wraith":
		_pack(at, tz, kind, maxi(1, size / 2))
	else:
		_pack(at, tz, kind, maxi(1, size - 1))


## A Loot Goblin, waiting ahead with his sack (blocks/loot_goblin.gd). He
## bolts when you get close; catch him before he gets away.
func _loot_goblin(tz: float) -> void:
	var g := LootGoblin.new()
	g.level = get_parent()
	g.tz = tz
	var level := get_parent()
	var tier: int = level.depth_tier_at_z(tz) if level.has_method("depth_tier_at_z") else 1
	g.hp = 6 + 2 * tier
	g.speed = 30.0 + 3.0 * tier
	g.set_meta("tz", tz)
	add_child(g)


## A pack hung over the track: spread across it and a little along it, each
## patrolling across the track from its own spot, out of step with the rest.
func _pack(at: Array, tz: float, kind: String, count: int, hang := false) -> void:
	var centre: Vector3 = at[0]
	var across: Vector3 = at[1]
	var level := get_parent()
	var tier: int = level.depth_tier_at_z(tz) if level.has_method("depth_tier_at_z") else 1
	for i in count:
		var w: Wisp = WISP.new()
		w.kind = kind
		w.hp = maxi(w.hp, Zones.grunt_hp(tier))
		w.axis = across
		w.patrol_range = randf_range(10.0, 20.0)
		w.patrol_speed = randf_range(0.6, 1.2)
		w.home = centre + across * randf_range(-12.0, 12.0) \
			+ Vector3.UP * randf_range(12.0, 24.0) \
			+ Vector3(across.z, 0.0, -across.x) * randf_range(-10.0, 10.0)
		w.set_meta("tz", tz)
		# Bats roost under the vault and drop as you pass beneath.
		if hang and level.has_method("ceiling_height"):
			var roof: float = level.ceiling_height(w.home)
			if roof < INF:
				w.home.y = roof - 1.2
				w.hanging = true
		add_child(w)
		w.global_position = w.home
