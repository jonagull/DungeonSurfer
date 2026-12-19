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


func _ready() -> void:
	for w: String in _rigs:
		_rest[w] = (_rigs[w] as Node3D).transform
	_camera = get_parent() as Camera3D
	_glow_mat = (_crystal.material_override as StandardMaterial3D).duplicate()
	_crystal.material_override = _glow_mat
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
	var kick := _kick * _kick

	var offset := Vector3(_sway.x, -_sway.y, 0.0) + bob \
		+ Vector3(0.0, breathe - speed_tuck * t - 0.03 * kick, speed_tuck * t + 0.09 * kick)
	var rest: Transform3D = _rest[_weapon]
	var b := rest.basis \
		.rotated(Vector3.FORWARD, _tilt + _sway.x * 2.0) \
		.rotated(Vector3.RIGHT, -0.35 * kick + _sway.y * 1.5)
	_rig.transform = Transform3D(b, rest.origin + offset)

	# Keep the same size on screen as the speed FOV widens.
	if _camera != null:
		var k := tan(deg_to_rad(_camera.fov) * 0.5) / tan(deg_to_rad(base_fov) * 0.5)
		scale = Vector3.ONE * k

	# Crystal flares on a cast and glows brighter the faster you go.
	_glow_mat.emission_energy_multiplier = 2.0 + 1.5 * t + 6.0 * _kick
	_glow.light_energy = 0.5 + 0.6 * t + 3.0 * _kick
