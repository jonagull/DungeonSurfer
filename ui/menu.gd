extends CanvasLayer

## The menu. Opens at launch (so it is also the title screen) and on Esc while
## playing. Opening pauses the tree, so it is the pause menu too.
##
## Built in code rather than a .tscn because the map list comes from the
## course's `levels` array -- a saved scene would go stale every time a level
## was added.

var course: SurfCourse
## main.gd, for switching arcade/story. Untyped so tests can build a menu alone.
var main: Node

var _maps: VBoxContainer
var _settings: VBoxContainer
## Movement tuning, under Settings: property name -> HSlider.
var _tuning: Dictionary = {}
var rain_toggle: CheckButton
var console_key_button: Button

## The player properties the tuning panel edits, live. Edit this table to add
## a slider: [property, label, min, max, step, unit].
## "speed" shows m/s and Source u/s side by side.
const TUNING := [
	["max_velocity", "Top speed (hard cap)", 20.0, 120.0, 1.0, "speed"],
	["soft_speed", "Drag starts at", 10.0, 60.0, 1.0, "speed"],
	["soft_drag", "Drag strength", 0.0, 2.0, 0.05, "/s"],
	["air_accel", "Air accelerate", 10.0, 300.0, 5.0, ""],
	["air_cap", "Air speed cap", 0.2, 2.0, 0.05, "speed"],
	["gravity", "Gravity", 10.0, 30.0, 0.5, "m/s²"],
]


func _ready() -> void:
	# The menu must run while the tree it paused is frozen.
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_build()
	# Headless tests instance main.tscn and await physics frames; a paused
	# tree never delivers one, so the title screen only opens with a window.
	if DisplayServer.get_name() == "headless":
		visible = false
	else:
		open()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if visible:
			close()
		else:
			open()


func open() -> void:
	visible = true
	if _bank != null:
		_bank.text = "%d gold banked  --  spend it with Grimwald in the Lobby" % Profile.gold
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close() -> void:
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _play(index: int) -> void:
	course.build_map(index)
	close()


## Endless, in arcade (score + clock) or story (chill: no score, no clock).
func _play_endless(arcade: bool) -> void:
	course.build_map(course.index_of("Endless"))
	if main != null:
		main.set_arcade(arcade)
	close()


func _build() -> void:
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
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(440, 0)
	panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	_box = box
	_scroll = scroll
	# The panel grows with what is folded open, up to most of the screen;
	# past that it scrolls.
	box.minimum_size_changed.connect(func() -> void:
		scroll.custom_minimum_size.y = minf(box.get_combined_minimum_size().y,
			get_viewport().get_visible_rect().size.y * 0.85))

	var title := Label.new()
	title.text = "Mage Surfers"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", UiTheme.title_font())
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", GOLD)
	box.add_child(title)

	var hint := Label.new()
	hint.text = "Surf down. Kill everything. Never slow down."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate.a = 0.6
	box.add_child(hint)
	_bank = Label.new()
	_bank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bank.add_theme_color_override("font_color", GOLD)
	box.add_child(_bank)
	box.add_child(_gap(6))

	var play := _add_button(box, "PLAY", _play_endless.bind(true))
	play.add_theme_font_size_override("font_size", 30)
	play.custom_minimum_size.y = 64
	play.add_theme_stylebox_override("normal", UiTheme.style(GOLD.darkened(0.55), GOLD))
	play.add_theme_stylebox_override("hover", UiTheme.style(GOLD.darkened(0.35), GOLD.lightened(0.3)))
	play_button = play

	# Everything else lives under Settings, folded away.
	_settings = _add_foldout(box, "Settings")
	_settings.add_theme_constant_override("separation", 8)
	_slider_row(_settings, "Volume", 0.0, 1.0, 0.05, db_to_linear(AudioServer.get_bus_volume_db(0)),
		func(v: float) -> String: return "%d%%" % roundi(v * 100.0),
		func(v: float) -> void: AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001))))
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		# CS scale (0.022 degrees per count), same as the console's `sensitivity`.
		_slider_row(_settings, "Mouse sensitivity", 0.5, 12.0, 0.1,
			rad_to_deg(player.mouse_sensitivity) / 0.022,
			func(v: float) -> String: return "%.1f" % v,
			func(v: float) -> void: player.mouse_sensitivity = deg_to_rad(v * 0.022))

	var atmosphere: Node = main.get_node_or_null("Atmosphere") if main != null else null
	if atmosphere != null:
		rain_toggle = CheckButton.new()
		rain_toggle.text = "Weather on the castle top"
		rain_toggle.button_pressed = atmosphere.rain_enabled
		rain_toggle.toggled.connect(func(on: bool) -> void: atmosphere.rain_enabled = on)
		_settings.add_child(rain_toggle)

	var console: DevConsole = main.get_node_or_null("Console") if main != null else null
	if console != null:
		console_key_button = Button.new()
		console_key_button.text = "Console key: " + console.key_name()
		console_key_button.pressed.connect(func() -> void:
			console_key_button.text = "Press a key...  (Esc cancels)"
			console.start_rebind(func(key: String) -> void:
				console_key_button.text = "Console key: " + key))
		_settings.add_child(console_key_button)

	var tuning := _add_foldout(_settings, "Movement tuning")
	_build_tuning(tuning)
	# The other maps are practice and tutorials now: Endless is the game.
	_maps = _add_foldout(_settings, "Practice maps")
	for i in course.level_count():
		var level_name: String = course.levels[i].resource_path.get_file().get_basename().capitalize()
		_add_button(_maps, level_name, _play.bind(i))

	_add_button(box, "Quit", get_tree().quit)

	var controls := Label.new()
	controls.text = ("WASD move   MOUSE look   SPACE jump   SHIFT slide\n"
		+ "LMB fire   RMB fire wave   1 / 2 / 3 weapon   R checkpoint   T restart\n"
		+ "Surf: hold one strafe key and turn the mouse the same way.")
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.modulate.a = 0.5
	controls.add_theme_font_size_override("font_size", 13)
	box.add_child(_gap(4))
	box.add_child(controls)


const GOLD := UiTheme.GOLD
var play_button: Button
var _bank: Label
var _box: VBoxContainer
var _scroll: ScrollContainer


func _gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	return c


## A label, its value on the right, and a slider under them.
func _slider_row(parent: Control, text: String, lo: float, hi: float, step: float, value: float,
		fmt: Callable, apply: Callable) -> HSlider:
	var head := HBoxContainer.new()
	parent.add_child(head)
	var name_label := Label.new()
	name_label.text = text
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value_label := Label.new()
	value_label.add_theme_color_override("font_color", GOLD)
	head.add_child(value_label)
	var slider := HSlider.new()
	slider.min_value = lo
	slider.max_value = hi
	slider.step = step
	slider.value = value
	value_label.text = fmt.call(value)
	slider.value_changed.connect(func(v: float) -> void:
		apply.call(v)
		value_label.text = fmt.call(v))
	parent.add_child(slider)
	return slider


## Movement sliders. Changes apply to the player immediately, so close the menu
## and ride to feel them. They last until you quit.
func _build_tuning(box: Control) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var defaults := {}
	for row: Array in TUNING:
		var prop: String = row[0]
		defaults[prop] = player.get(prop)

		var head := HBoxContainer.new()
		box.add_child(head)
		var name_label := Label.new()
		name_label.text = row[1]
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(name_label)
		var value_label := Label.new()
		value_label.add_theme_font_size_override("font_size", 18)
		value_label.add_theme_color_override("font_color", Color(1.0, 0.82, 0.4))
		head.add_child(value_label)

		var slider := HSlider.new()
		slider.min_value = row[2]
		slider.max_value = row[3]
		slider.step = row[4]
		slider.value = player.get(prop)
		var unit: String = row[5]
		var show := func(v: float) -> void:
			value_label.text = _format(v, unit)
		show.call(slider.value)
		slider.value_changed.connect(func(v: float) -> void:
			player.set(prop, v)
			show.call(v))
		box.add_child(slider)
		_tuning[prop] = slider

	_add_button(box, "Reset to defaults", func() -> void:
		for prop: String in defaults:
			(_tuning[prop] as HSlider).value = defaults[prop])


func _format(v: float, unit: String) -> String:
	var num := ("%.2f" % v) if absf(v - roundf(v)) > 0.001 else ("%d" % roundi(v))
	if unit == "speed":
		return "%s m/s  (%d u/s)" % [num, roundi(v * 39.37)]
	return ("%s %s" % [num, unit]).strip_edges()


func _add_button(parent: Control, text: String, on_pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_pressed)
	parent.add_child(b)
	return b


func _add_foldout(parent: Control, text: String) -> VBoxContainer:
	var fold := VBoxContainer.new()
	_add_button(parent, text, func() -> void: fold.visible = not fold.visible)
	fold.visible = false
	parent.add_child(fold)
	return fold
