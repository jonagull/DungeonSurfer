extends Node3D

## First-person hand and staff. Lives under the Camera3D and only shows in
## first person.
##
## The meshes are drawn without a depth test (see viewmodel.tscn), so pressing
## your face into a ramp never slices the staff in half. Render priority orders
## them instead: sleeve, then staff, then the hand on top so it reads as
## gripping.
##
## All motion is small and springy, a reaction to what you do: it lags the
## mouse, leans into strafes, bobs on foot, settles while surfing, and kicks on
## a cast.

## How far the rig lags behind mouse turns, and how fast it catches up.
@export var sway_amount := 0.012
@export var sway_max := 0.09
@export var sway_return := 9.0
## Roll into the strafe direction, degrees.
@export var strafe_tilt := 5.0
## Footstep bob while running, metres.
@export var bob_amount := 0.018
## Pulled back and down at top speed, metres. Reads as bracing.
@export var speed_tuck := 0.05
## Camera FOV the rig was positioned for. At wider FOVs the rig is scaled out
## so it keeps the same size on screen.
@export var base_fov := 78.0

## One rig per weapon. Only the active one is shown and animated.
@onready var _rigs := {"staff": $Rig as Node3D, "shotgun": $ShotgunRig as Node3D}
@onready var _glows := {
	"staff": $Rig/Staff/Crystal/Glow as OmniLight3D,
	"shotgun": $ShotgunRig/Gun/Glow as OmniLight3D,
}
@onready var _crystal: MeshInstance3D = $Rig/Staff/Crystal

var _player: SurfPlayer
var _camera: Camera3D
var _rest := {}
var _weapon := "staff"
var _rig: Node3D
var _glow: OmniLight3D
var _sway := Vector2.ZERO
var _last_yaw := 0.0
var _last_pitch := 0.0
var _bob := 0.0
var _kick := 0.0
var _tilt := 0.0
var _glow_mat: StandardMaterial3D
## Arcane shotgun parts built in code (see _build_shotgun).
var _rune_mat: StandardMaterial3D
var _flash: MeshInstance3D
var _flash_mat: StandardMaterial3D
## Ejected shells in flight: [mesh, velocity, spin, age].
var _shells: Array = []


func _ready() -> void:
	for w: String in _rigs:
		_rest[w] = (_rigs[w] as Node3D).transform
	_camera = get_parent() as Camera3D
	_glow_mat = (_crystal.material_override as StandardMaterial3D).duplicate()
	_crystal.material_override = _glow_mat
	_build_shotgun()
	set_weapon(_weapon)


func set_weapon(w: String) -> void:
	if not _rigs.has(w):
		return
	_weapon = w
	for key: String in _rigs:
		(_rigs[key] as Node3D).visible = key == w
	_rig = _rigs[w]
	_glow = _glows[w]
	_kick = 0.0


## Recoil when a shot leaves the weapon. The shotgun bucks harder.
func cast() -> void:
	_kick = 1.4 if _weapon == "shotgun" else 1.0
	if _weapon == "shotgun":
		_kick = 1.5
		_eject_shell()


## Viewmodel parts draw without a depth test, so their order on screen comes
## from render priority: back to front as seen from the eye. The glove is 4.
func _part_mat(color: Color, priority: int, glow := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.render_priority = priority
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.albedo_color = color
	m.roughness = 0.6
	if glow > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = glow
	return m


func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = at
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _tube(radius: float, length: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = length
	c.radial_segments = 8
	c.rings = 1
	return c


## The arcane shotgun: a stubby double barrel with a wooden stock and forend,
## violet rune bands and a rune on the receiver. Replaces the old tube-and-gems
## model from the scene, whose meshes are hidden (the hand and light stay).
func _build_shotgun() -> void:
	var gun := get_node_or_null("ShotgunRig/Gun") as Node3D
	if gun == null:
		return
	for n in ["Shaft", "Wrap", "Band1", "Barrel", "Band2", "Bell", "Gem1", "Gem2", "Gem3", "Focus"]:
		var old := gun.get_node_or_null(n) as Node3D
		if old != null:
			old.visible = false
	var wood := _part_mat(Color(0.36, 0.22, 0.12), 0)
	var wood_front := _part_mat(Color(0.42, 0.26, 0.14), 2)
	var steel := _part_mat(Color(0.2, 0.19, 0.23), 1)
	var dark := _part_mat(Color(0.13, 0.12, 0.15), 2)
	_rune_mat = _part_mat(Color(0.55, 0.22, 1.0), 3, 1.6)
	var side := PI * 0.5
	# Forend under the barrels, then the barrels on top of it.
	_part(gun, _box(Vector3(0.075, 0.05, 0.2)), wood, Vector3(0, -0.01, -0.3))
	for x in [-0.029, 0.029]:
		_part(gun, _tube(0.027, 0.5), steel, Vector3(x, 0.04, -0.33), Vector3(side, 0, 0))
	# A glowing rune rib along the top of the barrels, and a thin muzzle band.
	_part(gun, _box(Vector3(0.012, 0.012, 0.42)), _rune_mat, Vector3(0, 0.068, -0.34))
	_part(gun, _box(Vector3(0.118, 0.012, 0.014)), _rune_mat, Vector3(0, 0.07, -0.56))
	# Receiver, its rune, and the trigger guard.
	_part(gun, _box(Vector3(0.1, 0.1, 0.17)), dark, Vector3(0, 0.025, -0.02))
	_part(gun, _tube(0.026, 0.012), _rune_mat, Vector3(0.052, 0.03, -0.02), Vector3(0, 0, side))
	_part(gun, _tube(0.026, 0.012), _rune_mat, Vector3(-0.052, 0.03, -0.02), Vector3(0, 0, side))
	# Stock, angled down toward the shoulder.
	_part(gun, _box(Vector3(0.07, 0.1, 0.26)), wood_front, Vector3(0, -0.035, 0.17), Vector3(0.22, 0, 0))
	# Muzzle flash: hidden until a shot.
	var flash_mesh := SphereMesh.new()
	flash_mesh.radius = 0.09
	flash_mesh.height = 0.18
	flash_mesh.radial_segments = 8
	flash_mesh.rings = 4
	_flash_mat = _part_mat(Color(0.7, 0.4, 1.0), 3, 4.0)
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash = _part(gun, flash_mesh, _flash_mat, Vector3(0, 0.04, -0.64))
	_flash.visible = false


## A glowing shell spins out of the right side of the receiver.
func _eject_shell() -> void:
	var gun := get_node_or_null("ShotgunRig/Gun") as Node3D
	if gun == null:
		return
	var shell := MeshInstance3D.new()
	shell.mesh = _tube(0.014, 0.05)
	var m := _part_mat(Color(0.75, 0.45, 1.0), 3, 4.0)
	shell.material_override = m
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# In the rig's own space, so it flies out beside you however fast you go.
	var rig := gun.get_parent() as Node3D
	rig.add_child(shell)
	shell.position = gun.position + Vector3(0.06, 0.06, -0.02)
	var vel := Vector3(randf_range(1.2, 1.6), randf_range(1.0, 1.4), 0.3)
	_shells.append([shell, vel, Vector3(randf_range(8, 14), randf_range(-4, 4), randf_range(6, 12)), 0.0])
	if _shells.size() > 6:
		var old: Array = _shells.pop_front()
		(old[0] as Node).queue_free()


func _tick_shotgun_fx(delta: float) -> void:
	if _flash != null:
		_flash.visible = _weapon == "shotgun" and _kick > 1.05
		if _flash.visible:
			var f := (_kick - 1.05) / 0.45
			_flash.scale = Vector3(0.6 + 0.6 * f, 0.6 + 0.6 * f, 1.0 + 1.8 * f)
			_flash_mat.albedo_color.a = f
	if _rune_mat != null:
		_rune_mat.emission_energy_multiplier = 1.4 + 0.6 * sin(Time.get_ticks_msec() * 0.004) + 3.0 * _kick
	var g := Vector3(0, -6.0, 0)
	for i in range(_shells.size() - 1, -1, -1):
		var s: Array = _shells[i]
		var mesh := s[0] as MeshInstance3D
		s[3] = float(s[3]) + delta
		if not is_instance_valid(mesh) or float(s[3]) > 0.7:
			if is_instance_valid(mesh):
				mesh.queue_free()
			_shells.remove_at(i)
			continue
		s[1] = (s[1] as Vector3) + g * delta
		mesh.position += (s[1] as Vector3) * delta
		var spin: Vector3 = s[2]
		mesh.rotate_object_local(Vector3.RIGHT, spin.x * delta)
		mesh.rotate_object_local(Vector3.FORWARD, spin.z * delta)
		(mesh.material_override as StandardMaterial3D).albedo_color.a = 1.0 - float(s[3]) / 0.7


func _process(delta: float) -> void:
	if not visible:
		return
	if _player == null:
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return
		_last_yaw = _player.global_rotation.y
		_last_pitch = _camera.global_rotation.x if _camera != null else 0.0

	# Sway: lag opposite to how far the view turned this frame.
	var yaw := _player.global_rotation.y
	var pitch := _camera.global_rotation.x if _camera != null else 0.0
	var d_yaw := wrapf(yaw - _last_yaw, -PI, PI)
	var d_pitch := pitch - _last_pitch
	_last_yaw = yaw
	_last_pitch = pitch
	# Turn rate in rad/s -> how far the rig trails behind it.
	var target := (Vector2(d_yaw, d_pitch) / maxf(delta, 0.001) * sway_amount).limit_length(sway_max)
	_sway = _sway.lerp(target, 1.0 - exp(-sway_return * delta))

	var speed := _player.get_horizontal_speed()
	var t := clampf(speed / 40.0, 0.0, 1.0)
	var grounded := _player.is_on_floor()
	var strafe := Input.get_axis("move_left", "move_right")

	if grounded and speed > 0.5:
		_bob += delta * clampf(speed, 0.0, 12.0) * 1.4
	var bob_amp := bob_amount * clampf(speed / 7.0, 0.0, 1.0) if grounded else 0.0
	var bob := Vector3(cos(_bob) * bob_amp * 0.6, -absf(sin(_bob)) * bob_amp, 0.0)
	# Slow breathing when nothing else is moving it.
	var breathe := sin(Time.get_ticks_msec() * 0.0018) * 0.004

	_tilt = lerpf(_tilt, deg_to_rad(-strafe_tilt * strafe), 1.0 - exp(-8.0 * delta))
	_kick = maxf(_kick - delta * 6.0, 0.0)
	_tick_shotgun_fx(delta)
	var kick := _kick * _kick

	var offset := Vector3(_sway.x, -_sway.y, 0.0) + bob \
		+ Vector3(0.0, breathe - speed_tuck * t - (0.0 if _weapon == "shotgun" else 0.03 * kick),
			speed_tuck * t + (0.07 * _kick if _weapon == "shotgun" else 0.09 * kick))
	var rest: Transform3D = _rest[_weapon]
	# The staff dips on a cast; the shotgun bucks muzzle-up and back.
	var pitch_kick := 0.2 * _kick if _weapon == "shotgun" else -0.35 * kick
	var b := rest.basis \
		.rotated(Vector3.FORWARD, _tilt + _sway.x * 2.0) \
		.rotated(Vector3.RIGHT, pitch_kick + _sway.y * 1.5)
	_rig.transform = Transform3D(b, rest.origin + offset)

	# Keep the same size on screen as the speed FOV widens.
	if _camera != null:
		var k := tan(deg_to_rad(_camera.fov) * 0.5) / tan(deg_to_rad(base_fov) * 0.5)
		scale = Vector3.ONE * k

	# Crystal flares on a cast and glows brighter the faster you go.
	_glow_mat.emission_energy_multiplier = 2.0 + 1.5 * t + 6.0 * _kick
	_glow.light_energy = 0.5 + 0.6 * t + 3.0 * _kick
