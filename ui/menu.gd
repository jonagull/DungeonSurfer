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
## Movement tuning, always shown beside the menu: property name -> HSlider.
var _tuning: Dictionary = {}
var rain_toggle: CheckButton
var console_key_button: Button
## "staff" / "shotgun" -> its button in the weapon row.
var weapon_buttons := {}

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
	_sync_weapon()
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
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	# Menu and tuning side by side, both visible whenever the menu is open.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	center.add_child(row)

	var panel := PanelContainer.new()
	row.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(340, 0)
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var title := Label.new()
	title.text = "MAGE SURFERS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)

	var hint := Label.new()
	hint.text = "surf, shoot goblins, stay fast -- fall and you start over"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.modulate.a = 0.6
	box.add_child(hint)

	var play := _add_button(box, "PLAY  --  Arcade", _play_endless.bind(true))
	play.add_theme_font_size_override("font_size", 22)
	play.custom_minimum_size.y = 48
	_add_button(box, "Chill Surf  --  endless, no score", _play_endless.bind(false))
	_add_button(box, "Lobby", _play.bind(course.index_of("Lobby")))
	_add_button(box, "Quickplay", _play.bind(course.index_of("Castle Approach")))

	var atmosphere: Node = main.get_node_or_null("Atmosphere") if main != null else null
	if atmosphere != null:
		rain_toggle = CheckButton.new()
		rain_toggle.text = "Weather  (rain, lightning, thunder)"
		rain_toggle.button_pressed = atmosphere.rain_enabled
		rain_toggle.toggled.connect(func(on: bool) -> void: atmosphere.rain_enabled = on)
		box.add_child(rain_toggle)

	_build_weapons(box)

	# Maps and Settings fold out in place rather than swapping pages -- less
	# state, and you can see the whole menu at once.
	_maps = _add_foldout(box, "Maps")
	for i in course.level_count():
		var level_name: String = course.levels[i].resource_path.get_file().get_basename().capitalize()
		_add_button(_maps, level_name, _play.bind(i))

	_settings = _add_foldout(box, "Settings")
	var vol_label := Label.new()
	vol_label.text = "Volume"
	_settings.add_child(vol_label)
	var vol := HSlider.new()
	vol.max_value = 1.0
	vol.step = 0.05
	vol.value = db_to_linear(AudioServer.get_bus_volume_db(0))
	vol.value_changed.connect(func(v: float) -> void:
		AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001))))
	_settings.add_child(vol)

	var console: DevConsole = main.get_node_or_null("Console") if main != null else null
	if console != null:
		console_key_button = Button.new()
		console_key_button.text = "Console key: " + console.key_name()
		console_key_button.pressed.connect(func() -> void:
			console_key_button.text = "Press a key...  (Esc cancels)"
			console.start_rebind(func(key: String) -> void:
				console_key_button.text = "Console key: " + key))
		_settings.add_child(console_key_button)

	var controls := Label.new()
	controls.text = ("WASD move   MOUSE look   SPACE jump\n"
		+ "LMB fire   RMB fire wave   Z zoom   SHIFT slide   R checkpoint   T restart\n"
		+ "Surf: hold ONE strafe key (A or D) and turn the mouse the same way.\n"
		+ "Never hold W in the air.")
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.modulate.a = 0.6
	controls.add_theme_font_size_override("font_size", 13)
	box.add_child(controls)

	_add_button(box, "Quit", get_tree().quit)

	_build_tuning(row)


## Weapon choice, one click, always visible. Keys 1 and 2 do the same in game.
func _build_weapons(parent: Control) -> void:
	var label := Label.new()
	label.text = "Weapon   (keys 1 / 2 in game)"
	label.modulate.a = 0.75
	parent.add_child(label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var group := ButtonGroup.new()
	for entry: Array in [["staff", "Staff\nlong range"], ["shotgun", "Arcane Shotgun\nclose blast"]]:
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 52
		var w: String = entry[0]
		b.pressed.connect(func() -> void:
			var player := get_tree().get_first_node_in_group("player")
			if player != null:
				player.set_weapon(w))
		row.add_child(b)
		weapon_buttons[w] = b
	_sync_weapon()


func _sync_weapon() -> void:
	var player := get_tree().get_first_node_in_group("player") if is_inside_tree() else null
	if player == null:
		return
	for w: String in weapon_buttons:
		(weapon_buttons[w] as Button).set_pressed_no_signal(w == player.weapon)


## Movement sliders. Changes apply to the player immediately, so close the menu
## and ride to feel them. They last until you quit.
func _build_tuning(parent: Control) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		return
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(420, 0)
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var title := Label.new()
	title.text = "MOVEMENT TUNING"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	box.add_child(title)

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
