extends CanvasLayer
class_name LevelUp

## The XP bar, and the pick-one-of-three screen on every level-up.
##
## Waits while the menu or a chest roll has the screen, then pauses the game
## and offers three cards from the player's Arsenal. Keys 1-3 or a click.

var _player: SurfPlayer
var _rng := RandomNumberGenerator.new()
var _offers: Array[Dictionary] = []

var _bar: ProgressBar
var _level_label: Label
var _weapons_label: Label
var _weapon_icons: HBoxContainer
var _overlay: Control
var _cards: HBoxContainer
var _streak_label: Label
var _announce_label: Label
## The last callout, for tests.
var last_announcement := ""
var _streak := 0
var _streak_time := 0.0
## Seconds without a kill before the streak ends.
const STREAK_WINDOW := 2.5


func _ready() -> void:
	add_to_group("announcer")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 8
	_rng.randomize()
	_build()


func set_player(player: SurfPlayer) -> void:
	_player = player
	player.arsenal().changed.connect(_refresh)
	player.flow().scored.connect(func(_points: int) -> void: _on_kill())
	_refresh()


func is_open() -> bool:
	return _overlay.visible


func _on_kill() -> void:
	_streak += 1
	_streak_time = STREAK_WINDOW
	if _streak < 3:
		return
	_streak_label.text = "%d\nSTREAK" % _streak
	_streak_label.visible = true
	_streak_label.pivot_offset = _streak_label.size * 0.5
	var pop := 1.0 + minf(_streak / 40.0, 0.6)
	_streak_label.scale = Vector2.ONE * pop * 1.35
	var tw := _streak_label.create_tween()
	tw.tween_property(_streak_label, "scale", Vector2.ONE * pop, 0.12)
	# Hotter colour the longer it runs.
	_streak_label.add_theme_color_override("font_color",
		Color(1, 1, 1).lerp(Color(1.0, 0.35, 0.1), minf(_streak / 30.0, 1.0)))


## A big callout across the upper screen: speed milestones, NEW RECORD.
func announce(text: String, colour := Color.WHITE) -> void:
	last_announcement = text
	_announce_label.text = text
	_announce_label.add_theme_color_override("font_color", colour)
	_announce_label.visible = true
	_announce_label.modulate.a = 1.0
	_announce_label.pivot_offset = _announce_label.size * 0.5
	_announce_label.scale = Vector2.ONE * 1.6
	var tw := _announce_label.create_tween()
	tw.tween_property(_announce_label, "scale", Vector2.ONE, 0.15)
	tw.tween_interval(1.1)
	tw.tween_property(_announce_label, "modulate:a", 0.0, 0.5)


func _process(delta: float) -> void:
	# Opening and closing the Esc menu mid-pick unpauses the tree; the cards
	# are still up, so hold the pause.
	if is_open() and not get_tree().paused:
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _streak > 0 and not get_tree().paused:
		_streak_time -= delta
		if _streak_time <= 0.0:
			_streak = 0
			_streak_label.visible = false
	if _player == null or is_open():
		return
	var arsenal := _player.arsenal()
	if arsenal.pending <= 0 or _busy():
		return
	_offers = arsenal.offers(_rng)
	if _offers.is_empty():
		arsenal.pending = 0
		return
	# Headless tests wait on physics frames, which a paused tree never sends:
	# take the first card without the show.
	if DisplayServer.get_name() == "headless":
		arsenal.take(_offers[0])
		return
	_show()


func _busy() -> bool:
	var menu := get_parent().get_node_or_null("Menu") as CanvasLayer
	if menu != null and menu.visible:
		return true
	var loot := get_tree().get_first_node_in_group("loot_roll")
	return loot != null and loot.is_rolling()


func _show() -> void:
	for c in _cards.get_children():
		c.queue_free()
	for i in _offers.size():
		_cards.add_child(_card(i, _offers[i]))
	_overlay.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.play(self, "kill", 0.0, 1.5)


func _pick(i: int) -> void:
	if not is_open() or i >= _offers.size():
		return
	_player.arsenal().take(_offers[i])
	_overlay.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if not is_open() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: Key = (event as InputEventKey).physical_keycode
	if k >= KEY_1 and k <= KEY_4:
		get_viewport().set_input_as_handled()
		_pick(k - KEY_1)


func _refresh() -> void:
	var a := _player.arsenal()
	_bar.max_value = a.xp_needed()
	_bar.value = a.xp
	_level_label.text = "LV %d" % a.level
	var parts: PackedStringArray = []
	var course: Node = _player.course
	if course != null and course.has_method("speed_cap"):
		var cap: float = course.speed_cap(a.level)
		if cap < INF:
			parts.append("top speed %d u/s" % roundi(cap * 39.37))
	_weapons_label.text = "   ".join(parts)
	for c in _weapon_icons.get_children():
		c.queue_free()
	for id: String in a.levels:
		var slot := HBoxContainer.new()
		slot.add_theme_constant_override("separation", 2)
		slot.add_child(Icons.rect(id, 32))
		var lv := Label.new()
		lv.text = str(a.levels[id])
		lv.add_theme_font_size_override("font_size", 15)
		lv.add_theme_constant_override("outline_size", 5)
		lv.add_theme_color_override("font_outline_color", Color.BLACK)
		slot.add_child(lv)
		_weapon_icons.add_child(slot)


func _build() -> void:
	var top := VBoxContainer.new()
	top.set_anchors_preset(Control.PRESET_CENTER_TOP)
	# Below the HUD timer row.
	top.position = Vector2(-260, 112)
	top.custom_minimum_size = Vector2(520, 0)
	add_child(top)
	var row := HBoxContainer.new()
	top.add_child(row)
	_level_label = Label.new()
	_level_label.add_theme_font_size_override("font_size", 18)
	_level_label.custom_minimum_size = Vector2(60, 0)
	row.add_child(_level_label)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(450, 14)
	_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.35, 0.75, 1.0)
	_bar.add_theme_stylebox_override("fill", fill)
	row.add_child(_bar)
	_weapons_label = Label.new()
	_weapons_label.add_theme_font_size_override("font_size", 13)
	_weapons_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_weapons_label.modulate = Color(1, 1, 1, 0.75)
	top.add_child(_weapons_label)
	_weapon_icons = HBoxContainer.new()
	_weapon_icons.alignment = BoxContainer.ALIGNMENT_CENTER
	_weapon_icons.add_theme_constant_override("separation", 10)
	top.add_child(_weapon_icons)

	_streak_label = Label.new()
	_streak_label.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_streak_label.position = Vector2(-260, -60)
	_streak_label.custom_minimum_size = Vector2(200, 0)
	_streak_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_streak_label.add_theme_font_size_override("font_size", 44)
	_streak_label.add_theme_constant_override("outline_size", 8)
	_streak_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_streak_label.visible = false
	add_child(_streak_label)

	_announce_label = Label.new()
	_announce_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_announce_label.position = Vector2(-400, 120)
	_announce_label.custom_minimum_size = Vector2(800, 0)
	_announce_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_announce_label.add_theme_font_size_override("font_size", 56)
	_announce_label.add_theme_constant_override("outline_size", 10)
	_announce_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_announce_label.visible = false
	add_child(_announce_label)

	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.visible = false
	add_child(_overlay)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)
	var centre := CenterContainer.new()
	centre.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(centre)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 18)
	centre.add_child(box)
	var title := Label.new()
	title.text = "LEVEL UP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	box.add_child(title)
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 16)
	box.add_child(_cards)


func _card(i: int, offer: Dictionary) -> Control:
	var b := Button.new()
	b.custom_minimum_size = Vector2(230, 190)
	b.pressed.connect(_pick.bind(i))
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.14, 0.95)
	style.border_color = offer.color
	style.set_border_width_all(3)
	style.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", style)
	var hover := style.duplicate()
	hover.bg_color = Color(0.18, 0.18, 0.24, 0.98)
	b.add_theme_stylebox_override("hover", hover)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 14
	v.offset_right = -14
	v.offset_top = 12
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 10)
	head.add_child(Icons.rect(offer.id, 48))
	var key := Label.new()
	key.text = "[%d]\n%s" % [i + 1, offer.tier]
	key.add_theme_font_size_override("font_size", 13)
	key.add_theme_color_override("font_color", offer.color)
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(key)
	v.add_child(head)
	for line in [[offer.name, 22, Color.WHITE], [offer.desc, 15, Color(0.85, 0.85, 0.9)]]:
		var l := Label.new()
		l.text = line[0]
		l.add_theme_font_size_override("font_size", line[1])
		l.add_theme_color_override("font_color", line[2])
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(l)
	return b
