class_name Zones

## Themed stretches of the Endless track. The run opens in the Dungeon (the
## castle descent, driven by depth as before), then cycles through the other
## zones in an order the seed picks. Data only: course/endless.gd colours and
## dresses the pieces, world/atmosphere.gd crossfades sky, fog and particles.
##
## To add a zone: add a row here and a case in ZoneDressing.dress().

## Pieces per zone.
const LENGTH := 12
## Zones after the opening Dungeon, shuffled per seed.
const CYCLE := ["forge", "ice", "crypt", "warcamp"]

const ALL := {
	"dungeon": {"name": "The Dungeon"},
	"forge": {
		"name": "The Forge",
		"stone": Color(0.36, 0.22, 0.17), "wall": Color(0.20, 0.12, 0.10), "pad": Color(0.30, 0.20, 0.16),
		"light": Color(1.0, 0.45, 0.15), "cloth": Color(0.15, 0.12, 0.11),
		"sky_top": Color(0.10, 0.03, 0.02), "sky_horizon": Color(0.55, 0.16, 0.05),
		"ground_horizon": Color(0.40, 0.10, 0.03), "ground_bottom": Color(0.08, 0.02, 0.01),
		"fog": Color(0.30, 0.09, 0.04), "fog_density": 0.0030,
		"sun": 0.55, "sun_color": Color(1.0, 0.5, 0.25), "ambient": 0.75, "sky_energy": 0.7,
		"motes": "embers",
	},
	"ice": {
		"name": "Ice Caves",
		"stone": Color(0.72, 0.84, 0.92), "wall": Color(0.42, 0.55, 0.66), "pad": Color(0.80, 0.90, 0.97),
		"light": Color(0.45, 0.80, 1.0), "cloth": Color(0.25, 0.40, 0.60),
		"sky_top": Color(0.10, 0.16, 0.24), "sky_horizon": Color(0.55, 0.72, 0.85),
		"ground_horizon": Color(0.45, 0.60, 0.72), "ground_bottom": Color(0.10, 0.14, 0.20),
		"fog": Color(0.62, 0.78, 0.90), "fog_density": 0.0040,
		"sun": 0.9, "sun_color": Color(0.75, 0.88, 1.0), "ambient": 1.2, "sky_energy": 0.9,
		"motes": "snow",
		## Pads are glare ice: almost no friction.
		"friction": 0.12,
	},
	"crypt": {
		"name": "The Crypt",
		"stone": Color(0.33, 0.33, 0.36), "wall": Color(0.15, 0.15, 0.18), "pad": Color(0.28, 0.28, 0.30),
		"light": Color(0.45, 1.0, 0.55), "cloth": Color(0.20, 0.22, 0.16),
		"sky_top": Color(0.01, 0.02, 0.02), "sky_horizon": Color(0.04, 0.08, 0.06),
		"ground_horizon": Color(0.03, 0.06, 0.05), "ground_bottom": Color(0.0, 0.0, 0.0),
		"fog": Color(0.07, 0.14, 0.10), "fog_density": 0.0065,
		"sun": 0.2, "sun_color": Color(0.6, 0.9, 0.7), "ambient": 0.55, "sky_energy": 0.25,
		"motes": "wisps",
	},
	"warcamp": {
		"name": "Goblin Warcamp",
		"stone": Color(0.48, 0.38, 0.28), "wall": Color(0.30, 0.22, 0.15), "pad": Color(0.45, 0.34, 0.22),
		"light": Color(1.0, 0.55, 0.25), "cloth": Color(0.55, 0.12, 0.08),
		"sky_top": Color(0.12, 0.07, 0.05), "sky_horizon": Color(0.45, 0.26, 0.14),
		"ground_horizon": Color(0.35, 0.22, 0.12), "ground_bottom": Color(0.06, 0.04, 0.03),
		"fog": Color(0.30, 0.21, 0.15), "fog_density": 0.0026,
		"sun": 0.7, "sun_color": Color(1.0, 0.72, 0.45), "ambient": 0.9, "sky_energy": 0.6,
		"motes": "ash",
		## More arenas, and a Warchief at the end.
		"arena_odds": 0.8,
	},
}


## The zone a piece belongs to. Same seed, same order.
static func at(seed: int, count: int) -> String:
	var i := zone_index(count)
	if i == 0:
		return "dungeon"
	var order := CYCLE.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7727 + 5
	for k in range(order.size() - 1, 0, -1):
		var j := rng.randi() % (k + 1)
		var t: String = order[k]
		order[k] = order[j]
		order[j] = t
	return order[(i - 1) % order.size()]


## 0 for the opening Dungeon, then 1, 2, ... one per zone passed.
static func zone_index(count: int) -> int:
	return maxi(count - 1, 0) / LENGTH


## Depth tier of a piece: 1 in the opening Dungeon, +1 for every zone after.
## The deeper, the tougher everything is.
static func depth(count: int) -> int:
	return zone_index(count) + 1


## Hits a grunt (goblin, wisp, zone creature) takes at a depth: 1 at depth
## 1-2, 2 at 3-4, 3 at 5-6 ... Weapons level up all run; enemies have to too.
static func grunt_hp(depth_tier: int) -> int:
	return maxi(1, (depth_tier + 1) / 2)


## How far into its zone a piece is, 0 .. LENGTH-1.
static func step(count: int) -> int:
	return maxi(count - 1, 0) % LENGTH


static func get_value(zone: String, key: String, fallback: Variant = null) -> Variant:
	return (ALL.get(zone, {}) as Dictionary).get(key, fallback)
