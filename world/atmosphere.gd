extends Node

## Storm Keep, then the dungeon below it.
##
## You start on the castle top in a storm: slate sky, rain, lightning, thunder.
## The endless track keeps descending, and the deeper you go the more it turns
## into the castle's underbelly: the sky and rain fade out, fog closes in dark
## and warm, the sun dies, and torch light (placed by course/endless.gd) takes
## over. Ambience crossfades from rain to a low dungeon drone with drips.
##
## Depth is 0 at the top and 1 fully underground; it comes from the level
## (`depth_at`), so hand-built maps without one just stay on the castle top.

## Storm Keep, castle top.
const TOP := {
	"sky_top": Color(0.20, 0.23, 0.28), "sky_horizon": Color(0.55, 0.60, 0.66),
	"ground_horizon": Color(0.45, 0.49, 0.54), "ground_bottom": Color(0.14, 0.16, 0.19),
	"fog": Color(0.58, 0.63, 0.68), "fog_density": 0.0022,
	"sun": 0.9, "ambient": 1.0, "sky_energy": 1.0,
}
## The deep dungeon.
const DEEP := {
	"sky_top": Color(0.02, 0.02, 0.02), "sky_horizon": Color(0.07, 0.05, 0.04),
	"ground_horizon": Color(0.06, 0.045, 0.035), "ground_bottom": Color(0.01, 0.01, 0.01),
	"fog": Color(0.12, 0.08, 0.06), "fog_density": 0.0045,
	"sun": 0.35, "ambient": 0.7, "sky_energy": 0.35,
}

@export var lightning_every := Vector2(7.0, 15.0)
## The storm: rain, its sound, lightning and thunder. Toggled from the Esc
## menu ("Weather"). Off, the castle top is just overcast.
var rain_enabled := false

var player: SurfPlayer
var course: SurfCourse
var environment: Environment
var sun: DirectionalLight3D

var _depth := 0.0
var _sky: ProceduralSkyMaterial
var _rain: GPUParticles3D
var _wind: AudioStreamPlayer
var _rain_loop: AudioStreamPlayer
var _drone: AudioStreamPlayer
var _flash := 0.0
var _next_lightning := 5.0
var _thunder_in := -1.0
var _next_drip := 3.0
var _rng := RandomNumberGenerator.new()
## Zone the player is in (course/zones.gd), and the palette actually on
## screen, easing toward that zone's (or the depth mix in the Dungeon).
var _zone := "dungeon"
var _pal := {}
var _motes: GPUParticles3D
var _motes_kind := ""
const PAL_KEYS := ["sky_top", "sky_horizon", "ground_horizon", "ground_bottom", "fog",
	"fog_density", "sun", "ambient", "sky_energy", "sun_color"]


func _ready() -> void:
	_rng.randomize()
	if environment != null and environment.sky != null:
		_sky = environment.sky.sky_material as ProceduralSkyMaterial
	_wind = _loop("res://audio/wind_loop.wav")
	_rain_loop = _loop("res://audio/rain_loop.wav")
	_drone = _loop("res://audio/drone_loop.wav")
	_build_rain()
	_motes = GPUParticles3D.new()
	_motes.emitting = false
	add_child(_motes)
	_pal = _target(0.0)
	_apply(0.0)


func _loop(path: String) -> AudioStreamPlayer:
	var stream: AudioStreamWAV = (load(path) as AudioStreamWAV).duplicate()
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = int(stream.get_length() * stream.mix_rate)
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = -80.0
	p.autoplay = true
	add_child(p)
	return p


func _build_rain() -> void:
	_rain = GPUParticles3D.new()
	_rain.amount = 2500
	_rain.lifetime = 1.4
	_rain.visibility_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 80, 120))
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(50.0, 1.0, 50.0)
	mat.direction = Vector3(0.15, -1.0, 0.0)
	mat.spread = 2.0
	mat.initial_velocity_min = 38.0
	mat.initial_velocity_max = 46.0
	mat.gravity = Vector3.ZERO
	_rain.process_material = mat
	var streak := QuadMesh.new()
	streak.size = Vector2(0.04, 1.3)
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.85, 0.9, 1.0, 0.35)
	smat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	streak.material = smat
	_rain.draw_pass_1 = streak
	add_child(_rain)


func _process(delta: float) -> void:
	if player == null:
		return
	var want := 0.0
	if course != null:
		want = course.depth_at(player.global_position.y)
	# Ease, so a respawn back at the top does not snap the whole world.
	_depth = move_toward(_depth, want, delta * 0.5)

	# Rain rides above the player; it only falls on the castle top.
	_rain.global_position = player.global_position + Vector3(0.0, 28.0, 0.0) \
		+ Vector3(player.velocity.x, 0.0, player.velocity.z) * 0.5
	var wet := clampf(1.0 - _depth * 3.0, 0.0, 1.0)
	if course != null and course.sheltered(player.global_position):
		wet = 0.0
	var rain := wet if rain_enabled else 0.0
	_rain.emitting = rain > 0.02
	_rain.amount_ratio = rain

	_lightning(delta, wet if rain_enabled else 0.0)
	_flash = maxf(_flash - delta * 6.0, 0.0)
	if course != null and course.has_method("zone_at"):
		var was := _zone
		_zone = course.zone_at(player.global_position)
		# Call it out when you cross into a new zone.
		if _zone != was and _zone != "dungeon":
			var announcer := get_tree().get_first_node_in_group("announcer")
			if announcer != null:
				var tier: int = course.depth_tier(player.global_position) if course.has_method("depth_tier") else 1
				announcer.announce("DEPTH %d  -  %s" % [tier, String(Zones.get_value(_zone, "name", "")).to_upper()],
					Zones.get_value(_zone, "light", Color.WHITE))
	_ease_palette(delta)
	_set_motes(Zones.get_value(_zone, "motes", ""))
	if _motes.emitting:
		_motes.global_position = player.global_position + Vector3(player.velocity.x, 0.0,
			player.velocity.z) * 0.6
	_apply(_depth)

	# Ambience: rain on top, drone and drips below. Wind follows your speed.
	var speed := player.get_horizontal_speed()
	_set_level(_rain_loop, rain * 0.55)
	_set_level(_drone, clampf((_depth - 0.15) / 0.5, 0.0, 1.0) * 0.6)
	_set_level(_wind, clampf(speed / 55.0, 0.04, 1.0) * 0.8)
	_wind.pitch_scale = 0.7 + clampf(speed / 60.0, 0.0, 1.0) * 0.9
	if _depth > 0.4:
		_next_drip -= delta
		if _next_drip <= 0.0:
			_next_drip = _rng.randf_range(1.5, 4.5)
			Sfx.play(self, "drip", -6.0 + _rng.randf_range(-4.0, 2.0), _rng.randf_range(0.8, 1.25))


func _lightning(delta: float, wet: float) -> void:
	if wet <= 0.0:
		_thunder_in = -1.0
	if _thunder_in > 0.0:
		_thunder_in -= delta
		if _thunder_in <= 0.0:
			Sfx.play(self, "thunder", linear_to_db(maxf(wet, 0.05)), _rng.randf_range(0.85, 1.1))
	if wet < 0.3:
		return
	_next_lightning -= delta
	if _next_lightning <= 0.0:
		_next_lightning = _rng.randf_range(lightning_every.x, lightning_every.y)
		_flash = 1.0
		_thunder_in = _rng.randf_range(0.3, 1.4)


func _apply(d: float) -> void:
	if environment == null:
		return
	var f := _flash * clampf(1.0 - d * 3.0, 0.0, 1.0)
	if _sky != null:
		_sky.sky_top_color = (_pal.sky_top as Color).lerp(Color(0.8, 0.85, 0.95), f * 0.6)
		_sky.sky_horizon_color = (_pal.sky_horizon as Color).lerp(Color.WHITE, f * 0.7)
		_sky.ground_horizon_color = _pal.ground_horizon
		_sky.ground_bottom_color = _pal.ground_bottom
		_sky.sky_energy_multiplier = _pal.sky_energy
	environment.fog_light_color = (_pal.fog as Color).lerp(Color(0.85, 0.9, 1.0), f * 0.5)
	environment.fog_density = _pal.fog_density
	environment.ambient_light_energy = _pal.ambient + f * 1.5
	if sun != null:
		sun.light_energy = _pal.sun + f * 3.0
		sun.light_color = _pal.sun_color


## The palette to head for: the zone's own, or in the Dungeon the storm-to-
## dungeon mix by depth (cold storm light on top, warm torch-glow below).
func _target(d: float) -> Dictionary:
	if Zones.get_value(_zone, "fog") != null:
		var z: Dictionary = Zones.ALL[_zone]
		var t := {}
		for k: String in PAL_KEYS:
			t[k] = z[k]
		return t
	var t := {}
	for k: String in PAL_KEYS:
		if k == "sun_color":
			t[k] = Color(0.86, 0.9, 1.0).lerp(Color(1.0, 0.7, 0.45), d)
		elif TOP[k] is Color:
			t[k] = _mix(k, d)
		else:
			t[k] = lerpf(TOP[k], DEEP[k], d)
	return t


## Crossfade over a couple of seconds as you cross into a zone.
func _ease_palette(delta: float) -> void:
	var t := _target(_depth)
	var k := 1.0 - exp(-1.2 * delta)
	for key: String in PAL_KEYS:
		if t[key] is Color:
			_pal[key] = (_pal[key] as Color).lerp(t[key], k)
		else:
			_pal[key] = lerpf(_pal[key], t[key], k)


## Floating particles around the player that say which zone you are in:
## forge embers rising, ice snow falling, crypt wisps drifting, warcamp ash.
func _set_motes(kind: String) -> void:
	if kind == _motes_kind:
		return
	_motes_kind = kind
	_motes.emitting = kind != ""
	if kind == "":
		return
	var cfg: Array = {
		"embers": [Color(1.0, 0.5, 0.15), Vector3(0, 1, 0), 3.0, 7.0, 0.25, 3.0, 600],
		"snow": [Color(0.95, 0.97, 1.0), Vector3(0.2, -1, 0), 2.0, 4.0, 0.18, 4.0, 900],
		"wisps": [Color(0.5, 1.0, 0.6), Vector3(0, 0.3, 0), 0.5, 1.5, 0.35, 5.0, 160],
		"ash": [Color(0.45, 0.42, 0.40), Vector3(0.3, -0.6, 0), 1.0, 2.5, 0.2, 5.0, 500],
	}[kind]
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = Vector3(45.0, 20.0, 45.0)
	mat.direction = cfg[1]
	mat.spread = 25.0
	mat.initial_velocity_min = cfg[2]
	mat.initial_velocity_max = cfg[3]
	mat.gravity = Vector3.ZERO
	mat.turbulence_enabled = kind == "wisps" or kind == "embers"
	_motes.process_material = mat
	_motes.amount = cfg[6]
	_motes.lifetime = cfg[5]
	_motes.visibility_aabb = AABB(Vector3(-60, -40, -60), Vector3(120, 80, 120))
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * float(cfg[4])
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_color = cfg[0]
	if kind != "ash" and kind != "snow":
		qm.emission_enabled = true
		qm.emission = cfg[0]
		qm.emission_energy_multiplier = 3.0
	quad.material = qm
	_motes.draw_pass_1 = quad


func _mix(key: String, d: float) -> Color:
	return (TOP[key] as Color).lerp(DEEP[key] as Color, d)


func _set_level(p: AudioStreamPlayer, linear: float) -> void:
	p.volume_db = linear_to_db(maxf(linear, 0.0001))


## For tests: depth as the atmosphere currently sees it.
func get_depth() -> float:
	return _depth
