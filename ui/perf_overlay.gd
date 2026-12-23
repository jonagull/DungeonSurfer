extends CanvasLayer
class_name PerfOverlay

## Performance overlay, top right. F3 or the console's `stats` toggles it.
##
## The graph is the last 240 frames' time, newest on the right. Bars are
## coloured by how many physics ticks ran in that frame: green 1 (smooth),
## grey 0 and amber 2+ (the same motion shown twice, or two steps in one
## frame -- that unevenness is what reads as stutter even at high fps).
## Red bars are spikes: over twice the average frame.

const SAMPLES := 240
const GRAPH := Vector2(240, 70)
## The graph's top, in ms.
const GRAPH_MS := 25.0

var player: SurfPlayer

var _ms := PackedFloat32Array()
var _ticks := PackedInt32Array()
var _ticks_now := 0
var _last_us := 0
var _spikes := 0
var _text_t := 0.0
var _label: Label
var _graph: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000  # after everything else, so a frame is measured whole
	layer = 19
	visible = false
	_ms.resize(SAMPLES)
	_ticks.resize(SAMPLES)
	_ticks.fill(1)
	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -GRAPH.x - 24
	panel.offset_top = 8
	panel.offset_right = -8
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.04, 0.04, 0.07, 0.8)
	bg.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", bg)
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	_graph = Control.new()
	_graph.custom_minimum_size = GRAPH
	_graph.draw.connect(_draw_graph)
	box.add_child(_graph)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 13)
	box.add_child(_label)


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k != null and k.pressed and not k.echo and k.physical_keycode == KEY_F3:
		visible = not visible


func _physics_process(_delta: float) -> void:
	_ticks_now += 1


func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last_us) / 1000.0 if _last_us > 0 else 0.0
	_last_us = now
	var avg := _average()
	if avg > 0.0 and ms > avg * 2.0 and ms > 12.0:
		_spikes += 1
	_ms.remove_at(0)
	_ms.append(ms)
	_ticks.remove_at(0)
	_ticks.append(_ticks_now)
	_ticks_now = 0
	if not visible:
		return
	_graph.queue_redraw()
	# Text 4x a second: reshaping a label every frame costs more than it shows.
	_text_t -= delta
	if _text_t > 0.0:
		return
	_text_t = 0.25
	_label.text = _report(avg)


func _average() -> float:
	var sum := 0.0
	for v in _ms:
		sum += v
	return sum / SAMPLES


func _report(avg: float) -> String:
	var worst := 0.0
	var uneven := 0
	for i in SAMPLES:
		worst = maxf(worst, _ms[i])
		if _ticks[i] != 1:
			uneven += 1
	var tree := get_tree()
	var lines := PackedStringArray([
		"%d fps   avg %.1f ms   worst %.1f ms" % [Engine.get_frames_per_second(), avg, worst],
		"uneven frames %d%%   spikes %d" % [100 * uneven / SAMPLES, _spikes],
		"script %.1f ms   physics %.1f ms" % [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0],
		"physics %d Hz   screen %.0f Hz   vsync %s" % [
			Engine.physics_ticks_per_second, DisplayServer.screen_get_refresh_rate(),
			["off", "on", "adaptive", "mailbox"][DisplayServer.window_get_vsync_mode()]],
		"render %s" % str(get_viewport().get_texture().get_size()),
		"draws %d   prims %dk   vram %d MB" % [
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576],
		"nodes %d   enemies %d" % [
			Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			tree.get_nodes_in_group("enemies").size()],
	])
	if player != null and is_instance_valid(player):
		var v := player.get_horizontal_speed()
		lines.append("speed %.1f m/s  (%d u/s)" % [v, roundi(v * 39.37)])
	return "\n".join(lines)


func _draw_graph() -> void:
	var g := _graph
	g.draw_rect(Rect2(Vector2.ZERO, GRAPH), Color(0, 0, 0, 0.35))
	var avg := _average()
	var w := GRAPH.x / SAMPLES
	for i in SAMPLES:
		var h := minf(_ms[i] / GRAPH_MS, 1.0) * GRAPH.y
		var c := Color(0.35, 0.85, 0.4)
		if _ticks[i] == 0:
			c = Color(0.55, 0.55, 0.6)
		elif _ticks[i] > 1:
			c = Color(1.0, 0.7, 0.2)
		if avg > 0.0 and _ms[i] > avg * 2.0 and _ms[i] > 12.0:
			c = Color(1.0, 0.25, 0.25)
		g.draw_rect(Rect2(i * w, GRAPH.y - h, maxf(w, 1.0), h), c)
	# Reference lines: 120 fps and 60 fps.
	for ms in [1000.0 / 120.0, 1000.0 / 60.0]:
		var y: float = GRAPH.y - ms / GRAPH_MS * GRAPH.y
		g.draw_line(Vector2(0, y), Vector2(GRAPH.x, y), Color(1, 1, 1, 0.25))
