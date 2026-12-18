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

	var panel := PanelContainer.new()
	center.add_child(panel)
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

	var controls := Label.new()
	controls.text = ("WASD move   MOUSE look   SPACE jump\n"
		+ "LMB fireball   SHIFT air-dash   R checkpoint   T restart\n"
		+ "Surf: hold ONE strafe key (A or D) and turn the mouse the same way.\n"
		+ "Never hold W in the air.")
	controls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	controls.modulate.a = 0.6
	controls.add_theme_font_size_override("font_size", 13)
	box.add_child(controls)

	_add_button(box, "Quit", get_tree().quit)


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
