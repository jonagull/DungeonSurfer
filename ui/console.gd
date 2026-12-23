extends CanvasLayer
class_name DevConsole

## Developer console, Source style. § or ` toggles it. Tab completes commands
## and map names, Up/Down walks history. Opening pauses the game so the keys
## you type never move the player.

var main: Node
var course: SurfCourse
var player: SurfPlayer

var _log: RichTextLabel
var _line: LineEdit
var _history: PackedStringArray = []
var _hist_i := 0
var _was_paused := false
var _was_mouse := Input.MOUSE_MODE_CAPTURED

## name -> [usage, help]. Each has a matching _cmd_<name>(args) method.
const COMMANDS := {
	"help": ["help", "list commands"],
	"clear": ["clear", "clear the console"],
	"sensitivity": ["sensitivity [n]", "mouse sensitivity, CS scale (0.022 deg per count)"],
	"volume": ["volume [0-1]", "master volume"],
	"map": ["map <name>", "load a map"],
	"maps": ["maps", "list maps"],
	"reload": ["reload", "reload the current map (new seed on Endless)"],
	"restart": ["restart", "restart the run, same seed"],
	"seed": ["seed [n|new]", "show seed; n locks Endless to that seed, new unlocks (new track every run)"],
	"camp": ["camp [recipe|off]", "force goblin camps: hamlet grove heap marsh fort wild town; off = random"],
	"god": ["god", "toggle no damage"],
	"noclip": ["noclip", "toggle flying through walls (Space up, Shift fast)"],
	"stats": ["stats", "toggle the performance overlay (also F3)"],
	"quit": ["quit", "quit the game"],
}
## Toggle key as a physical keycode, set from Settings. 0 = default (§ or `).
var toggle_key := 0
## Set while Settings waits for a key; called with the new key's name.
var _rebind_done: Callable
var settings_path := "" if DisplayServer.get_name() == "headless" else "user://settings.cfg"
## CS m_yaw: degrees per mouse count at sensitivity 1.
const M_YAW := 0.022


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if settings_path != "" and cfg.load(settings_path) == OK:
		toggle_key = int(cfg.get_value("controls", "console", 0))
	layer = 20
	visible = false
	var panel := PanelContainer.new()
	panel.anchor_right = 1.0
	panel.anchor_bottom = 0.45
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.05, 0.08, 0.88)
	bg.content_margin_left = 10
	bg.content_margin_right = 10
	bg.content_margin_top = 8
	bg.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", bg)
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_log = RichTextLabel.new()
	_log.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_log.scroll_following = true
	_log.selection_enabled = true
	_log.focus_mode = Control.FOCUS_NONE
	box.add_child(_log)
	_line = LineEdit.new()
	_line.placeholder_text = "type help, Tab completes"
	_line.text_submitted.connect(submit)
	box.add_child(_line)
	_print("[color=gray]Console. Type help.[/color]")


func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	if _rebind_done.is_valid():
		if key.keycode != KEY_ESCAPE:
			set_toggle_key(key.physical_keycode)
		var done := _rebind_done
		_rebind_done = Callable()
		done.call(key_name())
		get_viewport().set_input_as_handled()
	elif is_toggle(key):
		if not key.echo:
			toggle()
		get_viewport().set_input_as_handled()
	elif visible and key.keycode == KEY_TAB:
		complete()
		get_viewport().set_input_as_handled()
	elif visible and key.keycode in [KEY_UP, KEY_DOWN] and not _history.is_empty():
		_hist_i = clampi(_hist_i + (-1 if key.keycode == KEY_UP else 1), 0, _history.size())
		_line.text = _history[_hist_i] if _hist_i < _history.size() else ""
		_line.caret_column = _line.text.length()
		get_viewport().set_input_as_handled()
	elif visible and key.keycode == KEY_ESCAPE:
		toggle()
		get_viewport().set_input_as_handled()


func is_toggle(key: InputEventKey) -> bool:
	if toggle_key != 0:
		return key.physical_keycode == toggle_key
	return key.physical_keycode in [KEY_QUOTELEFT, KEY_SECTION] or key.unicode in [167, 96, 126]


func key_name() -> String:
	return "§ / `" if toggle_key == 0 else OS.get_keycode_string(toggle_key)


## The next key pressed becomes the toggle (Esc keeps the old one), then
## `done` gets the key's name.
func start_rebind(done: Callable) -> void:
	_rebind_done = done


func set_toggle_key(code: int) -> void:
	toggle_key = code
	if settings_path == "":
		return
	var cfg := ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value("controls", "console", code)
	cfg.save(settings_path)


func toggle() -> void:
	visible = not visible
	if visible:
		_was_paused = get_tree().paused
		_was_mouse = Input.mouse_mode
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_line.grab_focus()
	else:
		_line.release_focus()
		get_tree().paused = _was_paused
		Input.mouse_mode = _was_mouse


func submit(line: String) -> void:
	_line.clear()
	line = line.strip_edges()
	if line == "":
		return
	_history.append(line)
	_hist_i = _history.size()
	_print("> " + line)
	var parts := line.split(" ", false)
	var cmd := parts[0].to_lower()
	if not COMMANDS.has(cmd):
		_print("Unknown command: %s" % cmd)
		return
	call("_cmd_" + cmd, parts.slice(1))


## Tab: complete the command, or the map name after "map". Several matches
## list them and fill in the common prefix, like CS.
func complete() -> void:
	var text := _line.text.lstrip(" ")
	var parts := text.split(" ")
	var options: Array
	var head := ""
	if parts.size() == 1:
		options = COMMANDS.keys()
	elif parts[0].to_lower() in ["map"] and parts.size() == 2:
		options = map_names()
		head = parts[0] + " "
	else:
		return
	var word := parts[-1].to_lower()
	var hits := options.filter(func(o: String) -> bool: return o.begins_with(word))
	if hits.is_empty():
		return
	if hits.size() == 1:
		_line.text = head + hits[0] + " "
	else:
		_print("  ".join(hits))
		_line.text = head + _common_prefix(hits)
	_line.caret_column = _line.text.length()


static func _common_prefix(words: Array) -> String:
	var p: String = words[0]
	for w: String in words:
		while not w.begins_with(p):
			p = p.left(-1)
	return p


## Map names as `map` takes them: the level file names.
func map_names() -> Array:
	var names := []
	for scene: PackedScene in course.levels:
		if scene != null:
			names.append(scene.resource_path.get_file().get_basename())
	return names


func _print(text: String) -> void:
	_log.append_text(text + "\n")


func _cmd_help(_a: Array) -> void:
	for c: String in COMMANDS:
		_print("  %-22s %s" % [COMMANDS[c][0], COMMANDS[c][1]])


func _cmd_clear(_a: Array) -> void:
	_log.clear()


func _cmd_sensitivity(a: Array) -> void:
	if not a.is_empty() and String(a[0]).is_valid_float():
		player.mouse_sensitivity = deg_to_rad(float(a[0]) * M_YAW)
	_print("sensitivity %.2f" % (rad_to_deg(player.mouse_sensitivity) / M_YAW))


func _cmd_volume(a: Array) -> void:
	if not a.is_empty() and String(a[0]).is_valid_float():
		AudioServer.set_bus_volume_db(0, linear_to_db(clampf(float(a[0]), 0.0001, 1.0)))
	_print("volume %.2f" % db_to_linear(AudioServer.get_bus_volume_db(0)))


func _cmd_map(a: Array) -> void:
	if a.is_empty() or not String(a[0]).to_lower() in map_names():
		_print("usage: map <name>. Maps: " + "  ".join(map_names()))
		return
	course.build_map(course.index_of(a[0]))
	_print("loaded " + course.map_name())


func _cmd_maps(_a: Array) -> void:
	_print("  ".join(map_names()))


func _cmd_reload(_a: Array) -> void:
	course.build_map(course.map_index)
	_print("reloaded " + course.map_name())


func _cmd_restart(_a: Array) -> void:
	main._start_run()
	_print("restarted")


func _cmd_seed(a: Array) -> void:
	if not a.is_empty():
		var n := randi_range(1, 99999) if a[0] == "new" else int(a[0])
		if n <= 0:
			_print("usage: seed [n|new]")
			return
		if course.map_name() != "Endless":
			course.build_map(course.index_of("Endless"))
		# A number locks it so every retry replays it; "new" goes back to
		# a fresh track every run.
		var endless: SurfEndless = course.get_child(0)
		endless.lock_seed = a[0] != "new"
		endless.set_seed(n)
		main._start_run()
	var lvl := course.get_child(0) if course.get_child_count() > 0 else null
	if lvl is SurfEndless:
		_print("seed %d%s" % [lvl.get_seed(), " (locked)" if lvl.lock_seed else ""])
	else:
		_print("not on Endless")


func _cmd_camp(a: Array) -> void:
	var lvl := course.get_child(0) if course.get_child_count() > 0 else null
	if not lvl is SurfEndless:
		_print("not on Endless")
		return
	if a.is_empty():
		_print("camp " + (lvl.warren_recipe if lvl.warren_recipe != "" else "random"))
		return
	var r: String = a[0]
	if r != "off" and r != "town" and not Warren.RECIPES.has(r):
		_print("usage: camp [hamlet|grove|heap|marsh|fort|wild|town|off]")
		return
	lvl.warren_recipe = "" if r == "off" else r
	main._start_run()
	_print("camp " + (r if r != "off" else "random") + " -- restarted, same seed")


func _cmd_god(_a: Array) -> void:
	player.god = not player.god
	_print("god " + ("ON" if player.god else "OFF"))


func _cmd_noclip(_a: Array) -> void:
	player.noclip = not player.noclip
	_print("noclip " + ("ON" if player.noclip else "OFF"))


func _cmd_stats(_a: Array) -> void:
	var perf := main.get_node_or_null("Perf") as CanvasLayer
	if perf != null:
		perf.visible = not perf.visible
		_print("stats " + ("ON" if perf.visible else "OFF"))


func _cmd_quit(_a: Array) -> void:
	get_tree().quit()
