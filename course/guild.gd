class_name Guild
## The Speedrunners' Guild: the Endless courtyard dressed as the guild's yard.
## Grimwald's stall faces the Hall of Runs board, guild runners stand about to
## talk to, banners hang on the walls. Castle-local coordinates: the yard runs
## x = px +-10, z = -48..0, you spawn at z = -6 facing the gate (+Z).

const VENDOR := preload("res://blocks/vendor.tscn")
const FONT := preload("res://art/fonts/GrenzeGotisch.ttf")
const GUILD_RED := Color(0.55, 0.1, 0.12)
const GUILD_GOLD := Color(0.95, 0.75, 0.35)

const RUNNERS := [
	{"name": "Pip the Quick", "at": Vector3(-6.5, 0, -27), "yaw": 1.2,
		"robe": Color(0.75, 0.22, 0.12), "hat": Color(0.95, 0.6, 0.15), "lines": [
		"Oh, a new one. I hold the guild record. Second place is also me, from before I got good.",
		"Never touch the ground if you can help it. The ground is where speed goes to die.",
		"Kill while you surf. Stop to fight and the dungeon catches up with you.",
		"Gold is worth more the faster you are going when you grab it. I'm very rich."]},
	{"name": "Sister Vell, Keeper of Records", "at": Vector3(7.0, 0, -28.5), "yaw": -1.9,
		"robe": Color(0.85, 0.85, 0.8), "hat": Color(0.25, 0.25, 0.3), "lines": [
		"Every descent is written on the Hall of Runs. Every one. Even the short ones. Especially the short ones.",
		"The guild exists for one reason: to go deeper, faster, than anyone before.",
		"Kill enough of what lives down there and the guild unlocks the old relics for you. The count never resets.",
		"Spend what you bring back at Grimwald's stall. Gold does nothing in a grave."]},
	{"name": "Old Marrow", "at": Vector3(-4.0, 0, -41), "yaw": 0.6,
		"robe": Color(0.28, 0.3, 0.22), "hat": Color(0.18, 0.2, 0.14), "lines": [
		"I went down when the keep was young. Forge, then ice, then the crypt. Then the warcamp. Then I stopped counting.",
		"Below the warcamp the walls start to listen. Don't stop to find out what they hear.",
		"The brutes slam the floor. Be in the air when they do.",
		"Shieldbearers only guard their front. Every guildmate learns that once. The lucky ones learn it twice."]},
]


static func build(level: Node, px: float, top: float) -> Node3D:
	var yard := Node3D.new()
	yard.name = "Guild"
	_stall(yard, px, top)
	for r: Dictionary in RUNNERS:
		var v: Vendor = VENDOR.instantiate()
		v.vendor_name = r["name"]
		v.lines = PackedStringArray(r["lines"])
		v.position = Vector3(px, top, 0) + (r["at"] as Vector3)
		v.rotation.y = r["yaw"]
		_dress(v, r["robe"], r["hat"])
		yard.add_child(v)
	# Old Marrow's fire, a log either side.
	yard.add_child(level._brazier(Vector3(px - 1.5, top, -41.0)))
	for side: float in [-1.0, 1.0]:
		var seat := _box(Vector3(3.2, 0.6, 0.7), Color(0.32, 0.2, 0.12))
		seat.position = Vector3(px - 1.5, top + 0.3, -41.0 + side * 2.4)
		yard.add_child(seat)
	# Guild banners: two per side wall, red with a gold chevron.
	for side: float in [-1.0, 1.0]:
		for z: float in [-36.0, -44.0]:
			yard.add_child(_banner(Vector3(px + side * 9.9, top + 13.0, z), -side))
	# The guild's name over the back wall, seen as you turn round.
	var title := Label3D.new()
	title.text = "THE SPEEDRUNNERS' GUILD"
	title.font = FONT
	title.font_size = 150
	title.outline_size = 30
	title.pixel_size = 0.01
	title.modulate = GUILD_GOLD
	title.position = Vector3(px, top + 11.0, -47.8)
	yard.add_child(title)
	var motto := Label3D.new()
	motto.text = "Deeper.  Faster.  Never slower."
	motto.font = FONT
	motto.font_size = 80
	motto.outline_size = 18
	motto.pixel_size = 0.01
	motto.position = Vector3(px, top + 9.0, -47.8)
	yard.add_child(motto)
	return yard


## Grimwald's stall, across the yard from the Hall of Runs: counter, posts,
## a striped awning, a lantern, and Grimwald behind it.
static func _stall(yard: Node3D, px: float, top: float) -> void:
	var x := px - 7.0
	var z := -16.0
	var counter := _box(Vector3(1.4, 1.2, 7.0), Color(0.36, 0.23, 0.14))
	counter.position = Vector3(x, top + 0.6, z)
	yard.add_child(counter)
	var cloth := _box(Vector3(1.5, 0.08, 7.1), GUILD_RED)
	cloth.position = Vector3(x, top + 1.24, z)
	yard.add_child(cloth)
	for dz: float in [-3.4, 3.4]:
		for dx: float in [-0.6, -2.8]:
			var post := _box(Vector3(0.25, 4.2, 0.25), Color(0.3, 0.2, 0.12))
			post.position = Vector3(x + dx, top + 2.1, z + dz)
			yard.add_child(post)
	for i in 5:
		var stripe := _box(Vector3(3.2, 0.12, 1.44), GUILD_RED if i % 2 == 0 else Color(0.9, 0.85, 0.7))
		stripe.position = Vector3(x - 1.7, top + 4.3, z - 2.88 + i * 1.44)
		stripe.rotation.z = -0.25
		yard.add_child(stripe)
	# A few wares on the counter: potions and a chest.
	for i in 3:
		var potion := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 0.22
		s.height = 0.44
		potion.mesh = s
		var m := StandardMaterial3D.new()
		m.albedo_color = [Color(0.8, 0.15, 0.2), Color(0.2, 0.5, 0.9), Color(0.3, 0.85, 0.3)][i]
		m.emission_enabled = true
		m.emission = m.albedo_color
		m.emission_energy_multiplier = 0.6
		potion.material_override = m
		potion.position = Vector3(x + 0.2, top + 1.5, z - 2.4 + i * 0.6)
		yard.add_child(potion)
	var lantern := OmniLight3D.new()
	lantern.light_color = Color(1.0, 0.7, 0.4)
	lantern.light_energy = 2.5
	lantern.omni_range = 9.0
	lantern.position = Vector3(x - 0.5, top + 3.6, z)
	yard.add_child(lantern)
	var plate := Label3D.new()
	plate.text = "Grimwald's Wares"
	plate.font = FONT
	plate.font_size = 90
	plate.outline_size = 20
	plate.pixel_size = 0.01
	plate.modulate = GUILD_GOLD
	plate.position = Vector3(x + 0.1, top + 5.2, z)
	plate.rotation.y = PI * 0.5
	yard.add_child(plate)
	var g: Vendor = VENDOR.instantiate()
	g.vendor_name = "Grimwald, Guild Quartermaster"
	g.shop = true
	g.interact_range = 6.0
	g.lines = PackedStringArray([
		"Gold you carried out. Spend it before the keep takes it back.",
		"Everything here was pried off a runner who went too slow.",
		"Equip your relics, then go. The keep does not wait.",
	])
	g.position = Vector3(x - 1.6, top, z)
	g.rotation.y = PI * 0.5
	yard.add_child(g)


static func _dress(v: Node3D, robe: Color, hat: Color) -> void:
	for part: Array in [["Robe", robe], ["Hat", hat]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = part[1]
		m.roughness = 0.9
		(v.get_node(part[0]) as MeshInstance3D).material_override = m


static func _banner(at: Vector3, facing: float) -> Node3D:
	var b := Node3D.new()
	b.position = at
	var cloth := _box(Vector3(0.1, 6.0, 2.6), GUILD_RED)
	cloth.position = Vector3(facing * 0.06, -3.0, 0)
	b.add_child(cloth)
	for dz: float in [-0.6, 0.6]:
		var chev := _box(Vector3(0.12, 0.35, 1.6), GUILD_GOLD)
		chev.position = Vector3(facing * 0.1, -3.2, dz * 0.9)
		chev.rotation.x = 0.6 * signf(dz)
		b.add_child(chev)
	var rod := _box(Vector3(0.3, 0.3, 3.2), Color(0.25, 0.18, 0.1))
	b.add_child(rod)
	return b


static func _box(size: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	mi.material_override = m
	return mi
