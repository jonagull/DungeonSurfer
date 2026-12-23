extends CanvasLayer
class_name Shop

signal closed

## Grimwald's shop, opened by talking to him in the Lobby. Spends the gold you
## banked from runs (player/profile.gd) on permanent upgrades and relics, and
## sets the relic loadout you carry into Endless. E or Esc closes it.

var _body: VBoxContainer
var _gold: Label
var _line: Label
var lines: PackedStringArray = []


func _ready() -> void:
	add_to_group("shop")
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 11
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.02, 0.02, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	panel.theme = UiTheme.make()
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.custom_minimum_size = Vector2(980, 0)
	panel.add_child(col)

	var head := HBoxContainer.new()
	col.add_child(head)
	var title := Label.new()
	title.text = "Grimwald's Wares"
	title.add_theme_font_override("font", UiTheme.title_font())
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", UiTheme.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_gold = Label.new()
	_gold.add_theme_font_size_override("font_size", 28)
	_gold.add_theme_color_override("font_color", UiTheme.GOLD)
	head.add_child(_gold)
	_line = Label.new()
	_line.modulate.a = 0.65
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_line)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 12)
	col.add_child(_body)

	var foot := Label.new()
	foot.text = "E or Esc to leave.  Gold is banked when a run ends."
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.modulate.a = 0.5
	foot.add_theme_font_size_override("font_size", 13)
	col.add_child(foot)


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("interact")):
		get_viewport().set_input_as_handled()
		close()


func open() -> void:
	visible = true
	if not lines.is_empty():
		_line.text = "\"%s\"" % lines[randi() % lines.size()]
	refresh()
	# Headless tests await physics frames, which a paused tree never sends.
	get_tree().paused = DisplayServer.get_name() != "headless"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	closed.emit()


## Rebuilt from the profile after every purchase: simple, and always right.
func refresh() -> void:
	_gold.text = "%d gold" % Profile.gold
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 20)
	_body.add_child(cols)
	var ups := _column(cols, "Upgrades", "Permanent. Every run.")
	for id: String in Profile.UPGRADES:
		_upgrade_row(ups, id)
	ups.add_child(_gap(10))
	ups.add_child(_loadout())
	var rel := _column(cols, "Relics", "Owned for good. Equip up to your slots.")
	for id: String in Profile.RELICS:
		_relic_row(rel, id)


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


func _column(parent: Control, title: String, sub: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	parent.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", UiTheme.title_font())
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", UiTheme.GOLD)
	v.add_child(t)
	var s := Label.new()
	s.text = sub
	s.modulate.a = 0.55
	s.add_theme_font_size_override("font_size", 13)
	v.add_child(s)
	return v


func _row(parent: Control) -> HBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiTheme.style(Color(0.12, 0.09, 0.08), Color(0.25, 0.2, 0.15), 8))
	parent.add_child(card)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	card.add_child(h)
	return h


func _text(parent: Control, name: String, desc: String) -> void:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	parent.add_child(v)
	var n := Label.new()
	n.text = name
	n.add_theme_font_size_override("font_size", 17)
	v.add_child(n)
	var d := Label.new()
	d.text = desc
	d.modulate.a = 0.6
	d.add_theme_font_size_override("font_size", 13)
	v.add_child(d)


func _button(parent: Control, text: String, enabled: bool, on_press: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(130, 0)
	b.disabled = not enabled
	b.pressed.connect(func() -> void:
		on_press.call()
		Sfx.play(self, "coin", -4.0)
		refresh())
	parent.add_child(b)
	return b


func _upgrade_row(parent: Control, id: String) -> void:
	var up: Dictionary = Profile.UPGRADES[id]
	var h := _row(parent)
	var ranks: int = up.cost.size()
	var pips := "■".repeat(Profile.rank(id)) + "□".repeat(ranks - Profile.rank(id))
	_text(h, "%s   %s" % [up.name, pips], up.desc)
	var cost := Profile.next_cost(id)
	if cost < 0:
		_button(h, "Maxed", false, func() -> void: pass)
	else:
		_button(h, "Buy  %d" % cost, Profile.gold >= cost, func() -> void: Profile.buy_upgrade(id))


func _relic_row(parent: Control, id: String) -> void:
	var it: Dictionary = Items.ITEMS[id]
	var h := _row(parent)
	h.add_child(Icons.rect(id, 36))
	_text(h, it.name, it.desc)
	if Profile.relics.has(id):
		var on := Profile.loadout.has(id)
		var b := _button(h, "Equipped" if on else "Equip",
			on or Profile.loadout.size() < Profile.slots(), func() -> void: Profile.toggle_equip(id))
		if on:
			b.add_theme_stylebox_override("normal", UiTheme.style(UiTheme.GOLD.darkened(0.55), UiTheme.GOLD))
	elif not Items.unlocked(id):
		_button(h, "%d kills" % int(Items.UNLOCKS[id]), false, func() -> void: pass)
	else:
		var cost: int = Profile.RELICS[id]
		_button(h, "Buy  %d" % cost, Profile.gold >= cost, func() -> void: Profile.buy_relic(id))


## The relics you will carry into the next run, one box per slot.
func _loadout() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	var t := Label.new()
	t.text = "Loadout   %d / %d" % [Profile.loadout.size(), Profile.slots()]
	t.add_theme_font_override("font", UiTheme.title_font())
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", UiTheme.GOLD)
	v.add_child(t)
	var row := GridContainer.new()
	row.columns = 2
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	v.add_child(row)
	for i in Profile.slots():
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(205, 52)
		var filled := i < Profile.loadout.size()
		slot.add_theme_stylebox_override("panel", UiTheme.style(Color(0.12, 0.09, 0.08),
			UiTheme.GOLD.darkened(0.2) if filled else Color(0.25, 0.2, 0.15), 8))
		row.add_child(slot)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		slot.add_child(h)
		if filled:
			var id: String = Profile.loadout[i]
			h.add_child(Icons.rect(id, 36))
			var n := Label.new()
			n.text = Items.ITEMS[id].name
			h.add_child(n)
		else:
			var n := Label.new()
			n.text = "empty slot"
			n.modulate.a = 0.4
			h.add_child(n)
	return v
