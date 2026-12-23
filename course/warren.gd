extends RefCounted
class_name Warren

## Goblin warrens: camps built from stolen junk, rolled from a recipe.
##
## A recipe (hamlet, grove, heap, marsh, fort, wild) sets the kind of camp and
## ranges for four knobs -- size, mushrooms, height, clutter -- plus how far a
## palisade goes round. The knobs roll inside those ranges, then every building
## rolls its own shape: 1-4 shack floors, cap size and colour, stilt height...
## So two groves still differ. The Warren Generator artifact draws the same
## recipes in 3D; numbers here match it.
##
## Gameplay: shack decks, stilt decks, towers and bridges are solid tops to
## land on; mushroom caps bounce you up; burrow mounds are little surf hills;
## yurt cones shed you sideways. The front strip (where you land) stays clear.
##
## Everything rolls on the rng you pass (the level's _camp_rng), so a warren
## never changes the track a seed builds. Buildings are filled in one per tick
## through the level's job queue; the plan (where, what) is made at once.

const RECIPES := {
	"hamlet": {"size": [0.0, 0.25], "shroom": [0.1, 0.45], "height": [0.0, 0.35], "clutter": [0.2, 0.6],
		"wall": [0.0, 0.2], "centre": ["bonfire", "totem"],
		"types": {"yurt": 3.0, "mound": 3.0, "stack": 1.5, "barrel": 1.0, "mushroom": 1.0}},
	"grove": {"size": [0.3, 0.8], "shroom": [0.75, 1.0], "height": [0.2, 0.6], "clutter": [0.3, 0.7],
		"wall": [0.0, 0.25], "centre": ["giant", "cauldron"],
		"types": {"mushroom": 6.0, "mound": 2.0, "yurt": 1.0, "stack": 1.0}},
	"heap": {"size": [0.35, 0.85], "shroom": [0.0, 0.35], "height": [0.65, 1.0], "clutter": [0.7, 1.0],
		"wall": [0.0, 0.4], "centre": ["cauldron", "bonfire"],
		"types": {"stack": 5.0, "tower": 2.0, "barrel": 2.0, "stilts": 1.0}},
	"marsh": {"size": [0.4, 0.9], "shroom": [0.2, 0.6], "height": [0.5, 0.85], "clutter": [0.2, 0.5],
		"wall": [0.0, 0.15], "centre": ["totem", "cauldron"],
		"types": {"stilts": 5.0, "mushroom": 1.5, "yurt": 1.0, "tower": 1.0}},
	"fort": {"size": [0.6, 1.0], "shroom": [0.0, 0.25], "height": [0.3, 0.7], "clutter": [0.5, 0.9],
		"wall": [0.8, 1.0], "centre": ["bonfire", "totem"],
		"types": {"yurt": 3.0, "tower": 2.0, "stack": 2.0, "barrel": 1.0}},
	"wild": {"size": [0.0, 1.0], "shroom": [0.0, 1.0], "height": [0.0, 1.0], "clutter": [0.0, 1.0],
		"wall": [0.0, 1.0], "centre": ["bonfire", "totem", "cauldron", "giant"],
		"types": {"stack": 2.0, "mushroom": 2.0, "yurt": 2.0, "stilts": 1.5, "mound": 1.5, "barrel": 1.0, "tower": 1.0}},
}

## Recipe odds per zone.
const ZONE_RECIPES := {
	"dungeon": {"grove": 3.0, "hamlet": 2.0, "heap": 2.0, "marsh": 1.0, "fort": 0.5, "wild": 1.0},
	"forge": {"heap": 3.0, "hamlet": 1.5, "fort": 1.0, "grove": 1.0, "wild": 1.0},
	"ice": {"hamlet": 2.5, "marsh": 1.5, "grove": 1.5, "fort": 1.0, "wild": 1.0},
	"crypt": {"marsh": 2.5, "grove": 2.0, "heap": 1.0, "hamlet": 1.0, "wild": 1.0},
	"warcamp": {"fort": 3.0, "heap": 2.0, "hamlet": 1.0, "wild": 1.0},
}

const PALETTES := {
	"dungeon": {"plank": Color("6b4a2e"), "plank2": Color("7d5838"), "dark": Color("3e2a1a"), "hide": Color("a5825c"),
		"hide2": Color("8a6846"), "rust": Color("9a4f30"), "bone": Color("e4d8bd"), "moss": Color("5b7a34"),
		"stone": Color("6d6a66"), "stalk": Color("d8ccb2"), "caps": [Color("9c3b2a"), Color("a8552a"), Color("7a3a6a")],
		"glow": Color("9be15d"), "small": Color("6fffd0"), "lamp": Color("ff9a52"), "flag": Color("9c3b2a"), "ground": Color("4a3a2a")},
	"forge": {"plank": Color("4a3324"), "plank2": Color("3a281c"), "dark": Color("1e1612"), "hide": Color("7a5a40"),
		"hide2": Color("5e4432"), "rust": Color("b0552a"), "bone": Color("cfc2a6"), "moss": Color("5a4a2a"),
		"stone": Color("4a4440"), "stalk": Color("c9b49a"), "caps": [Color("d0642a"), Color("2a2220"), Color("b03a1a")],
		"glow": Color("ff7a2a"), "small": Color("ffb05a"), "lamp": Color("ffb05a"), "flag": Color("b03a1a"), "ground": Color("2e2420")},
	"ice": {"plank": Color("6a6a72"), "plank2": Color("7a7a84"), "dark": Color("3a3e48"), "hide": Color("c6cdd6"),
		"hide2": Color("a6b0bc"), "rust": Color("5a6a80"), "bone": Color("f0f2f4"), "moss": Color("7a9aaa"),
		"stone": Color("9aa6b4"), "stalk": Color("e6eef4"), "caps": [Color("4a8ad0"), Color("6ac0e0"), Color("8a7ad0")],
		"glow": Color("7ae0ff"), "small": Color("9af0ff"), "lamp": Color("bfe8ff"), "flag": Color("3a6aa0"), "ground": Color("8a98a8")},
	"crypt": {"plank": Color("524a4e"), "plank2": Color("5e5458"), "dark": Color("262226"), "hide": Color("8a7e86"),
		"hide2": Color("6e6470"), "rust": Color("5a4a5a"), "bone": Color("ece4d6"), "moss": Color("4a5a4a"),
		"stone": Color("6a6670"), "stalk": Color("d6d0cc"), "caps": [Color("6a3a8a"), Color("4a2a5a"), Color("8a5aa0")],
		"glow": Color("c08aff"), "small": Color("d0a0ff"), "lamp": Color("c08aff"), "flag": Color("4a2a5a"), "ground": Color("3e3a40")},
	"warcamp": {"plank": Color("6e4a2c"), "plank2": Color("80583a"), "dark": Color("3a2618"), "hide": Color("b08a5e"),
		"hide2": Color("94704a"), "rust": Color("9a4f30"), "bone": Color("e8dcc0"), "moss": Color("5e6e34"),
		"stone": Color("6e665e"), "stalk": Color("d8c8a8"), "caps": [Color("b02a1e"), Color("9c3b2a")],
		"glow": Color("ff8a3a"), "small": Color("ffd070"), "lamp": Color("ff9a52"), "flag": Color("b02a1e"), "ground": Color("4e3626")},
}

## Footprint radius each kind is planned with.
const RADIUS := {"stack": 3.0, "mushroom": 3.4, "yurt": 3.4, "stilts": 3.0, "mound": 4.5, "barrel": 3.2, "tower": 2.2}
## Up-speed a mushroom cap throws you at (m/s). Jump is 7.6; 15 is ~5.6 m.
const CAP_LAUNCH := 15.0

static var _mats := {}


## Pick a recipe for `zone`, by its odds.
static func pick_recipe(zone: String, rng: RandomNumberGenerator) -> String:
	var odds: Dictionary = ZONE_RECIPES.get(zone, ZONE_RECIPES["dungeon"])
	var total := 0.0
	for w: float in odds.values():
		total += w
	var roll := rng.randf() * total
	for r: String in odds:
		roll -= odds[r]
		if roll <= 0.0:
			return r
	return "hamlet"


## Roll the knobs for `recipe`. `grow` (0..1, how far into the run) pulls size
## and height down early on, so first camps are small enough to hop through
## at low speed; a fifth of camps are tiny patches whatever the progress.
static func roll_knobs(recipe: String, rng: RandomNumberGenerator, grow: float) -> Dictionary:
	var rec: Dictionary = RECIPES[recipe]
	var k := {}
	for key in ["size", "shroom", "height", "clutter", "wall"]:
		var r: Array = rec[key]
		k[key] = rng.randf_range(r[0], r[1])
	k.size = clampf(float(k.size) * (0.35 + 0.65 * grow), 0.0, 1.0)
	k.height = clampf(float(k.height) * (0.45 + 0.55 * grow), 0.0, 1.0)
	if rng.randf() < 0.2:
		k.size = rng.randf_range(0.0, 0.12)
	if float(k.size) < 0.4:
		k.wall = minf(float(k.wall), 0.0)
	return k


## Lay a warren out on a pad. `at` is the footprint's front-centre on the pad
## top (piece space); `area` its width (x) and length (z, away from you).
## `crowd` goblins; `chest` puts a chest on the highest deck or out back.
static func build(level: SurfEndless, piece: Node3D, at: Vector3, area: Vector2, recipe: String,
		zone: String, k: Dictionary, crowd: int, rng: RandomNumberGenerator, chest: bool) -> Node3D:
	var town := Node3D.new()
	town.name = "CampWarren"
	town.add_to_group("camp")
	town.position = at
	town.set_meta("recipe", recipe)
	town.set_meta("size", float(k.size))
	piece.add_child(town)
	var pal: Dictionary = PALETTES.get(zone, PALETTES["dungeon"])
	var rec: Dictionary = RECIPES[recipe]
	var hw := area.x * 0.5
	var front := 4.0
	var back := area.y
	var placed: Array = []   # [x, z, r]
	# The centrepiece.
	var c := Vector3(rng.randf_range(-0.08, 0.08) * area.x, 0.0, (front + back) * 0.5)
	var centre: String = rec.centre[rng.randi() % rec.centre.size()]
	if centre == "giant" and float(k.size) < 0.2:
		centre = "cauldron"
	var holder := _slot(town, c, rng.randf() * TAU)
	placed.append([c.x, c.z, 4.0])
	level._later(piece, _centre.bind(holder, centre, pal, rng.randi()))
	# Bog pools in a marsh.
	if recipe == "marsh":
		for i in 3 + rng.randi() % 4:
			var r := rng.randf_range(2.0, 4.5)
			_cyl(town, r, r, 0.06, 12, Color(0.16, 0.22, 0.1), Vector3(rng.randf_range(-hw + r, hw - r), 0.03,
				rng.randf_range(front, back)), Vector3.ZERO, 0.15)
	# Buildings, weighted by the recipe; mushrooms by the knob.
	var weights: Dictionary = rec.types.duplicate()
	weights["mushroom"] = float(weights.get("mushroom", 0.3)) * (0.2 + float(k.shroom) * 2.4)
	var total := 0.0
	for w: float in weights.values():
		total += w
	var want := roundi(2.0 + area.x * area.y / 170.0 * rng.randf_range(0.75, 1.1))
	var plans: Array = []   # [slot, kind, seed]
	var tries := 0
	while plans.size() < want and tries < want * 25:
		tries += 1
		var roll := rng.randf() * total
		var kind := "stack"
		for t: String in weights:
			roll -= weights[t]
			if roll <= 0.0:
				kind = t
				break
		var est: float = RADIUS[kind]
		var p := Vector3(rng.randf_range(-hw + est, hw - est), 0.0, rng.randf_range(front + est, back - est))
		if absf(p.x) + est > hw:
			continue
		var ok := true
		for q: Array in placed:
			if Vector2(q[0] - p.x, q[1] - p.z).length() < q[2] + est + 1.6:
				ok = false
				break
		if not ok:
			continue
		placed.append([p.x, p.z, est])
		plans.append([_slot(town, p, rng.randf() * TAU), kind, rng.randi()])
	# The tops each building ends up with, filled in as they build.
	var tops: Array = []
	for pl: Array in plans:
		level._later(piece, _building.bind(pl[0], pl[1], pal, pl[2], k, tops))
	level._later(piece, _finish.bind(level, piece, town, pal, rng.randi(), k, area, c, crowd, tops, chest))
	return town


## An empty node where a building will go, so boulders and the like already
## see it (the level's _blockers reads camp children).
static func _slot(town: Node3D, p: Vector3, ry: float) -> Node3D:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = ry
	town.add_child(n)
	return n


# ---------------------------------------------------------------- buildings

static func _building(g: Node3D, kind: String, pal: Dictionary, seed: int, k: Dictionary, tops: Array) -> void:
	if not is_instance_valid(g):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var top := 0.0
	match kind:
		"stack": top = _stack(g, pal, rng, k)
		"mushroom": top = _mushroom(g, pal, rng, k, 1.0)
		"yurt": top = _yurt(g, pal, rng)
		"stilts": top = _stilts(g, pal, rng, k)
		"mound": top = _mound(g, pal, rng)
		"barrel": top = _barrel(g, pal, rng)
		"tower": top = _tower(g, pal, rng, k)
	g.set_meta("kind", kind)
	g.set_meta("top", top)
	if top > 1.8 and kind != "mushroom":
		tops.append(g)


## Shacks piled on shacks, each twisted a little. Every deck is solid.
static func _stack(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator, k: Dictionary) -> float:
	var floors := 1 + roundi(float(k.height) * 3.0 * rng.randf_range(0.6, 1.1))
	var w := rng.randf_range(3.4, 4.8)
	var d := rng.randf_range(3.2, 4.4)
	var y := 0.0
	var at := Vector3.ZERO
	for f in floors:
		var h := rng.randf_range(1.7, 2.8)
		_shack(g, pal, rng, Vector3(w, h, d), at + Vector3(0.0, y, 0.0), rng.randf_range(-0.6, 0.6), f == 0)
		y += h + 0.2
		at += Vector3(rng.randf_range(-0.6, 0.6), 0.0, rng.randf_range(-0.6, 0.6))
		w *= rng.randf_range(0.66, 0.85)
		d *= rng.randf_range(0.66, 0.85)
	if rng.randf() < 0.6:
		_cyl(g, 0.16, 0.2, 2.0, 6, pal.rust, at + Vector3(w * 0.4, y + 0.8, 0.0), Vector3(0, 0, -0.12))
	if floors > 1 or rng.randf() < 0.5:
		_ladder(g, pal, Vector3(1.4, 0.0, 2.6), 2.6, rng.randf_range(-0.3, 0.3))
	if rng.randf() < 0.4:
		_lantern(g, pal, Vector3(-2.2, 2.3, 2.1), false)
	return y


## One shack: a solid box with a plank deck on top, door, glowing window, patches.
static func _shack(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator, s: Vector3, at: Vector3,
		ry: float, door: bool) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.y = ry
	g.add_child(n)
	_solid(n, Vector3(s.x, s.y + 0.2, s.z), Vector3(0, (s.y + 0.2) * 0.5, 0))
	var wall: Color = pal.plank if rng.randf() < 0.5 else pal.plank2
	# Walls lean a touch: the look is crooked, the collision stays square.
	var body := _box(n, s, wall, Vector3(0, s.y * 0.5, 0), Vector3(rng.randf_range(-0.04, 0.04), 0, rng.randf_range(-0.05, 0.05)))
	body.name = "Walls"
	var x := -s.x * 0.5 + 0.35
	while x < s.x * 0.5:
		_box(n, Vector3(0.08, s.y, 0.06), pal.dark, Vector3(x, s.y * 0.5, s.z * 0.5 + 0.03))
		x += 0.7
	if door:
		_box(n, Vector3(0.9, 1.6, 0.1), Color(0.08, 0.05, 0.03), Vector3(rng.randf_range(-0.2, 0.2) * s.x, 0.8, s.z * 0.5 + 0.07))
	_box(n, Vector3(0.45, 0.4, 0.08), pal.glow, Vector3(s.x * 0.28, s.y * 0.62, s.z * 0.5 + 0.06), Vector3.ZERO, 1.2)
	_box(n, Vector3(0.9, 0.7, 0.06), pal.rust if rng.randf() < 0.5 else pal.hide2,
		Vector3(-s.x * 0.3, s.y * 0.6, s.z * 0.5 + 0.08), Vector3(0, 0, rng.randf_range(-0.2, 0.2)))
	# The deck overhangs: a few planks, one darker.
	var planks := maxi(3, roundi((s.x + 0.7) / 0.6))
	for i in planks:
		var pw := (s.x + 0.7) / planks
		_box(n, Vector3(pw - 0.05, 0.2, s.z + 0.7 + rng.randf_range(-0.2, 0.2)), pal.plank if i % 3 else pal.plank2,
			Vector3(-(s.x + 0.7) * 0.5 + (i + 0.5) * pw, s.y + 0.1, rng.randf_range(-0.08, 0.08)))


## A giant mushroom. The cap is solid and bounces you.
static func _mushroom(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator, k: Dictionary, scale: float) -> float:
	var s := rng.randf_range(0.7, 1.3) * scale
	var h := rng.randf_range(3.0, 5.5) * s * (0.8 + float(k.height) * 0.4)
	var cr := rng.randf_range(2.4, 3.8) * s
	var caps: Array = pal.caps
	var col: Color = caps[rng.randi() % caps.size()]
	_cyl(g, 0.75 * s, 1.1 * s, h, 9, pal.stalk, Vector3(0, h * 0.5, 0), Vector3.ZERO)
	var stalk := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.95 * s
	cyl.height = h
	cs.shape = cyl
	cs.position.y = h * 0.5
	stalk.add_child(cs)
	g.add_child(stalk)
	if s > 0.85:
		_box(g, Vector3(0.9, 1.7, 0.2), Color(0.16, 0.1, 0.06), Vector3(0, 0.85, 1.0 * s))
		_cyl(g, 0.34, 0.34, 0.12, 8, pal.glow, Vector3(0.4 * s, h * 0.55, 0.88 * s), Vector3(PI * 0.5, 0, 0), 1.1)
	var thick := cr * 0.32
	_dome(g, cr, thick, col, Vector3(0, h, 0))
	_cyl(g, cr * 1.01, cr * 1.01, 0.22, 12, Color("e8dcc6"), Vector3(0, h - 0.05, 0), Vector3.ZERO)
	for i in 4 + rng.randi() % 6:
		var a := rng.randf() * TAU
		var dd := cr * rng.randf_range(0.25, 0.8)
		_ico(g, 0.2 + rng.randf() * 0.2, Color("f0e6d4"), Vector3(cos(a) * dd, h + thick * sqrt(1.0 - (dd / cr) ** 2), sin(a) * dd), Vector3(1, 0.45, 1))
	_cap(g, cr, h, thick)
	if rng.randf() < 0.3:
		var bh := h * rng.randf_range(0.45, 0.7)
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var c2 := cr * rng.randf_range(0.4, 0.6)
		var b := Vector3(side * cr * 0.75, 0.0, cr * 0.3)
		_cyl(g, 0.35 * s, 0.5 * s, bh, 7, pal.stalk, b + Vector3(0, bh * 0.5, 0), Vector3(0, 0, -side * 0.15))
		_dome(g, c2, c2 * 0.4, caps[rng.randi() % caps.size()], b + Vector3(0, bh, 0))
		_cap(g, c2, bh, c2 * 0.4, b)
	return h + thick


## A solid dome-shaped cap with a bounce trigger just over it.
static func _cap(g: Node3D, r: float, y: float, thick: float, at := Vector3.ZERO) -> void:
	var body := StaticBody3D.new()
	body.position = at + Vector3(0, y, 0)
	var cs := CollisionShape3D.new()
	cs.shape = _dome_shape(r, thick)
	body.add_child(cs)
	g.add_child(body)
	var bounce := Area3D.new()
	bounce.position = at + Vector3(0, y + thick * 0.5, 0)
	var bs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = r * 0.95
	cyl.height = thick + 0.9
	bs.shape = cyl
	bounce.add_child(bs)
	bounce.body_entered.connect(func(b: Node3D) -> void:
		if b is SurfPlayer:
			(b as SurfPlayer).velocity.y = maxf((b as SurfPlayer).velocity.y, CAP_LAUNCH)
			Sfx.play(b, "smack", -10.0, 1.8))
	g.add_child(bounce)


## Hides over a round frame, tusks out of the roof. The cone sheds you.
static func _yurt(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator) -> float:
	var s := rng.randf_range(0.7, 1.25)
	var r := 3.0 * s
	var h := 1.7 * s
	var roof := 2.6 * s
	_cyl(g, r, r * 1.03, h, 9, pal.hide, Vector3(0, h * 0.5, 0), Vector3.ZERO)
	_cyl(g, 0.35 * s, r * 1.15, roof, 9, pal.hide2, Vector3(0, h + roof * 0.5, 0), Vector3.ZERO)
	var pts := PackedVector3Array()
	for i in 9:
		var a := TAU * i / 9.0
		pts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		pts.append(Vector3(cos(a) * r * 1.1, h, sin(a) * r * 1.1))
	pts.append(Vector3(0, h + roof, 0))
	_convex(g, pts)
	for i in 4 + rng.randi() % 4:
		var a := TAU * i / 6.0 + 0.3
		_cyl(g, 0.0, 0.14 * s, 1.5 * s, 5, pal.bone, Vector3(cos(a) * 0.6 * s, h + roof, sin(a) * 0.6 * s),
			Vector3(sin(a) * 0.7, 0, -cos(a) * 0.7))
	_box(g, Vector3(1.0, 1.4, 0.15), Color(0.08, 0.05, 0.03), Vector3(0, 0.7, r + 0.02))
	if rng.randf() < 0.6:
		_cyl(g, 0.05, 0.06, 2.6, 5, pal.dark, Vector3(1.4 * s, 1.3, r + 0.6), Vector3.ZERO)
		_ico(g, 0.3, pal.bone, Vector3(1.4 * s, 2.75, r + 0.6), Vector3(1, 1.1, 1))
	return 0.0


## A deck on leaning stilts, often a hut on it, a ladder up.
static func _stilts(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator, k: Dictionary) -> float:
	var s := rng.randf_range(0.8, 1.2)
	var h := rng.randf_range(4.0, 5.0) + float(k.height) * 4.0
	var w := rng.randf_range(4.0, 5.6) * s
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		_cyl(g, 0.17, 0.24, h + 0.3, 6, pal.plank2, Vector3(c.x * w * 0.42, h * 0.5, c.y * w * 0.42),
			Vector3(c.y * 0.03 + rng.randf_range(-0.05, 0.05), 0, -c.x * 0.03 + rng.randf_range(-0.05, 0.05)))
	for sd in [-1.0, 1.0]:
		_cyl(g, 0.06, 0.06, h * 0.85, 4, pal.dark, Vector3(sd * w * 0.42, h * 0.45, 0), Vector3(0.75, 0, 0))
	_deck(g, pal, rng, Vector2(w, w), h)
	if rng.randf() < 0.75:
		_shack(g, pal, rng, Vector3(w * 0.55, rng.randf_range(1.6, 2.2), w * 0.5),
			Vector3(rng.randf_range(-0.5, 0.5), h + 0.1, rng.randf_range(-0.5, 0.5)), rng.randf_range(-0.5, 0.5), true)
	_ladder(g, pal, Vector3(w * 0.4, 0.0, w * 0.62), h + 0.4, 0.0)
	_cyl(g, 0.04, 0.05, 3.0, 4, pal.dark, Vector3(w * 0.45, h + 1.5, -w * 0.45), Vector3.ZERO)
	_box(g, Vector3(0.05, 0.9, 1.3), pal.flag, Vector3(w * 0.45, h + 2.6, -w * 0.45 + 0.65))
	return h


## A grassy burrow: a smooth hump you can pop off at speed.
static func _mound(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator) -> float:
	var s := rng.randf_range(0.6, 1.3)
	var r := 4.2 * s
	var h := 2.3 * s
	_dome(g, r, h, pal.ground.lightened(0.05), Vector3.ZERO)
	_dome(g, r * 0.72, h * 0.5, pal.moss, Vector3(0, h * 0.52, 0))
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = _dome_shape(r, h)
	body.add_child(cs)
	g.add_child(body)
	_cyl(g, 0.9 * s, 0.9 * s, 0.3, 10, Color(0.08, 0.05, 0.02), Vector3(0, 0.95 * s, r * 0.9), Vector3(PI * 0.5 - 0.35, 0, 0))
	for i in 7:
		var a := PI * i / 6.0
		_ico(g, 0.26, pal.stone, Vector3(cos(a) * 1.15 * s, 0.95 * s + sin(a) * 1.1 * s - 0.1, r * 0.88 - sin(a) * 0.3), Vector3.ONE)
	if rng.randf() < 0.7:
		_cyl(g, 0.18, 0.2, 1.6, 6, pal.rust, Vector3(-r * 0.25, h + 0.3, -r * 0.2), Vector3(0.1, 0, 0.15))
	return 0.0


## A giant's ale barrel on its side, a door in the end.
static func _barrel(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator) -> float:
	var s := rng.randf_range(0.75, 1.2)
	var rad := 2.2 * s
	var length := 5.0 * s
	var n := 12
	for i in n:
		var a := TAU * i / n
		_box(g, Vector3(length, rad * 0.55, 0.2), pal.plank if i % 2 else pal.plank2,
			Vector3(0, rad + sin(a) * rad, cos(a) * rad), Vector3(a, 0, 0))
	for x in [-0.42, -0.14, 0.14, 0.42]:
		_cyl(g, rad * 1.05, rad * 1.05, 0.25, n, pal.dark, Vector3(x * length, rad, 0), Vector3(0, 0, PI * 0.5))
	_cyl(g, rad * 0.97, rad * 0.97, 0.15, n, pal.dark, Vector3(length * 0.5 + 0.05, rad, 0), Vector3(0, 0, PI * 0.5))
	_box(g, Vector3(0.15, 1.7, 1.0), Color(0.08, 0.05, 0.03), Vector3(length * 0.5 + 0.15, 0.95, 0))
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = rad
	cyl.height = length
	cs.shape = cyl
	cs.position.y = rad
	cs.rotation.z = PI * 0.5
	body.add_child(cs)
	g.add_child(body)
	return rad * 2.0


## Crates and barrels stacked as high as they go, a spiked crow's nest.
static func _tower(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator, k: Dictionary) -> float:
	var y := 0.0
	var limit := 5.0 + float(k.height) * 7.0 + rng.randf_range(-1.0, 1.0)
	while y < limit:
		var h := rng.randf_range(1.3, 1.8)
		if rng.randf() < 0.6:
			var sz := Vector3(rng.randf_range(2.0, 3.0), h, rng.randf_range(2.0, 3.0))
			var ry := rng.randf() * 3.0
			var crate := _box(g, sz, pal.plank if rng.randf() < 0.5 else pal.plank2, Vector3(0, y + h * 0.5, 0), Vector3(0, ry, 0))
			_solid(crate, sz, Vector3.ZERO)
		else:
			var r := rng.randf_range(1.0, 1.3)
			_cyl(g, r, r, h, 10, pal.plank2, Vector3(0, y + h * 0.5, 0), Vector3.ZERO)
			_cyl(g, r + 0.05, r + 0.05, 0.12, 10, pal.dark, Vector3(0, y + h * 0.3, 0), Vector3.ZERO)
			_solid(g, Vector3(r * 1.6, h, r * 1.6), Vector3(0, y + h * 0.5, 0))
		y += h
	_deck(g, pal, rng, Vector2(3.4, 3.4), y + 0.1)
	for i in 10:
		var a := TAU * i / 10.0
		_cyl(g, 0.0, 0.11, 1.1, 4, pal.bone, Vector3(cos(a) * 1.8, y + 0.6, sin(a) * 1.8), Vector3(sin(a) * 0.5, 0, -cos(a) * 0.5))
	_lantern(g, pal, Vector3(-1.5, y - 0.4, 1.1), false)
	return y + 0.2


# ---------------------------------------------------------------- centre and finish

static func _centre(g: Node3D, kind: String, pal: Dictionary, seed: int) -> void:
	if not is_instance_valid(g):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	match kind:
		"cauldron":
			_cyl(g, 1.2, 0.8, 1.2, 10, Color(0.17, 0.17, 0.2), Vector3(0, 0.75, 0), Vector3.ZERO)
			_cyl(g, 1.08, 1.08, 0.08, 10, pal.glow, Vector3(0, 1.32, 0), Vector3.ZERO, 1.8)
			for i in 4:
				_ico(g, 0.14 + rng.randf() * 0.1, pal.glow, Vector3(rng.randf_range(-0.6, 0.6), 1.4, rng.randf_range(-0.6, 0.6)), Vector3.ONE, 2.0)
			_ico(g, 0.35, Color(1.0, 0.48, 0.16), Vector3(0, 0.15, 0), Vector3(1.3, 0.6, 1.3), 2.0)
			_solid(g, Vector3(2.2, 1.4, 2.2), Vector3(0, 0.7, 0))
			_light(g, pal.glow, Vector3(0, 2.4, 0), 18.0)
		"bonfire":
			for i in 9:
				var a := TAU * i / 9.0
				_ico(g, 0.35, pal.stone, Vector3(cos(a) * 1.6, 0.2, sin(a) * 1.6), Vector3(1.2, 0.7, 1))
			for i in 5:
				_cyl(g, 0.15, 0.2, 2.6, 5, pal.dark, Vector3(0, 0.9, 0), Vector3(0.5, i * 1.25, 0))
			_cyl(g, 0.0, 0.9, 2.2, 6, pal.lamp, Vector3(0, 1.3, 0), Vector3.ZERO, 2.0)
			_cyl(g, 0.0, 0.5, 1.4, 6, Color(1.0, 0.88, 0.54), Vector3(0, 1.1, 0), Vector3.ZERO, 2.4)
			_light(g, pal.lamp, Vector3(0, 2.5, 0), 22.0)
		"totem":
			var y := 0.0
			for i in 5:
				var s := 1.4 - i * 0.14
				_box(g, Vector3(s, 1.3, s), pal.dark if i < 4 else pal.bone, Vector3(0, y + 0.65, 0), Vector3(0, i * 0.4, 0))
				y += 1.3
			for sd in [-1.0, 1.0]:
				_box(g, Vector3(0.12, 0.12, 0.05), pal.glow, Vector3(sd * 0.2, 5.6, 0.48), Vector3.ZERO, 2.4)
			for i in 5:
				var a := TAU * i / 5.0
				_cyl(g, 0.06, 0.08, 1.6, 5, pal.dark, Vector3(cos(a) * 2.2, 0.8, sin(a) * 2.2), Vector3.ZERO)
				_ico(g, 0.2, pal.glow, Vector3(cos(a) * 2.2, 1.75, sin(a) * 2.2), Vector3(1, 1.4, 1), 2.2)
			_solid(g, Vector3(1.4, 6.5, 1.4), Vector3(0, 3.25, 0))
			_light(g, pal.glow, Vector3(0, 3.0, 1.5), 16.0)
		"giant":
			_mushroom(g, pal, rng, {"height": 1.0}, 1.7)
			_light(g, pal.small, Vector3(0, 2.0, 2.0), 16.0)


## After every building is up: bridges between decks of similar height, glow
## mushrooms, clutter, the palisade, the goblins and the chest.
static func _finish(level: SurfEndless, piece: Node3D, town: Node3D, pal: Dictionary, seed: int, k: Dictionary,
		area: Vector2, c: Vector3, crowd: int, tops: Array, chest: bool) -> void:
	if not is_instance_valid(town):
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var hw := area.x * 0.5
	var front := 4.0
	var back := area.y
	var decks: Array = tops.filter(func(n: Node3D) -> bool: return is_instance_valid(n))
	# Bridges.
	for i in decks.size():
		for j in range(i + 1, decks.size()):
			var a: Node3D = decks[i]
			var b: Node3D = decks[j]
			var ta: float = a.get_meta("top")
			var tb: float = b.get_meta("top")
			var dist := Vector2(a.position.x - b.position.x, a.position.z - b.position.z).length()
			if dist > 12.0 or absf(ta - tb) > 2.2 or rng.randf() > 0.35 + float(k.height) * 0.4:
				continue
			var span := dist - 2.5
			if span < 2.0:
				continue
			var mid := (a.position + b.position) * 0.5
			var br := Node3D.new()
			br.position = Vector3(mid.x, 0.0, mid.z)
			br.rotation.y = atan2(b.position.x - a.position.x, b.position.z - a.position.z)
			town.add_child(br)
			_deck(br, pal, rng, Vector2(1.4, span + 1.6), (ta + tb) * 0.5 - 0.1)
	# Glowing mushroom clusters and clutter.
	var shrooms := roundi(float(k.shroom) * area.x * area.y / 120.0)
	for i in shrooms:
		var p := Vector3(rng.randf_range(-hw + 1.0, hw - 1.0), 0.0, rng.randf_range(front, back))
		for j in 2 + rng.randi() % 4:
			var q := p + Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-1.2, 1.2))
			var h := 0.25 + rng.randf() * 0.6
			_cyl(town, 0.05, 0.07, h, 5, pal.stalk, q + Vector3(0, h * 0.5, 0), Vector3.ZERO)
			_dome(town, 0.22 + rng.randf() * 0.18, 0.2, pal.small, q + Vector3(0, h, 0), 1.6)
	var blocked: Array = []
	for n in town.get_children():
		if n.has_meta("kind"):
			blocked.append(n)
	for i in roundi(float(k.clutter) * area.x * area.y / 140.0):
		var p := Vector3(rng.randf_range(-hw + 2.0, hw - 2.0), 0.0, rng.randf_range(front, back))
		if p.distance_to(c) < 4.0 or blocked.any(func(n: Node3D) -> bool: return n.position.distance_to(p) < RADIUS[n.get_meta("kind")] + 1.0):
			continue
		_clutter(town, pal, rng, p)
	# Palisade: the wall knob is how much of the sides and back it covers.
	# Never the front, where you drop in; a gate gap at the back centre.
	if float(k.wall) > 0.15:
		_palisade(town, pal, rng, area, float(k.wall))
	# Goblins: round the centre, on decks, scattered.
	for i in crowd:
		var p := Vector3.ZERO
		if i < 3:
			var a := rng.randf() * TAU
			p = c + Vector3(cos(a), 0.0, sin(a)) * rng.randf_range(3.5, 5.0)
		elif not decks.is_empty() and rng.randf() < 0.45:
			var d: Node3D = decks[rng.randi() % decks.size()]
			p = d.position + Vector3(rng.randf_range(-0.8, 0.8), float(d.get_meta("top")), rng.randf_range(-0.8, 0.8))
		else:
			for t in 10:
				p = Vector3(rng.randf_range(-hw + 2.0, hw - 2.0), 0.0, rng.randf_range(front + 4.0, back))
				if not blocked.any(func(n: Node3D) -> bool: return n.position.distance_to(p) < RADIUS[n.get_meta("kind")] + 0.8):
					break
		var goblin := level._goblin(rng)
		goblin.fire_interval *= rng.randf_range(2.0, 3.2)
		goblin.position = town.position + p
		piece.add_child(goblin)
	# The chest: the highest deck, or tucked out back.
	if chest:
		var best: Node3D = null
		for d: Node3D in decks:
			if best == null or float(d.get_meta("top")) > float(best.get_meta("top")):
				best = d
		if best != null and rng.randf() < 0.6:
			level._chest(piece, town.position + best.position + Vector3(0, float(best.get_meta("top")), 0))
			(piece.get_child(-1) as Chest).magnet_range = 8.0
		else:
			level._chest(piece, town.position + Vector3(rng.randf_range(-hw + 2.0, hw - 2.0), 0.0, back - 1.5))


static func _palisade(town: Node3D, pal: Dictionary, rng: RandomNumberGenerator, area: Vector2, cover: float) -> void:
	var hw := area.x * 0.5
	var spots: Array = []
	var z := 2.0
	while z <= area.y:
		spots.append(Vector3(-hw, 0, z))
		spots.append(Vector3(hw, 0, z))
		z += 0.75
	var x := -hw
	while x <= hw:
		if absf(x) > 3.5:
			spots.append(Vector3(x, 0, area.y + 0.5))
		x += 0.75
	var keep := cover
	for p: Vector3 in spots:
		# Cover runs from the back corners forward, so a half wall is the back half.
		if p.z < area.y * (1.0 - keep):
			continue
		var h := rng.randf_range(3.0, 4.2)
		_cyl(town, 0.3, 0.33, h, 6, pal.plank2, p + Vector3(0, h * 0.5, 0),
			Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.06, 0.06)))
		_cyl(town, 0.0, 0.31, 0.7, 6, pal.plank, p + Vector3(0, h + 0.35, 0), Vector3.ZERO)
	# Solid: one slab per side and two at the back, either side of the gate.
	var len := area.y * keep
	for sd in [-1.0, 1.0]:
		_solid(town, Vector3(0.7, 3.5, len), Vector3(sd * hw, 1.75, area.y - len * 0.5))
		_solid(town, Vector3(hw - 3.5, 3.5, 0.7), Vector3(sd * (hw + 3.5) * 0.5, 1.75, area.y + 0.5))
	for sd in [-1.0, 1.0]:
		_cyl(town, 0.45, 0.5, 6.0, 6, pal.dark, Vector3(sd * 3.6, 3.0, area.y + 0.5), Vector3.ZERO)
		_ico(town, 0.3, pal.glow, Vector3(sd * 3.6, 6.3, area.y + 0.5), Vector3(1, 1.5, 1), 2.2)


static func _clutter(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator, p: Vector3) -> void:
	match rng.randi() % 4:
		0:
			for i in 3:
				var top := i == 2
				_box(g, Vector3.ONE * 0.85, pal.plank2, p + Vector3(0.4 if top else i * 0.9, 1.27 if top else 0.42, 0),
					Vector3(0, rng.randf_range(-0.4, 0.4), 0))
		1:
			for i in 7:
				_ico(g, 0.16 + rng.randf() * 0.1, pal.bone, p + Vector3(rng.randf_range(-0.6, 0.6), 0.15, rng.randf_range(-0.6, 0.6)),
					Vector3(2.0 + rng.randf(), 0.5, 0.6))
			_ico(g, 0.3, pal.bone, p + Vector3(0, 0.55, 0), Vector3(1, 1.1, 1))
		2:
			for sd in [-1.0, 1.0]:
				_cyl(g, 0.05, 0.06, 2.2, 5, pal.dark, p + Vector3(sd * 1.2, 1.1, 0), Vector3.ZERO)
			_cyl(g, 0.03, 0.03, 2.4, 4, pal.dark, p + Vector3(0, 2.1, 0), Vector3(0, 0, PI * 0.5))
			for i in 3:
				_box(g, Vector3(0.5, 0.8, 0.04), pal.hide if i % 2 else pal.hide2, p + Vector3(-0.7 + i * 0.7, 1.6, 0),
					Vector3(rng.randf_range(-0.1, 0.1), 0, rng.randf_range(-0.1, 0.1)))
		_:
			for i in 5:
				_cyl(g, 0.11, 0.13, 1.2, 5, pal.plank2, p + Vector3(-1.2 + i * 0.6, 0.6, 0),
					Vector3(rng.randf_range(-0.15, 0.15), 0, rng.randf_range(-0.15, 0.15)))
				_cyl(g, 0.0, 0.12, 0.45, 5, pal.bone, p + Vector3(-1.2 + i * 0.6, 1.42, 0), Vector3.ZERO)


# ---------------------------------------------------------------- pieces

static func _deck(g: Node3D, pal: Dictionary, rng: RandomNumberGenerator, size: Vector2, y: float) -> void:
	_solid(g, Vector3(size.x, 0.3, size.y), Vector3(0, y - 0.05, 0))
	var n := maxi(3, roundi(size.x / 0.55))
	for i in n:
		_box(g, Vector3(size.x / n - 0.04, 0.22, size.y + rng.randf_range(-0.25, 0.25)), pal.plank if i % 3 else pal.plank2,
			Vector3(-size.x * 0.5 + (i + 0.5) * size.x / n, y, rng.randf_range(-0.1, 0.1)))


static func _ladder(g: Node3D, pal: Dictionary, at: Vector3, h: float, ry: float) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation = Vector3(-0.22, ry, 0)
	g.add_child(n)
	for sd in [-1.0, 1.0]:
		_cyl(n, 0.05, 0.05, h, 4, pal.plank2, Vector3(sd * 0.32, h * 0.5, 0), Vector3.ZERO)
	var y := 0.4
	while y < h:
		_cyl(n, 0.035, 0.035, 0.7, 4, pal.plank2, Vector3(0, y, 0), Vector3(0, 0, PI * 0.5))
		y += 0.45


static func _lantern(g: Node3D, pal: Dictionary, at: Vector3, lit: bool) -> void:
	_ico(g, 0.16, pal.lamp, at, Vector3.ONE, 2.2)
	if lit:
		_light(g, pal.lamp, at, 9.0)


static func _light(g: Node3D, c: Color, at: Vector3, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = 3.0
	l.omni_range = reach
	l.position = at
	g.add_child(l)


static func _solid(g: Node3D, size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	g.add_child(body)


static func _convex(g: Node3D, pts: PackedVector3Array) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	cs.shape = shape
	body.add_child(cs)
	g.add_child(body)


## A low dome's collision: rings of points over an ellipsoid cap.
static func _dome_shape(r: float, h: float) -> ConvexPolygonShape3D:
	var pts := PackedVector3Array()
	for ring in 5:
		var t := ring / 4.0 * PI * 0.5
		for i in 10:
			var a := TAU * i / 10.0
			pts.append(Vector3(cos(a) * cos(t) * r, sin(t) * h, sin(a) * cos(t) * r))
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	return shape


static func _mat(c: Color, glow: float) -> StandardMaterial3D:
	var key := [c, glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 0.95
		if glow > 0.0:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.albedo_color = c * minf(glow, 1.6)
		_mats[key] = m
	return _mats[key]


static func _add(g: Node3D, mesh: Mesh, c: Color, at: Vector3, rot: Vector3, glow: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = _mat(c, glow)
	m.position = at
	m.rotation = rot
	if glow > 0.0:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(m)
	return m


static func _box(g: Node3D, s: Vector3, c: Color, at: Vector3, rot := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = s
	return _add(g, b, c, at, rot, glow)


static func _cyl(g: Node3D, top: float, bottom: float, h: float, sides: int, c: Color, at: Vector3, rot: Vector3,
		glow := 0.0) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return _add(g, m, c, at, rot, glow)


static func _ico(g: Node3D, r: float, c: Color, at: Vector3, s: Vector3, glow := 0.0) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 6
	m.rings = 3
	var inst := _add(g, m, c, at, Vector3.ZERO, glow)
	inst.scale = s
	return inst


## A half-ellipsoid, flat side down: radius `r`, height `h`.
static func _dome(g: Node3D, r: float, h: float, c: Color, at: Vector3, glow := 0.0) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 1.0
	m.is_hemisphere = true
	m.radial_segments = 12
	m.rings = 4
	var inst := _add(g, m, c, at, Vector3.ZERO, glow)
	inst.scale = Vector3(r, h, r)
	return inst
