extends CanvasLayer
class_name LootRoll

## The chest roll, plus the row of items you hold.
##
## A chest calls open_chest(). The game pauses, a reel of item cards spins and
## slows, then the band behind the marker charges up through the rarity tiers
## to the one you won and bursts. The prize is decided before the reel moves;
## the reel is only theatre, so skipping it never changes what you get.

const CARD_W := 180.0
const CARD_GAP := 12.0
const CARDS := 40
const WIN_INDEX := 34
const SPIN_TIME := 3.2
const CHARGE_STEP := 0.28
const AUTO_CLOSE := 2.6

var _rng := RandomNumberGenerator.new()
## Tests set this to drive the full roll while headless.
var show_in_headless := false
## The last item won, for tests and the HUD.
var last_prize := ""
var _player: Node

var _overlay: Control
var _band: ColorRect
var _flash: ColorRect
var _strip: HBoxContainer
var _title: Label
var _result: VBoxContainer
var _result_tier: Label
var _result_name: Label
var _result_desc: Label
var _hint: Label
var _bar: HBoxContainer

## "idle", "spin", "charge", "reveal"
var _state := "idle"
var _prize := ""
var _t := 0.0
var _start_x := 0.0
var _end_x := 0.0
var _last_card := -1
var _tier_shown := -1
var _shake := 0.0
var _cards: Array[Control] = []


func _ready() -> void:
	add_to_group("loot_roll")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 9
	_rng.randomize()
	_build()
	_overlay.visible = false


## Wire to a player's inventory so the item row follows it.
func set_player(player: Node) -> void:
	_player = player
	var inv: Inventory = player.get_node("Inventory")
	inv.changed.connect(_refresh_bar)
	_refresh_bar()


func is_rolling() -> bool:
	return _state != "idle"


func open_chest(luck: float = 0.0) -> void:
	if _state != "idle":
		# Two chests at once: just hand over the second without a show.
		if _player != null:
			_player.get_node("Inventory").add(Items.roll(_rng, luck))
		return
	_prize = Items.roll(_rng, luck)
	last_prize = _prize
	# Headless tests wait on physics frames, which a paused tree never sends:
	# hand the item over without the show.
	if DisplayServer.get_name() == "headless" and not show_in_headless:
		if _player != null:
			_player.get_node("Inventory").add(_prize)
		return
	_fill_reel()
	_overlay.visible = true
	_result.visible = false
	_title.text = "TREASURE!"
	_hint.text = "click to skip"
	_band.color = Color(1, 1, 1, 0.08)
	_flash.color.a = 0.0
	_t = 0.0
	_last_card = -1
	_tier_shown = -1
	_state = "spin"
	get_tree().paused = true


func _fill_reel() -> void:
	for c in _strip.get_children():
		c.queue_free()
	_cards.clear()
	for i in CARDS:
		var id := _prize if i == WIN_INDEX else Items.roll(_rng, 0.2)
		# Tease: a legendary just either side of the winner.
		if (i == WIN_INDEX - 1 or i == WIN_INDEX + 1) and _rng.randf() < 0.5:
			var legends := Items.of_rarity("legendary")
			id = legends[_rng.randi() % legends.size()]
		var card := _card(id)
		_strip.add_child(card)
		_cards.append(card)
	var centre := _overlay.get_viewport_rect().size.x * 0.5
	var step := CARD_W + CARD_GAP
	_start_x = centre - (2 * step + CARD_W * 0.5)
	# Land somewhere inside the winning card, not dead centre: a near miss
	# either way is what makes it feel like it could have gone differently.
	_end_x = centre - (WIN_INDEX * step + CARD_W * 0.5) + _rng.randf_range(-CARD_W * 0.38, CARD_W * 0.38)
	_strip.position.x = _start_x


func _process(delta: float) -> void:
	if _state == "idle":
		return
	# Keep the world frozen even if the Esc menu closes over us.
	get_tree().paused = true
	_shake = maxf(_shake - delta * 3.0, 0.0)
	_overlay.position = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 14.0 * _shake
	_flash.color.a = maxf(_flash.color.a - delta * 2.5, 0.0)

	match _state:
		"spin":
			_t += delta
			var p := clampf(_t / SPIN_TIME, 0.0, 1.0)
			var eased := 1.0 - pow(1.0 - p, 4.0)
			_strip.position.x = lerpf(_start_x, _end_x, eased)
			_tick_card()
			if p >= 1.0:
				_state = "charge"
				_t = 0.0
		"charge":
			_t += delta
			var tier := Items.ORDER.find(Items.ITEMS[_prize].rarity)
			var step := mini(int(_t / CHARGE_STEP), tier)
			if step != _tier_shown:
				_tier_shown = step
				var c: Color = Items.RARITIES[Items.ORDER[step]].color
				_band.color = Color(c, 0.25 + 0.15 * step)
				_title.text = Items.RARITIES[Items.ORDER[step]].label + "..."
				_title.add_theme_color_override("font_color", c)
				Sfx.play(self, "hit", -8.0 + 2.0 * step, 1.0 + 0.25 * step)
				_pulse(_cards[WIN_INDEX], 1.06 + 0.04 * step)
			if _t >= CHARGE_STEP * (tier + 1):
				_reveal()
		"reveal":
			_t += delta
			if _t >= AUTO_CLOSE:
				_close()


## Tick as each card crosses the marker, and tint the band to it.
func _tick_card() -> void:
	var centre := _overlay.get_viewport_rect().size.x * 0.5
	var step := CARD_W + CARD_GAP
	var idx := clampi(int((centre - _strip.position.x) / step), 0, CARDS - 1)
	if idx == _last_card:
		return
	_last_card = idx
	var id: String = _cards[idx].get_meta("item")
	_band.color = Color(Items.color(id), 0.14)
	Sfx.play(self, "drip", -10.0, 1.6 + 0.4 * _rng.randf())


func _reveal() -> void:
	_state = "reveal"
	_t = 0.0
	var rarity: String = Items.ITEMS[_prize].rarity
	var c: Color = Items.RARITIES[rarity].color
	if _player != null:
		_player.get_node("Inventory").add(_prize)
	var stack := 1
	if _player != null:
		stack = _player.get_node("Inventory").count(_prize)
	_title.text = ""
	_result.visible = true
	_result_tier.text = Items.RARITIES[rarity].label
	_result_tier.add_theme_color_override("font_color", c)
	_result_name.text = Items.ITEMS[_prize].name + ("   x%d" % stack if stack > 1 else "")
	_result_desc.text = Items.ITEMS[_prize].desc
	_hint.text = "click to continue"
	_band.color = Color(c, 0.55)
	_flash.color = Color(c, 0.7 if rarity == "legendary" else 0.4)
	_pulse(_cards[WIN_INDEX], 1.18)
	Sfx.play(self, "kill", 0.0, 1.3)
	if rarity == "legendary":
		_shake = 1.0
		Sfx.play(self, "thunder", -4.0, 1.2)
	elif rarity == "epic":
		_shake = 0.45


func _close() -> void:
	_state = "idle"
	_overlay.visible = false
	_overlay.position = Vector2.ZERO
	var menu := get_parent().get_node_or_null("Menu") if get_parent() != null else null
	if menu == null or not menu.visible:
		get_tree().paused = false


func _input(event: InputEvent) -> void:
	if _state == "idle":
		return
	var pressed: bool = (event is InputEventMouseButton and event.pressed) \
		or event.is_action_pressed("jump") or event.is_action_pressed("interact")
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if _state == "spin":
		_t = SPIN_TIME
	elif _state == "reveal" and _t > 0.3:
		_close()


func _pulse(card: Control, to: float) -> void:
	card.pivot_offset = card.size * 0.5
	var tw := create_tween()
	tw.tween_property(card, "scale", Vector2.ONE * to, 0.08)
	tw.tween_property(card, "scale", Vector2.ONE * (1.0 + (to - 1.0) * 0.5), 0.12)


func _build() -> void:
	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.add_child(dim)

	_band = ColorRect.new()
	_band.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	_band.anchor_top = 0.5
	_band.anchor_bottom = 0.5
	_band.offset_top = -120
	_band.offset_bottom = 120
	_overlay.add_child(_band)

	var clip := Control.new()
	clip.clip_contents = true
	clip.set_anchors_preset(Control.PRESET_HCENTER_WIDE)
	clip.anchor_top = 0.5
	clip.anchor_bottom = 0.5
	clip.offset_top = -95
	clip.offset_bottom = 95
	_overlay.add_child(clip)
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override("separation", int(CARD_GAP))
	_strip.position.y = 10
	clip.add_child(_strip)

	# Marker: a bright line top and bottom at screen centre.
	for top: bool in [true, false]:
		var mark := ColorRect.new()
		mark.color = Color(1, 1, 1, 0.95)
		mark.anchor_left = 0.5
		mark.anchor_right = 0.5
		mark.anchor_top = 0.5
		mark.anchor_bottom = 0.5
		mark.offset_left = -3
		mark.offset_right = 3
		mark.offset_top = -128 if top else 98
		mark.offset_bottom = -98 if top else 128
		_overlay.add_child(mark)

	_title = _label(46)
	_title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_title.anchor_top = 0.5
	_title.anchor_bottom = 0.5
	_title.offset_top = -210
	_title.offset_bottom = -150
	_title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_overlay.add_child(_title)

	_result = VBoxContainer.new()
	_result.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_result.anchor_top = 0.5
	_result.anchor_bottom = 0.5
	_result.offset_top = 140
	_result.offset_bottom = 300
	_result.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result.alignment = BoxContainer.ALIGNMENT_BEGIN
	_overlay.add_child(_result)
	_result_tier = _label(30)
	_result_name = _label(44)
	_result_desc = _label(22)
	for l in [_result_tier, _result_name, _result_desc]:
		_result.add_child(l)

	_hint = _label(16)
	_hint.modulate.a = 0.6
	_hint.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hint.anchor_top = 0.5
	_hint.anchor_bottom = 0.5
	_hint.offset_top = 300
	_hint.offset_bottom = 330
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_overlay.add_child(_hint)

	_flash = ColorRect.new()
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	_overlay.add_child(_flash)

	# Held items: a row at the bottom left, always on.
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 6)
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_bar.offset_left = 20
	_bar.offset_top = -64
	_bar.offset_bottom = -24
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_bar)


func _card(id: String) -> Control:
	var c: Color = Items.color(id)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(CARD_W, 170)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.09, 0.12, 0.97)
	style.border_color = c
	style.set_border_width_all(4)
	style.set_corner_radius_all(10)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 12
	panel.add_theme_stylebox_override("panel", style)
	panel.set_meta("item", id)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(Icons.rect(id, 56))
	var tier := _label(13)
	tier.text = Items.RARITIES[Items.ITEMS[id].rarity].label
	tier.add_theme_color_override("font_color", c)
	box.add_child(tier)
	var name_label := _label(21)
	name_label.text = Items.ITEMS[id].name
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(name_label)
	var desc := _label(14)
	desc.text = Items.ITEMS[id].desc
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD
	desc.modulate.a = 0.75
	box.add_child(desc)
	return panel


func _refresh_bar() -> void:
	for c in _bar.get_children():
		c.queue_free()
	if _player == null:
		return
	var inv: Inventory = _player.get_node("Inventory")
	for id in inv.order:
		var chip := PanelContainer.new()
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.05, 0.05, 0.08, 0.75)
		style.border_color = Items.color(id)
		style.set_border_width_all(2)
		style.set_corner_radius_all(6)
		style.content_margin_left = 8
		style.content_margin_right = 8
		style.content_margin_top = 4
		style.content_margin_bottom = 4
		chip.add_theme_stylebox_override("panel", style)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		row.add_child(Icons.rect(id, 28))
		var l := Label.new()
		var n := inv.count(id)
		l.text = "x%d" % n if n > 1 else ""
		l.add_theme_color_override("font_color", Items.color(id))
		l.add_theme_font_size_override("font_size", 15)
		row.add_child(l)
		chip.add_child(row)
		chip.tooltip_text = Items.ITEMS[id].name
		_bar.add_child(chip)


func _label(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l
