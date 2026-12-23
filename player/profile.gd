class_name Profile

## What carries over between runs: banked gold, shop upgrades, owned relics and
## the relic loadout you take into Endless. Static, saved to its own file.
## Headless runs (the tests) never read or write it.
##
## Spent at Grimwald's shop in the Lobby (ui/shop.gd); applied when an Endless
## run starts (main.gd) and where each upgrade matters (player.gd, arsenal.gd).

## Permanent upgrades. `cost` has one price per rank.
const UPGRADES := {
	"vitality": {"name": "Vitality", "desc": "+15 max health per rank",
		"cost": [200, 450, 800, 1300, 2000]},
	"gold_sense": {"name": "Gold Sense", "desc": "+10% gold from every coin per rank",
		"cost": [250, 600, 1100, 1800]},
	"head_start": {"name": "Head Start", "desc": "Start every run with a random weapon",
		"cost": [900]},
	"extra_card": {"name": "Fourth Card", "desc": "Level-ups offer four cards",
		"cost": [1500]},
	"relic_slot": {"name": "Relic Slot", "desc": "Carry one more relic into a run",
		"cost": [1200, 3000]},
	"greatsword": {"name": "Arcane Greatsword", "desc": "Key 3: cleave what you fly past, slash a crescent",
		"cost": [2000]},
}
## Relics: run items you own for good, and equip into a loadout slot. Prices in
## gold. Locked items (Items.UNLOCKS) cannot be bought until unlocked.
const RELICS := {
	"magnet": 250, "swift_boots": 300, "thick_robe": 300, "lucky_coin": 400,
	"flow_keeper": 500, "slide_runes": 600, "vampiric": 700, "double_jump": 900,
}
const BASE_SLOTS := 2

static var gold := 0
static var upgrades := {}
static var relics: Array = []
static var loadout: Array = []
static var path := "" if DisplayServer.get_name() == "headless" else "user://profile.cfg"


static func rank(id: String) -> int:
	return int(upgrades.get(id, 0))


static func slots() -> int:
	return BASE_SLOTS + rank("relic_slot")


## Price of the next rank, or -1 when maxed.
static func next_cost(id: String) -> int:
	var costs: Array = UPGRADES[id].cost
	return costs[rank(id)] if rank(id) < costs.size() else -1


static func buy_upgrade(id: String) -> bool:
	var cost := next_cost(id)
	if cost < 0 or gold < cost:
		return false
	gold -= cost
	upgrades[id] = rank(id) + 1
	save()
	return true


static func buy_relic(id: String) -> bool:
	if relics.has(id) or not Items.unlocked(id) or gold < int(RELICS[id]):
		return false
	gold -= int(RELICS[id])
	relics.append(id)
	if loadout.size() < slots():
		loadout.append(id)
	save()
	return true


## Equip or unequip an owned relic. False when the loadout is full.
static func toggle_equip(id: String) -> bool:
	if loadout.has(id):
		loadout.erase(id)
	elif relics.has(id) and loadout.size() < slots():
		loadout.append(id)
	else:
		return false
	save()
	return true


static func bank(coins: int) -> void:
	if coins > 0:
		gold += coins
		save()


static func load_profile() -> void:
	var cfg := ConfigFile.new()
	if path == "" or cfg.load(path) != OK:
		return
	gold = int(cfg.get_value("profile", "gold", 0))
	upgrades = cfg.get_value("profile", "upgrades", {})
	relics = cfg.get_value("profile", "relics", [])
	loadout = cfg.get_value("profile", "loadout", [])


static func save() -> void:
	if path == "":
		return
	var cfg := ConfigFile.new()
	cfg.set_value("profile", "gold", gold)
	cfg.set_value("profile", "upgrades", upgrades)
	cfg.set_value("profile", "relics", relics)
	cfg.set_value("profile", "loadout", loadout)
	cfg.save(path)
