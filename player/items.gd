class_name Items

## Every item a chest can give, and the odds. Data only: the effects live where
## they apply (player.gd, fireball.gd, flow.gd, coin.gd), each reading its stack
## count from the player's Inventory.
##
## To add an item: add a row here, then read `player.item("your_id")` where it
## should do something.

const RARITIES := {
	"common": {"weight": 60.0, "color": Color(0.85, 0.87, 0.9), "label": "COMMON"},
	"rare": {"weight": 27.0, "color": Color(0.35, 0.6, 1.0), "label": "RARE"},
	"epic": {"weight": 10.0, "color": Color(0.72, 0.35, 1.0), "label": "EPIC"},
	"legendary": {"weight": 3.0, "color": Color(1.0, 0.72, 0.2), "label": "LEGENDARY"},
}
const ORDER := ["common", "rare", "epic", "legendary"]

const ITEMS := {
	"swift_boots": {"name": "Swift Boots", "rarity": "common",
		"desc": "+4% air strafe gain and top speed"},
	"quick_cast": {"name": "Quick Cast", "rarity": "common",
		"desc": "Fire 10% faster"},
	"thick_robe": {"name": "Thick Robe", "rarity": "common",
		"desc": "Arrows cost 25% less speed"},
	"magnet": {"name": "Gold Magnet", "rarity": "common",
		"desc": "+60% coin pull range"},
	"big_bolts": {"name": "Big Bolts", "rarity": "rare",
		"desc": "Bolts 35% bigger and easier to land"},
	"extra_pellets": {"name": "Extra Pellets", "rarity": "rare",
		"desc": "+3 shotgun bolts"},
	"flow_keeper": {"name": "Flow Keeper", "rarity": "rare",
		"desc": "Multiplier drains 30% slower"},
	"double_jump": {"name": "Double Jump", "rarity": "epic",
		"desc": "Jump again in the air"},
	"piercing": {"name": "Piercing Bolts", "rarity": "epic",
		"desc": "Bolts pass through 2 more goblins"},
	"chain_lightning": {"name": "Chain Lightning", "rarity": "legendary",
		"desc": "Every kill zaps 2 nearby goblins"},
}


## Pick a rarity, then an item of that rarity. `luck` 0..1 shifts weight from
## common toward the top tiers; chests deeper in a run carry more of it.
static func roll(rng: RandomNumberGenerator, luck := 0.0) -> String:
	var weights := {}
	var total := 0.0
	for r: String in ORDER:
		var w: float = RARITIES[r].weight
		if r == "common":
			w *= 1.0 - 0.6 * luck
		else:
			w *= 1.0 + 1.5 * luck
		weights[r] = w
		total += w
	var pick := rng.randf() * total
	var rarity := "common"
	for r: String in ORDER:
		pick -= weights[r]
		if pick <= 0.0:
			rarity = r
			break
	var pool := of_rarity(rarity)
	return pool[rng.randi() % pool.size()]


static func of_rarity(rarity: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in ITEMS:
		if ITEMS[id].rarity == rarity:
			out.append(id)
	return out


static func color(id: String) -> Color:
	return RARITIES[ITEMS[id].rarity].color
