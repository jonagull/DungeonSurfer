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
var _weapon := "sword"
var _rig: Node3D
var _glow: OmniLight3D
var _sway := Vector2.ZERO
var _last_yaw := 0.0
var _last_pitch := 0.0
var _bob := 0.0
var _kick := 0.0
var _tilt := 0.0
var _glow_mat: StandardMaterial3D
## The double barrel, model and animation (player/double_barrel.gd).
var _db: DoubleBarrel
var _slash_side := 1.0
var _rune_mat: StandardMaterial3D


func _ready() -> void:
	for w: String in _rigs:
		_rest[w] = (_rigs[w] as Node3D).transform
	_camera = get_parent() as Camera3D
	_glow_mat = (_crystal.material_override as StandardMaterial3D).duplicate()
	_crystal.material_override = _glow_mat
	_build_shotgun()
	_build_sword()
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
	if w == "shotgun" and _db != null:
		_db.reset()


## The sword swings: a big sideways sweep, then back to guard.
func slash() -> void:
	_kick = 1.0
	_slash_side = -_slash_side


## Recoil when a staff bolt leaves.
func cast() -> void:
	_kick = 1.0


## One barrel goes. `reload_seconds` > 0 when that was the last shell.
func fire_barrel(barrel: int, reload_seconds: float) -> void:
	_db.fire(barrel)
	if reload_seconds > 0.0:
		_db.reload(reload_seconds)


func shotgun_muzzle() -> Vector3:
	return _db.muzzle()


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


## The double barrel replaces the old scene meshes under ShotgunRig: they are
## hidden, and the rig keeps doing the sway, bob and tuck.
func _build_shotgun() -> void:
	var rig := get_node("ShotgunRig") as Node3D
	var gun := rig.get_node("Gun") as Node3D
	for n in rig.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).visible = false
	(gun.get_node("Glow") as OmniLight3D).visible = false
	_db = DoubleBarrel.new()
	# Closer and bigger in frame than the old gun, angled a touch inward.
	_db.position = Vector3(-0.16, 0.12, 0.25)
	_db.rotation = Vector3(0.04, 0.16, -0.04)
	rig.add_child(_db)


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
	if _db != null:
		_db.charge = _player.shotgun_charge()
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
		+ Vector3(0.0, breathe - speed_tuck * t - (0.0 if _weapon == "shotgun" else 0.03 * kick),
			speed_tuck * t + (0.07 * _kick if _weapon == "shotgun" else 0.09 * kick))
	var rest: Transform3D = _rest[_weapon]
	# The staff dips on a cast; the shotgun bucks muzzle-up and back.
	var pitch_kick := 0.2 * _kick if _weapon == "shotgun" else -0.35 * kick
	var b := rest.basis \
		.rotated(Vector3.FORWARD, _tilt + _sway.x * 2.0) \
		.rotated(Vector3.RIGHT, pitch_kick + _sway.y * 1.5)
	if _weapon == "sword":
		# A slash: the blade sweeps across the screen, alternating sides.
		var sweep := sin(_kick * PI) * 1.4 * _slash_side
		b = rest.basis.rotated(Vector3.FORWARD, _tilt + _sway.x * 2.0 + sweep) \
			.rotated(Vector3.UP, sweep * 0.6).rotated(Vector3.RIGHT, _sway.y * 1.5 - 0.5 * _kick)
		offset.x += -0.25 * sin(_kick * PI) * _slash_side
		if _rune_mat != null:
			# Runes burn brighter with your flow.
			_rune_mat.emission_energy_multiplier = 1.5 + 4.0 * t + 6.0 * _kick
	_rig.transform = Transform3D(b, rest.origin + offset)

	# Keep the same size on screen as the speed FOV widens.
	if _camera != null:
		var k := tan(deg_to_rad(_camera.fov) * 0.5) / tan(deg_to_rad(base_fov) * 0.5)
		scale = Vector3.ONE * k

	# Crystal flares on a cast and glows brighter the faster you go.
	_glow_mat.emission_energy_multiplier = 2.0 + 1.5 * t + 6.0 * _kick
	_glow.light_energy = 0.5 + 0.6 * t + 3.0 * _kick


## The Arcane Greatsword: a pale blade with violet runes, gold crossguard,
## wrapped grip. Built here rather than in the scene, like the shotgun.
func _build_sword() -> void:
	var rig := Node3D.new()
	rig.name = "SwordRig"
	rig.transform = Transform3D(Basis.from_euler(Vector3(0.35, 0.3, -0.6)).scaled(Vector3.ONE * 0.62),
		Vector3(0.46, -0.44, -0.8))
	add_child(rig)
	var blade := _part_mat(Color(0.93, 0.89, 1.0), 2, 0.6)
	var edge := _part_mat(Color(0.82, 0.74, 0.96), 2, 0.4)
	var gold := _part_mat(Color(0.95, 0.75, 0.35), 3)
	var grip := _part_mat(Color(0.27, 0.2, 0.12), 3)
	_rune_mat = _part_mat(Color(0.7, 0.5, 0.95), 3, 2.0)
	_part(rig, _box(Vector3(0.07, 1.25, 0.018)), blade, Vector3(0, 0.75, 0))
	_part(rig, _box(Vector3(0.02, 1.25, 0.024)), edge, Vector3(0.03, 0.75, 0))
	var tip := CylinderMesh.new()
	tip.top_radius = 0.0
	tip.bottom_radius = 0.05
	tip.height = 0.16
	tip.radial_segments = 4
	_part(rig, tip, blade, Vector3(0, 1.45, 0))
	for i in 4:
		_part(rig, _box(Vector3(0.022, 0.08, 0.026)), _rune_mat, Vector3(0, 0.3 + i * 0.28, 0))
	_part(rig, _box(Vector3(0.36, 0.05, 0.06)), gold, Vector3(0, 0.12, 0))
	_part(rig, _tube(0.03, 0.26), grip, Vector3(0, -0.04, 0))
	var pommel := SphereMesh.new()
	pommel.radius = 0.045
	pommel.height = 0.09
	_part(rig, pommel, gold, Vector3(0, -0.2, 0))
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.7, 0.5, 1.0)
	glow.light_energy = 0.6
	glow.omni_range = 2.5
	glow.position = Vector3(0, 0.8, 0)
	rig.add_child(glow)
	_rigs["sword"] = rig
	_rest["sword"] = rig.transform
	_glows["sword"] = glow
	rig.visible = false
