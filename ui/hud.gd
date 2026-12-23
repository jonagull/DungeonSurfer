extends CanvasLayer

## Speedometer. Surf is a game about a number going up, so the number needs to
## be legible at a glance and react instantly.

## Source unit conversion, so the numbers read like CS speeds (250 = walking,
## 1000+ = actually surfing). Purely cosmetic.
const UNITS_PER_METRE := 39.37
const BAR_MAX_SPEED := 110.0

var player: SurfPlayer = null
var course: SurfCourse = null

var _speed_label: Label
var _state_label: Label
var _best_label: Label
var _bar: ColorRect
var _bar_bg: ColorRect
var _map_label: Label
var _time_label: Label
@onready var _speed_lines: SpeedLines = $SpeedLines
@onready var _crosshair: Crosshair = $Crosshair
var _finish_label: Label
var _hit_flash: ColorRect
var _score_label: Label
var _mult_label: Label
var _arcade_score: Label
var _arcade_best: Label
var _flow_label: Label
var _popup_label: Label
var _popup_tween: Tween
var _strafe_label: Label
var _hp_bg: ColorRect
var _hp_bar: ColorRect
var _hp_label: Label
const HP_WIDTH := 300.0
var _spell_shade: ColorRect
var _spell_key: Label
var _boss_name: Label
var _boss_bg: ColorRect
var _boss_bar: ColorRect
const BOSS_WIDTH := 560.0


func _ready() -> void:
	var help := _label(16, Color(1, 1, 1, 0.55))
	help.position = Vector2(24, 20)
	help.text = "ESC  menu / controls"

	_map_label = _label(20, Color(1, 1, 1, 0.7))
	_map_label.position = Vector2(24, 46)

	# Hit: red creeping in from the screen edges, the middle stays clear.
	_hit_flash = ColorRect.new()
	_hit_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hit_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vignette := Shader.new()
	vignette.code = """shader_type canvas_item;
uniform float amount = 0.0;
void fragment() {
	vec2 d = abs(UV - 0.5) * 2.0;
	float edge = smoothstep(0.55, 1.0, max(d.x, d.y) * 0.7 + length(d) * 0.35);
	COLOR = vec4(0.9, 0.08, 0.06, edge * amount);
}"""
	var vmat := ShaderMaterial.new()
	vmat.shader = vignette
	_hit_flash.material = vmat
	add_child(_hit_flash)

	# Boss bar, top centre, only while a boss is near.
	_boss_name = _label(22, Color(1.0, 0.8, 0.6))
	_boss_name.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_boss_name.position = Vector2(-BOSS_WIDTH * 0.5, 160)
	_boss_name.size = Vector2(BOSS_WIDTH, 28)
	_boss_bg = ColorRect.new()
	_boss_bg.color = Color(0, 0, 0, 0.5)
	_boss_bg.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_boss_bg.position = Vector2(-BOSS_WIDTH * 0.5, 192)
	_boss_bg.size = Vector2(BOSS_WIDTH, 14)
	add_child(_boss_bg)
	_boss_bar = ColorRect.new()
	_boss_bar.color = Color(0.85, 0.22, 0.12)
	_boss_bar.size = Vector2(BOSS_WIDTH, 14)
	_boss_bg.add_child(_boss_bar)
	_boss_name.visible = false
	_boss_bg.visible = false

	_bar_bg = ColorRect.new()
	_bar_bg.color = Color(0, 0, 0, 0.35)
	_bar_bg.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_bar_bg.position = Vector2(-190, -92)
	_bar_bg.size = Vector2(380, 6)
	add_child(_bar_bg)

	_bar = ColorRect.new()
	_bar.color = Color(0.55, 0.85, 1.0)
	_bar.position = Vector2.ZERO
	_bar.size = Vector2(0, 6)
	_bar_bg.add_child(_bar)

	_speed_label = _label(54, Color(1, 1, 1, 0.95))
	_speed_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_speed_label.position = Vector2(-190, -84)
	_speed_label.size = Vector2(380, 66)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_state_label = _label(18, Color(1, 1, 1, 0.6))
	_state_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_state_label.position = Vector2(-190, -22)
	_state_label.size = Vector2(380, 24)
	_state_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Strafe coach, just above the speedometer.
	_strafe_label = _label(20, Color.WHITE)
	_strafe_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_strafe_label.position = Vector2(-240, -124)
	_strafe_label.size = Vector2(480, 28)
	_strafe_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_time_label = _label(30, Color(1, 1, 1, 0.85))
	_time_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_time_label.position = Vector2(-160, 18)
	_time_label.size = Vector2(320, 38)
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_finish_label = _label(40, Color(1.0, 0.86, 0.5))
	_finish_label.set_anchors_preset(Control.PRESET_CENTER)
	_finish_label.position = Vector2(-320, -110)
	_finish_label.size = Vector2(640, 220)
	_finish_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_finish_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_finish_label.visible = false

	_score_label = _label(24, Color(1, 0.84, 0.35))
	_score_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-260, 46)
	_score_label.size = Vector2(236, 28)
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_mult_label = _label(26, Color(1, 0.86, 0.35))
	_mult_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_mult_label.position = Vector2(-190, -122)
	_mult_label.size = Vector2(380, 30)
	_mult_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# Arcade only: kill score, flow multiplier, and the per-kill popup.
	_arcade_score = _label(34, Color(1.0, 0.9, 0.55))
	_arcade_score.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_arcade_score.position = Vector2(-200, 56)
	_arcade_score.size = Vector2(400, 42)
	_arcade_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_arcade_best = _label(18, Color(1.0, 0.9, 0.55, 0.6))
	_arcade_best.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_arcade_best.position = Vector2(-200, 98)
	_arcade_best.size = Vector2(400, 24)
	_arcade_best.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_flow_label = _label(64, Color.WHITE)
	_flow_label.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_flow_label.position = Vector2(-260, -40)
	_flow_label.size = Vector2(220, 80)
	_flow_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	_popup_label = _label(40, Color(1.0, 0.8, 0.35))
	_popup_label.set_anchors_preset(Control.PRESET_CENTER)
	_popup_label.position = Vector2(30, -80)
	_popup_label.size = Vector2(260, 50)
	_popup_label.modulate.a = 0.0
	hide_score()

	# Fire Wave, right of the speedometer: icon greys out while it recharges.
	var spell := Icons.rect("wave", 52)
	spell.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	spell.position = Vector2(206, -86)
	spell.size = Vector2(52, 52)
	add_child.call_deferred(spell)
	_spell_shade = ColorRect.new()
	_spell_shade.color = Color(0, 0, 0, 0.65)
	_spell_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_spell_shade.size = Vector2(52, 0)
	spell.add_child(_spell_shade)
	_spell_key = _label(14, Color(1, 1, 1, 0.7))
	_spell_key.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_spell_key.position = Vector2(196, -30)
	_spell_key.size = Vector2(72, 20)
	_spell_key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spell_key.text = "RMB"

	# Health, bottom left.
	_hp_bg = ColorRect.new()
	_hp_bg.color = Color(0, 0, 0, 0.45)
	_hp_bg.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hp_bg.position = Vector2(24, -92)
	_hp_bg.size = Vector2(HP_WIDTH, 16)
	_hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child.call_deferred(_hp_bg)
	_hp_bar = ColorRect.new()
	_hp_bar.color = Color(0.85, 0.2, 0.18)
	_hp_bar.size = Vector2(HP_WIDTH, 16)
	_hp_bg.add_child(_hp_bar)
	_hp_label = _label(18, Color(1, 1, 1, 0.8))
	_hp_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_hp_label.position = Vector2(24, -118)
	_hp_label.size = Vector2(HP_WIDTH, 24)

	_best_label = _label(18, Color(1, 1, 1, 0.45))
	_best_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_best_label.position = Vector2(-260, 20)
	_best_label.size = Vector2(236, 24)
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_y", 2)
	# Deferred: callers set anchors and position *after* this returns. Outside
	# the tree, position is stored as an offset from the anchor (what we want);
	# inside it, it is read as an absolute screen spot, and a centre-bottom
	# label at y=-84 lands off the top of the screen.
	add_child.call_deferred(l)
	return l


func _process(_delta: float) -> void:
	if player == null:
		return
	if course != null:
		_map_label.text = "%s  --  %s" % [course.map_name(), course.map_blurb()]
	if player.fire_wave() != null:
		var c := player.fire_wave().charge()
		_spell_shade.size.y = 52.0 * c
		_spell_key.text = "RMB" if c <= 0.0 else "%.1f" % (c * player.fire_wave().cooldown)
	var hp := player.health / player.max_hp()
	_hp_bar.size.x = HP_WIDTH * hp
	# Pulses when low, so you notice without looking.
	_hp_bar.color = Color(0.85, 0.2, 0.18).lerp(Color(1.0, 0.55, 0.5),
		(0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.012)) if hp < 0.3 else 0.0)
	_hp_label.text = "HP  %d / %d" % [ceili(player.health), int(player.max_hp())]
	var speed := player.get_horizontal_speed()
	_speed_lines.set_speed(speed, not player.is_on_floor())
	(_hit_flash.material as ShaderMaterial).set_shader_parameter("amount", player.get_hit_fx())
	_update_boss()
	_crosshair.set_state(player.get_fire_ready(), player.is_zooming())
	if player.take_hit_marker():
		_crosshair.hit()
	var mult := player.get_multiplier()
	_score_label.text = "%dm    %d gold    %d slain" % [
		int(player.get_distance()), player.get_coins(), player.get_kills()]
	# The multiplier only earns screen space once it is actually above 1.
	_mult_label.text = "x%d gold" % mult if mult > 1 else ""
	_mult_label.add_theme_color_override("font_color",
		Color(1.0, 0.86, 0.35).lerp(Color(1.0, 0.45, 0.25), (mult - 1) / 4.0))
	_speed_label.text = "%d" % roundi(speed * UNITS_PER_METRE)
	_best_label.text = "best  %d" % roundi(player.get_best_speed() * UNITS_PER_METRE)

	_update_strafe()

	var t := clampf(speed / BAR_MAX_SPEED, 0.0, 1.0)
	_bar.size.x = _bar_bg.size.x * t
	_bar.color = Color(0.55, 0.85, 1.0).lerp(Color(1.0, 0.72, 0.35), t)

	if player.is_surfing():
		_state_label.text = "SURFING"
		_state_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
	elif player.is_on_floor():
		_state_label.text = "grounded"
		_state_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	else:
		_state_label.text = "air"
		_state_label.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0, 0.7))


## Green +gain while an air strafe is adding speed, red with the reason when
## it is not. Hidden on the ground and on ramps, where it means nothing.
## The nearest boss within sight gets the bar; none, and it hides.
func _update_boss() -> void:
	var boss: GoblinArcher = null
	var best := 220.0
	for b in get_tree().get_nodes_in_group("boss"):
		var g := b as GoblinArcher
		if g == null or g._dying:
			continue
		var dist := g.global_position.distance_to(player.global_position)
		if dist < best:
			best = dist
			boss = g
	_boss_name.visible = boss != null
	_boss_bg.visible = boss != null
	if boss != null:
		_boss_name.text = boss.boss_name
		var frac := float(boss.health) / maxf(boss.max_health(), 1)
		_boss_bar.size.x = lerpf(_boss_bar.size.x, BOSS_WIDTH * frac, 0.3)


func _update_strafe() -> void:
	if player.is_on_floor() or player.is_surfing():
		_strafe_label.text = ""
		return
	var gain := player.get_strafe_gain() * UNITS_PER_METRE
	var hint := player.get_strafe_hint()
	if absf(gain) < 5.0 and hint == "":
		_strafe_label.text = ""
		return
	var good := gain > 0.0 and hint == ""
	_strafe_label.text = "%+d u/s per sec%s" % [roundi(gain), "" if hint == "" else "   " + hint]
	_strafe_label.add_theme_color_override("font_color",
		Color(0.5, 1.0, 0.55) if good else Color(1.0, 0.45, 0.4))


static func format_time(seconds: float) -> String:
	return "%d:%05.2f" % [int(seconds) / 60, fmod(seconds, 60.0)]


func set_run(run_time: float, running: bool, best_time: float, arcade: bool) -> void:
	var text := format_time(run_time)
	if best_time > 0.0:
		text += "     best %s" % format_time(best_time)
	text += "     %s" % ("ARCADE" if arcade else "STORY")
	_time_label.text = text
	_time_label.add_theme_color_override(
		"font_color", Color(1, 1, 1, 0.85) if running else Color(1.0, 0.86, 0.5)
	)


func show_finish(title: String, run_time: float, is_record: bool, summary: String,
		arcade: bool) -> void:
	_finish_label.text = "%s\n\n%s%s\n%s\n\nT to run again    ESC for menu" % [
		title,
		format_time(run_time),
		"   NEW BEST" if is_record else "",
		summary,
	]
	_finish_label.add_theme_color_override(
		"font_color", Color(1.0, 0.55, 0.45) if title == "YOU FELL" else Color(1.0, 0.86, 0.5)
	)
	_finish_label.visible = true


func clear_finish() -> void:
	_finish_label.visible = false


## Arcade HUD. `popup` is the points from a kill this frame, 0 if none.
## `time_left` < 0 means no clock (fall-ends-run mode). `best` is the saved
## high score for this level, 0 if none yet.
func set_score(score: int, flow: float, popup: int, time_left: float, running: bool,
		best: int = 0) -> void:
	_arcade_score.visible = true
	_flow_label.visible = true
	_arcade_score.text = "%d" % score
	# Beating it shows as you play, not only on the end screen.
	_arcade_best.visible = best > 0
	_arcade_best.text = ("NEW BEST" if score > best else "BEST  %d" % best)
	_flow_label.text = "x%.1f" % flow
	var t := clampf((flow - 1.0) / 7.0, 0.0, 1.0)
	_flow_label.add_theme_color_override("font_color",
		Color.WHITE.lerp(Color(1.0, 0.5, 0.15), t))
	# Scale, not font size: every new font size re-rasterises the glyphs, and
	# that hitched the game ~100 ms on every kill.
	_flow_label.pivot_offset = Vector2(_flow_label.size.x, _flow_label.size.y * 0.5)
	_flow_label.scale = Vector2.ONE * (52.0 + 28.0 * t) / 64.0
	if time_left >= 0.0 and running:
		_time_label.text = format_time(maxf(time_left, 0.0)) + "     ARCADE"
		_time_label.add_theme_color_override("font_color",
			Color(1.0, 0.45, 0.35) if time_left < 15.0 else Color(1, 1, 1, 0.85))
	if popup > 0:
		_show_popup(popup)


func hide_score() -> void:
	_arcade_score.visible = false
	_arcade_best.visible = false
	_flow_label.visible = false


func _show_popup(points: int) -> void:
	_popup_label.text = "+%d" % points
	# Bigger kills get bigger text, so a fast kill reads as one at a glance.
	_popup_label.pivot_offset = _popup_label.size * 0.5
	_popup_label.scale = Vector2.ONE * clampf(30.0 + points / 40.0, 30.0, 90.0) / 40.0
	_popup_label.modulate.a = 1.0
	# Offsets, not position: they stay relative to the centre anchor.
	_popup_label.offset_top = -80.0
	_popup_label.offset_bottom = -30.0
	if _popup_tween != null:
		_popup_tween.kill()
	_popup_tween = create_tween().set_parallel(true)
	_popup_tween.tween_property(_popup_label, "modulate:a", 0.0, 0.6).set_ease(Tween.EASE_IN)
	_popup_tween.tween_property(_popup_label, "offset_top", -130.0, 0.6)
	_popup_tween.tween_property(_popup_label, "offset_bottom", -80.0, 0.6)


func get_finish_text() -> String:
	return _finish_label.text if _finish_label.visible else ""


## Show a finish screen's text again, e.g. over a run that already restarted.
func show_text(text: String, fell: bool) -> void:
	_finish_label.text = text.replace("T to run again    ESC for menu", "go again!")
	_finish_label.add_theme_color_override("font_color",
		Color(1.0, 0.55, 0.45) if fell else Color(1.0, 0.86, 0.5))
	_finish_label.visible = true
