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
	"phoenix_feather": {"name": "Phoenix Feather", "rarity": "legendary",
		"desc": "Once per run, survive a killing blow with 30 HP"},
	"ember_boots": {"name": "Ember Boots", "rarity": "rare",
		"desc": "Sliding leaves a trail of fire"},
	"second_wind": {"name": "Second Wind", "rarity": "common",
		"desc": "Threading a hole or breaking a wall heals 15"},
	"vampiric": {"name": "Vampiric Bolts", "rarity": "rare",
		"desc": "Every kill heals 1"},
	"momentum": {"name": "Momentum", "rarity": "rare",
		"desc": "Weapons fire 20% faster above 40 m/s"},
	"rune_breaker": {"name": "Rune Breaker", "rarity": "common",
		"desc": "Breaking a wall sets off a fire nova"},
	"glass_cannon": {"name": "Glass Cannon", "rarity": "epic",
		"desc": "+50% weapon area, 30 less max HP"},
	"lucky_coin": {"name": "Lucky Coin", "rarity": "common",
		"desc": "Chests roll rarer items"},
	"slide_runes": {"name": "Slide Runes", "rarity": "rare",
		"desc": "Steer while sliding (more stacks, sharper turns)"},
}


## Items you have to earn: lifetime goblins slain (saved between runs, see
## main.gd) before chests can roll them.
const UNLOCKS := {
	"slide_runes": 150,
	"double_jump": 400,
	"chain_lightning": 1000,
	"phoenix_feather": 2500,
}
## Set by main.gd from the save. Starts high so headless tests and anything
## without a save see every item.
static var lifetime_kills := 1 << 30


static func unlocked(id: String) -> bool:
	return lifetime_kills >= int(UNLOCKS.get(id, 0))


## The next locked item and the kill count it needs, or [] when all are open.
static func next_unlock(kills: int) -> Array:
	var best := []
	for id: String in UNLOCKS:
		var need: int = UNLOCKS[id]
		if need > kills and (best.is_empty() or need < best[1]):
			best = [id, need]
	return best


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
	var pool := of_rarity(rarity).filter(unlocked)
	if pool.is_empty():
		pool = of_rarity("common")
	return pool[rng.randi() % pool.size()]


static func of_rarity(rarity: String) -> Array[String]:
	var out: Array[String] = []
	for id: String in ITEMS:
		if ITEMS[id].rarity == rarity:
			out.append(id)
	return out


static func color(id: String) -> Color:
	return RARITIES[ITEMS[id].rarity].color
