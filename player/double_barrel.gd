extends Node3D
class_name DoubleBarrel

## The arcane double barrel, first person: model and animation, built in code
## from low-poly parts and flat shaded (Doom 3 shapes, chunky and few
## polygons). Gun space: -Z is forward, +Y up, metres.
##
## One barrel per click, left then right. After the second the reload plays
## by itself: lever flick, barrels drop on the hinge, spent shells kick out
## past your shoulder, the off hand brings two fresh ones up and thumbs them
## in, a wrist flick snaps it shut. The two gems on the receiver are the ammo
## readout: lit = loaded.
##
## Everything is a pure function of time (`_pose`), so tools/gun_shots.gd can
## render any moment of it.

const LIT := preload("res://player/viewmodel.gdshader")
const GLOW := preload("res://player/viewmodel_glow.gdshader")

const RUNE := Color(0.62, 0.3, 1.0)
const HINGE := Vector3(0.0, -0.03, -0.03)
## Chamber axes in barrel space.
const BORE_Y := 0.042
const BORE_X := [-0.024, 0.024]
const OPEN_ANGLE := -0.7

## How the gun turns and moves to show you its breech while reloading.
@export var reload_turn := Vector3(0.4, 0.85, 0.15)
@export var reload_shift := Vector3(-0.15, 0.06, -0.12)

## Chambers: true = a live shell sits in it.
var loaded := [true, true]

var _barrels: Node3D
var _lever: Node3D
var _hand: Node3D
var _held: Node3D
## Off-hand forearm: a separate mesh stretched from the wrist back to the
## shoulder each frame, so it never swings out across the screen.
var _arm: MeshInstance3D
var _arm_cuff: MeshInstance3D
const SHOULDER := Vector3(-0.42, -0.36, 0.4)
const WRIST := Vector3(-0.005, -0.012, 0.045)
## The hand relative to the shells it holds: on their far side, palm facing
## them, so the shells stay in view as they slide in.
var _grip := Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0.058, 0.0, -0.03))
var _rims: Array[Node3D] = []
var _lamps: Array[ShaderMaterial] = []
var _flashes: Array[MeshInstance3D] = []
var _flash_mat: ShaderMaterial
var _rib_mat: ShaderMaterial
var _rune_mat: ShaderMaterial
## Momentum magic, 0..1, set every frame from the player's speed: the runes
## and the rib glow hotter and the gun lights its surroundings.
var charge := 0.0
var _glow := 0.0
var _aura_mat: ShaderMaterial
var _aura: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _trigger: Node3D

## Recoil spring: x is how far the gun is shoved (0 at rest), v its speed.
var _kx := 0.0
var _kv := 0.0
var _kick_side := 0
var _flash_t := [1.0, 1.0]
## Seconds into the reload, or -1.
var _rt := -1.0
var _rlen := 0.85
var _ejected := false
var _seated := false
var _snapped := false
## Spent shells in flight: [node, velocity, spin, age].
var _spent: Array = []
var _mats := {}

var _hand_rest := Transform3D()
## Where the gun sits in the rig, and its resting angle.
var _rest := Transform3D()
var _rest_rot := Vector3.ZERO


func _ready() -> void:
	_rest = transform
	_rest_rot = rotation
	_build()
	_pose(-1.0)


## Fire one barrel: 0 = left, 1 = right.
func fire(barrel: int) -> void:
	_kick_side = barrel
	_kv += 9.0
	_flash_t[barrel] = 0.0
	loaded[barrel] = false
	_update_lamps()


## Play the reload over `seconds`. Called when the second barrel goes.
func reload(seconds: float) -> void:
	_rlen = maxf(seconds, 0.3)
	_rt = 0.0
	_ejected = false
	_seated = false
	_snapped = false


## Back to both barrels loaded, no animation (weapon switch, respawn).
func reset() -> void:
	loaded = [true, true]
	_rt = -1.0
	_kx = 0.0
	_kv = 0.0
	_update_lamps()
	for r in _rims:
		r.visible = true
	_held.visible = false
	_pose(-1.0)


func is_reloading() -> bool:
	return _rt >= 0.0


## Where shots and tracers come out, in world space.
func muzzle() -> Vector3:
	return _barrels.to_global(Vector3(0.0, BORE_Y, -0.58))


func _process(delta: float) -> void:
	# Recoil: a stiff, slightly underdamped spring. Kicks hard, settles in
	# about a tenth of a second with a small rebound.
	var a := -520.0 * _kx - 34.0 * _kv
	_kv += a * delta
	_kx += _kv * delta
	for i in 2:
		_flash_t[i] = float(_flash_t[i]) + delta
	if _rt >= 0.0:
		_rt += delta
		var u := _rt / _rlen
		if u >= 0.24 and not _ejected:
			_ejected = true
			_eject()
		if u >= 0.68 and not _seated:
			_seated = true
			loaded = [true, true]
			for r in _rims:
				r.visible = true
			_held.visible = false
			_update_lamps()
			Sfx.play(self, "shell", -2.0, 0.75)
		if u >= 0.84 and not _snapped:
			_snapped = true
			_kv -= 5.0
			Sfx.play(self, "smack", -8.0, 2.4)
		if u >= 1.0:
			_rt = -1.0
	_pose(_rt / _rlen if _rt >= 0.0 else -1.0)
	_tick_spent(delta)


## The whole rig at reload progress `u` (0..1, or -1 when not reloading).
func _pose(u: float) -> void:
	var k := _kx
	var roll := (0.06 if _kick_side == 0 else -0.06) * k
	var open := 0.0
	var tilt := 0.0
	var lever := 0.0
	if u >= 0.0:
		lever = _ramp(u, 0.0, 0.07) * (1.0 - _ramp(u, 0.84, 0.9))
		open = OPEN_ANGLE * _back(_ramp(u, 0.03, 0.2)) * (1.0 - _ease_in(_ramp(u, 0.78, 0.86)))
		tilt = _ease_out(_ramp(u, 0.0, 0.22)) * (1.0 - _ease_io(_ramp(u, 0.8, 1.0)))
		# A shake as the shells kick out, and as they seat.
		var jolt := sin(_ramp(u, 0.24, 0.34) * PI) * 0.4 + sin(_ramp(u, 0.6, 0.7) * PI) * 0.25
		k += jolt * 0.15
	# Muzzle climbs, gun shoves back into the shoulder, rolls to the barrel's
	# side. While reloading it tips its breech up toward you and leans left.
	position = _rest.origin + reload_shift * tilt + Vector3(0, -0.01 * k, 0.08 * k)
	rotation = _rest_rot + reload_turn * tilt + Vector3(0.22 * k, 0, roll)
	_barrels.rotation.x = open
	_lever.rotation.y = -0.7 * lever
	_trigger.rotation.x = 0.5 * clampf(k * 3.0, 0.0, 1.0)
	_pose_hand(u)
	# Flashes: a bright stretched bloom per barrel, gone in 60 ms.
	var any := 0.0
	for i in 2:
		var f := 1.0 - clampf(float(_flash_t[i]) / 0.06, 0.0, 1.0)
		_flashes[i].visible = f > 0.0
		_flashes[i].scale = Vector3(0.7 + 0.5 * f, 0.7 + 0.5 * f, 0.6 + 1.6 * f)
		any = maxf(any, f)
	_flash_mat.set_shader_parameter("energy", 3.0 * any)
	# Charge eases in and out so a speed dip does not flicker the glow, then
	# shimmers a little at full power so it looks alive.
	_glow = lerpf(_glow, charge, 0.1)
	var hum := _glow * (0.85 + 0.15 * sin(Time.get_ticks_msec() * 0.025))
	var hot := RUNE.lerp(Color(0.95, 0.6, 1.0), _glow * 0.5)
	_light.light_energy = 6.0 * any + 3.0 * hum
	_aura_mat.set_shader_parameter("energy", 0.9 * hum)
	for a in _aura:
		a.visible = hum > 0.03
	_rune_mat.set_shader_parameter("emission_energy", 3.0 + 5.0 * hum)
	_rune_mat.set_shader_parameter("emission", hot)
	_rib_mat.set_shader_parameter("emission", hot)
	_rib_mat.set_shader_parameter("emission_energy", 2.0 + 6.0 * any + 4.0 * hum
		+ (5.0 * sin(_ramp(u, 0.84, 0.95) * PI) if u >= 0.0 else 0.0))


## Off hand: on the forend, then down out of view, back up with two shells,
## thumbs them in, and returns. Keyed in gun space; the loading leg is keyed
## along the open chambers' axis so the shells slide straight in.
func _pose_hand(u: float) -> void:
	if u < 0.0:
		_hand.transform = _hand_rest
		_held.visible = false
		_stretch_arm()
		return
	var pocket := Transform3D(_hand_rest.basis.rotated(Vector3.RIGHT, 0.9),
		_hand_rest.origin + Vector3(-0.1, -0.24, 0.16))
	# Loading leg, keyed by where the shells must be: on the bore axis behind
	# the open breech, sliding in. The hand follows from its grip on them.
	var b := _barrels.transform
	var seat := 0.006 + 0.13 * (1.0 - _ease_io(_ramp(u, 0.56, 0.68)))
	var load := b * Transform3D(Basis(), Vector3(0.0, BORE_Y, seat)) * _grip
	var t: Transform3D
	if u < 0.12:
		t = _hand_rest
	elif u < 0.3:
		t = _hand_rest.interpolate_with(pocket, _ease_in(_ramp(u, 0.12, 0.3)))
	elif u < 0.56:
		t = pocket.interpolate_with(load, _ease_out(_ramp(u, 0.3, 0.56)))
	elif u < 0.7:
		t = load
	else:
		var gone := load.translated(Vector3(-0.05, -0.05, 0.06))
		t = load.interpolate_with(gone, _ease_in(_ramp(u, 0.7, 0.78))) if u < 0.78 \
			else gone.interpolate_with(_hand_rest, _ease_out(_ramp(u, 0.78, 0.95)))
	_hand.transform = t
	_held.visible = u >= 0.3 and u < 0.68
	_stretch_arm()


func _stretch_arm() -> void:
	var wrist := _hand.transform * WRIST
	# The shoulder is on your body, not on the gun: fixed in the rig, so it
	# stays put however the gun turns.
	var d := transform.affine_inverse() * (_rest * SHOULDER) - wrist
	var along := Basis(Quaternion(Vector3.UP, d.normalized()))
	_arm.transform = Transform3D(along * Basis.from_scale(Vector3(1, d.length() / 0.42, 1)),
		wrist + d * 0.5)
	_arm_cuff.transform = Transform3D(along, wrist + d.normalized() * 0.02)


func _eject() -> void:
	Sfx.play(self, "shell", 0.0, randf_range(1.2, 1.4))
	Sfx.play(self, "shell", -3.0, randf_range(1.5, 1.7))
	var rig := get_parent() as Node3D
	for i in 2:
		_rims[i].visible = false
		var s := _shell(false)
		rig.add_child(s)
		s.global_transform = _rims[i].global_transform
		var vel := rig.global_basis.inverse() * (_barrels.global_basis * Vector3(0.0, 0.3, 1.0)).normalized() * 2.2
		vel += Vector3(randf_range(-0.3, 0.3) + (0.4 if i == 1 else -0.2), 1.4, 0.0)
		_spent.append([s, vel, Vector3(randf_range(9, 15), randf_range(-4, 4), randf_range(-6, 6)), 0.0])


func _tick_spent(delta: float) -> void:
	for i in range(_spent.size() - 1, -1, -1):
		var e: Array = _spent[i]
		var n := e[0] as Node3D
		e[3] = float(e[3]) + delta
		if not is_instance_valid(n) or float(e[3]) > 0.6:
			if is_instance_valid(n):
				n.queue_free()
			_spent.remove_at(i)
			continue
		e[1] = (e[1] as Vector3) + Vector3(0, -7.0, 0) * delta
		n.position += (e[1] as Vector3) * delta
		var spin: Vector3 = e[2]
		n.rotate_object_local(Vector3.RIGHT, spin.x * delta)
		n.rotate_object_local(Vector3.UP, spin.y * delta)
		n.scale = Vector3.ONE * (1.0 - maxf(float(e[3]) - 0.45, 0.0) / 0.15)


func _update_lamps() -> void:
	for i in 2:
		_lamps[i].set_shader_parameter("emission_energy", 5.0 if loaded[i] else 0.0)
		_lamps[i].set_shader_parameter("albedo", RUNE if loaded[i] else Color(0.12, 0.1, 0.14))


# --- model -------------------------------------------------------------------

func _build() -> void:
	var steel := _mat(Color(0.42, 0.42, 0.48), 0.4, 0.35)
	var dark := _mat(Color(0.2, 0.19, 0.23), 0.55, 0.3)
	var black := _mat(Color(0.02, 0.02, 0.025), 1.0, 0.0)
	var wood := _mat(Color(0.4, 0.23, 0.12), 0.85, 0.0)
	var wood_dark := _mat(Color(0.2, 0.11, 0.06), 0.9, 0.0)
	var brass := _mat(Color(0.85, 0.62, 0.28), 0.35, 0.5)
	var rune := _mat(RUNE, 0.3, 0.0, RUNE, 3.0, true)
	_rune_mat = rune
	var glove := _mat(Color(0.24, 0.15, 0.1), 0.85, 0.0)
	var robe := _mat(Color(0.26, 0.2, 0.5), 0.9, 0.0)
	var cuff := _mat(Color(0.85, 0.66, 0.28), 0.35, 0.8)
	_rib_mat = _mat(RUNE, 0.3, 0.0, RUNE, 2.0, true)

	# Receiver: a chunky block with a narrower top strap, side plates with a
	# glowing glyph each, the top lever, the hinge pin, and the ammo gems.
	_box(self, Vector3(0.09, 0.08, 0.16), Vector3(0, 0, 0.05), dark)
	_box(self, Vector3(0.056, 0.014, 0.15), Vector3(0, 0.046, 0.055), steel)
	for sx in [-1.0, 1.0]:
		_box(self, Vector3(0.006, 0.064, 0.13), Vector3(sx * 0.047, -0.002, 0.05), steel)
		_box(self, Vector3(0.004, 0.026, 0.026), Vector3(sx * 0.0505, 0.0, 0.045), rune, Vector3(0, 0, PI * 0.25))
		_box(self, Vector3(0.004, 0.006, 0.05), Vector3(sx * 0.0505, -0.024, 0.06), rune)
	_cyl(self, 0.013, 0.104, Vector3(0, -0.03, -0.03), steel, Vector3(0, 0, PI * 0.5), 6)
	_lever = Node3D.new()
	_lever.position = Vector3(0, 0.055, 0.11)
	add_child(_lever)
	_box(_lever, Vector3(0.018, 0.01, 0.07), Vector3(0.01, 0, -0.025), steel, Vector3(0, -0.25, 0))
	_box(_lever, Vector3(0.02, 0.012, 0.016), Vector3(0.022, 0.002, -0.058), dark)
	for i in 2:
		var lamp := _mat(RUNE, 0.2, 0.0, RUNE, 5.0, true)
		_lamps.append(lamp)
		_box(self, Vector3(0.012, 0.012, 0.012), Vector3(BORE_X[i] * 0.8, 0.056, 0.035), lamp,
			Vector3(PI * 0.25, 0, PI * 0.25))
	# Trigger guard and trigger.
	_box(self, Vector3(0.014, 0.008, 0.1), Vector3(0, -0.078, 0.07), dark)
	_box(self, Vector3(0.014, 0.04, 0.01), Vector3(0, -0.058, 0.02), dark)
	_trigger = Node3D.new()
	_trigger.position = Vector3(0, -0.04, 0.05)
	add_child(_trigger)
	_box(_trigger, Vector3(0.007, 0.032, 0.008), Vector3(0, -0.016, 0.004), steel, Vector3(0.25, 0, 0))
	# Pistol grip and stock, toward the shoulder.
	_box(self, Vector3(0.05, 0.13, 0.066), Vector3(0, -0.085, 0.165), wood, Vector3(-0.38, 0, 0))
	_box(self, Vector3(0.054, 0.016, 0.07), Vector3(0, -0.146, 0.19), dark, Vector3(-0.38, 0, 0))
	# Sawn off: the grip ends in a heavy steel cap with a rune.
	_box(self, Vector3(0.06, 0.05, 0.03), Vector3(0, -0.012, 0.145), dark)
	_box(self, Vector3(0.004, 0.02, 0.02), Vector3(0, 0.016, 0.155), rune, Vector3(0, 0, PI * 0.25))

	# Barrels pivot on the hinge pin.
	_barrels = Node3D.new()
	_barrels.position = HINGE
	add_child(_barrels)
	for x: float in BORE_X:
		_cyl(_barrels, 0.021, 0.55, Vector3(x, BORE_Y, -0.275), steel, Vector3(PI * 0.5, 0, 0), 8)
		_cyl(_barrels, 0.0145, 0.006, Vector3(x, BORE_Y, -0.5515), black, Vector3(PI * 0.5, 0, 0), 8)
		# Shell rims, seen in the breech when it is open.
		var rim := Node3D.new()
		rim.position = Vector3(x, BORE_Y, 0.006)
		_barrels.add_child(rim)
		_cyl(rim, 0.02, 0.007, Vector3(0, 0, -0.0035), brass, Vector3(PI * 0.5, 0, 0), 8)
		_cyl(rim, 0.007, 0.008, Vector3(0, 0, -0.003), rune, Vector3(PI * 0.5, 0, 0), 6)
		_rims.append(rim)
	# Breech block, bands, muzzle block, rib with its rune channel, forend.
	_box(_barrels, Vector3(0.094, 0.052, 0.034), Vector3(0, BORE_Y, -0.02), steel)
	_box(_barrels, Vector3(0.026, 0.03, 0.034), Vector3(0, 0.01, -0.02), dark)
	for z in [-0.21, -0.39]:
		_box(_barrels, Vector3(0.1, 0.054, 0.014), Vector3(0, BORE_Y, z), dark)
		for sx in [-1.0, 1.0]:
			_box(_barrels, Vector3(0.004, 0.014, 0.008), Vector3(sx * 0.0505, BORE_Y, z), rune)
	_box(_barrels, Vector3(0.098, 0.054, 0.03), Vector3(0, BORE_Y, -0.535), dark)
	_box(_barrels, Vector3(0.07, 0.004, 0.004), Vector3(0, BORE_Y + 0.025, -0.552), rune)
	_box(_barrels, Vector3(0.016, 0.01, 0.5), Vector3(0, 0.068, -0.29), dark)
	_box(_barrels, Vector3(0.005, 0.004, 0.46), Vector3(0, 0.0745, -0.29), _rib_mat)
	_box(_barrels, Vector3(0.066, 0.042, 0.22), Vector3(0, 0.006, -0.17), wood)
	_box(_barrels, Vector3(0.07, 0.01, 0.2), Vector3(0, -0.012, -0.17), wood_dark)
	# Flashes and their light.
	_flash_mat = ShaderMaterial.new()
	_flash_mat.shader = GLOW
	_flash_mat.set_shader_parameter("color", Color(0.75, 0.45, 1.0))
	var bloom := SphereMesh.new()
	bloom.radius = 0.06
	bloom.height = 0.12
	bloom.radial_segments = 8
	bloom.rings = 4
	for x: float in BORE_X:
		var f := MeshInstance3D.new()
		f.mesh = bloom
		f.material_override = _flash_mat
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		f.position = Vector3(x, BORE_Y, -0.62)
		f.visible = false
		_barrels.add_child(f)
		_flashes.append(f)
	# Charge aura: a soft additive sleeve over each barrel and a pilot flame
	# at each muzzle, brightening with speed.
	_aura_mat = ShaderMaterial.new()
	_aura_mat.shader = GLOW
	_aura_mat.set_shader_parameter("color", Color(0.65, 0.3, 1.0))
	var sleeve := CylinderMesh.new()
	sleeve.top_radius = 0.032
	sleeve.bottom_radius = 0.032
	sleeve.height = 0.56
	sleeve.radial_segments = 8
	sleeve.rings = 1
	for x: float in BORE_X:
		for part in [[sleeve, Vector3(x, BORE_Y, -0.28), Vector3(PI * 0.5, 0, 0), Vector3.ONE],
				[bloom, Vector3(x, BORE_Y, -0.585), Vector3.ZERO, Vector3(0.45, 0.45, 0.7)]]:
			var a := MeshInstance3D.new()
			a.mesh = part[0]
			a.material_override = _aura_mat
			a.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			a.position = part[1]
			a.rotation = part[2]
			a.scale = part[3]
			a.visible = false
			_barrels.add_child(a)
			_aura.append(a)
	_light = OmniLight3D.new()
	_light.light_color = Color(0.7, 0.45, 1.0)
	_light.omni_range = 9.0
	_light.light_energy = 0.0
	_light.position = Vector3(0, BORE_Y, -0.7)
	_barrels.add_child(_light)

	# Right hand on the grip: glove round it, trigger finger, thumb over the
	# top, sleeve back out of frame.
	_box(self, Vector3(0.064, 0.075, 0.08), Vector3(0.004, -0.095, 0.17), glove, Vector3(-0.38, 0, 0))
	_box(self, Vector3(0.05, 0.06, 0.03), Vector3(0.006, -0.1, 0.12), glove, Vector3(-0.38, 0, 0))
	_box(self, Vector3(0.016, 0.016, 0.055), Vector3(-0.028, -0.04, 0.13), glove, Vector3(0.2, 0.3, 0))
	_box(self, Vector3(0.012, 0.012, 0.04), Vector3(0.008, -0.05, 0.075), glove, Vector3(0.6, 0, 0))
	_sleeve(self, Vector3(0.01, -0.14, 0.22), Vector3(0.35, -0.55, 0.75), robe, cuff)

	# Off hand. Palm up under the forend at rest; fingers curl round its
	# right side, thumb up the left. Holds two shells while reloading.
	_hand = Node3D.new()
	add_child(_hand)
	_box(_hand, Vector3(0.056, 0.026, 0.08), Vector3.ZERO, glove)
	_box(_hand, Vector3(0.016, 0.05, 0.072), Vector3(-0.034, 0.024, -0.005), glove, Vector3(0, 0, 0.25))
	_box(_hand, Vector3(0.012, 0.016, 0.06), Vector3(-0.026, 0.052, -0.005), glove, Vector3(0, 0, -0.6))
	_box(_hand, Vector3(0.014, 0.045, 0.02), Vector3(0.034, 0.02, -0.02), glove, Vector3(0, 0, -0.3))
	_arm = _cyl(self, 0.034, 0.42, Vector3.ZERO, robe, Vector3.ZERO, 6)
	_arm_cuff = _cyl(self, 0.037, 0.018, Vector3.ZERO, cuff, Vector3.ZERO, 6)
	_held = Node3D.new()
	_hand.add_child(_held)
	_held.transform = _grip.affine_inverse()
	for x: float in BORE_X:
		var s := _shell(true)
		s.position = Vector3(x, 0.0, 0.0)
		_held.add_child(s)
	_held.visible = false
	# Under the forend: forend bottom sits at y = -0.042 in gun space.
	_hand_rest = Transform3D(Basis(), Vector3(0.0, -0.058, -0.2))
	_update_lamps()


## A shell, base at the origin, hull toward -Z. Live shells glow.
func _shell(live: bool) -> Node3D:
	var n := Node3D.new()
	var hull := _mat(Color(0.3, 0.16, 0.5) if live else Color(0.14, 0.1, 0.18), 0.4, 0.2,
		RUNE, 1.5 if live else 0.0)
	_cyl(n, 0.0195, 0.062, Vector3(0, 0, -0.035), hull, Vector3(PI * 0.5, 0, 0), 8)
	_cyl(n, 0.021, 0.01, Vector3(0, 0, -0.002), _mat(Color(0.75, 0.55, 0.25), 0.3, 0.9), Vector3(PI * 0.5, 0, 0), 8)
	return n


func _sleeve(parent: Node3D, at: Vector3, dir: Vector3, robe: Material, cuff: Material) -> void:
	var d := dir.normalized()
	var along := Basis(Quaternion(Vector3.UP, d))
	var arm := _cyl(parent, 0.042, 0.42, at + d * 0.23, robe, Vector3.ZERO, 6)
	arm.basis = along
	var band := _cyl(parent, 0.045, 0.02, at + d * 0.03, cuff, Vector3.ZERO, 6)
	band.basis = along


func _mat(color: Color, rough: float, metal: float, glow := Color.BLACK, energy := 0.0,
		unique := false) -> ShaderMaterial:
	var key := [color, rough, metal, glow, energy]
	if not unique and _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = LIT
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("roughness", rough)
	m.set_shader_parameter("metallic", metal)
	m.set_shader_parameter("emission", glow)
	m.set_shader_parameter("emission_energy", energy)
	if not unique:
		_mats[key] = m
	return m


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _add(parent, b, at, mat, rot)


func _cyl(parent: Node3D, radius: float, length: float, at: Vector3, mat: Material,
		rot := Vector3.ZERO, sides := 8) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = sides
	c.rings = 1
	return _add(parent, c, at, mat, rot)


func _add(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


static func _ramp(u: float, a: float, b: float) -> float:
	return clampf((u - a) / (b - a), 0.0, 1.0)


static func _ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - k, 3.0)


static func _ease_in(k: float) -> float:
	return k * k * k


static func _ease_io(k: float) -> float:
	return 4.0 * k * k * k if k < 0.5 else 1.0 - pow(-2.0 * k + 2.0, 3.0) * 0.5


## Overshoots a little and settles: the barrels swing past open and drop back.
static func _back(k: float) -> float:
	var c := 1.7
	return 1.0 + (c + 1.0) * pow(k - 1.0, 3.0) + c * pow(k - 1.0, 2.0)
