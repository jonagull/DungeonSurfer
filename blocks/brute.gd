extends StaticBody3D
class_name Brute

## A slab of muscle with a pea head and a spiked club, planted on pads and
## arenas from Depth 4. It winds up (club raised, eyes flaring) and slams the
## ground: a shockwave ring rolls out, and if you are on the ground inside it
## when it passes, it costs speed and health. Jump it. Takes several hits.

@export var health := 5
@export var slam_every := 3.5
@export var slam_range := 34.0
@export var ring_radius := 20.0
@export var coin_drop := 12

var _player: SurfPlayer
var _cool := 0.0
var _windup := 0.0
var _ring_t := -1.0
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _club: Node3D
var _eye_mat: StandardMaterial3D
var _dying := false
var _hit_this_ring := false


func _ready() -> void:
	add_to_group("enemies")
	_cool = randf_range(1.0, slam_every)
	_build()


func _physics_process(delta: float) -> void:
	if _dying:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return
	var to := _player.global_position - global_position
	var flat := Vector3(to.x, 0.0, to.z)
	if flat.length() > 0.5:
		rotation.y = rotate_toward(rotation.y, atan2(-flat.x, -flat.z), 3.0 * delta)
	if _ring_t >= 0.0:
		_ring_t += delta
		var r := lerpf(1.0, ring_radius, _ring_t / 0.55)
		_ring.scale = Vector3(r, 1.0, r)
		_ring_mat.albedo_color.a = 0.8 * (1.0 - _ring_t / 0.55)
		# The front of the ring passes you: on the ground and close, you pay.
		if not _hit_this_ring and absf(flat.length() - r) < 2.5 and absf(to.y) < 3.0 \
				and _player.is_on_floor():
			_hit_this_ring = true
			_player.take_hit(0.3, 14.0)
			_player.shake(0.5)
		if _ring_t > 0.55:
			_ring_t = -1.0
			_ring.visible = false
	if _windup > 0.0:
		_windup -= delta
		_club.rotation.x = lerpf(_club.rotation.x, -2.2, 1.0 - exp(-10.0 * delta))
		_eye_mat.emission_energy_multiplier = 6.0
		if _windup <= 0.0:
			_slam()
		return
	_club.rotation.x = lerpf(_club.rotation.x, 0.3, 1.0 - exp(-8.0 * delta))
	_eye_mat.emission_energy_multiplier = 1.5
	_cool -= delta
	if _cool <= 0.0 and flat.length() < slam_range:
		_cool = slam_every
		_windup = 0.6


func _slam() -> void:
	_club.rotation.x = 0.6
	_ring_t = 0.0
	_hit_this_ring = false
	_ring.visible = true
	_ring.scale = Vector3.ONE
	DustPuff.spawn(self, global_position, 2.5, Color(0.4, 0.36, 0.32))
	Sfx.play(self, "thunder", -6.0, 2.2)
	if _player != null and _player.global_position.distance_to(global_position) < 40.0:
		_player.shake(0.3)


func die() -> void:
	if _dying:
		return
	health -= 1
	if health > 0:
		Sparks.burst(self, global_position + Vector3.UP * 2.0, Color(1.0, 0.5, 0.2), 8, 6.0, 1.0, 0.4)
		Sfx.play(self, "smack", -2.0, randf_range(0.6, 0.75))
		return
	_dying = true
	var worth := _player.get_multiplier() if _player != null else 1
	var host := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	Coin.burst(host, global_position + Vector3.UP * 2.0, coin_drop, worth)
	if _player != null:
		_player.add_kill()
		_player.big_kill()
	Sfx.play(self, "kill", 0.0, 0.6)
	DustPuff.spawn(self, global_position, 2.0, Color(0.3, 0.28, 0.3))
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "rotation:x", deg_to_rad(-85.0), 0.5)
	tw.tween_property(self, "scale", Vector3.ONE * 0.1, 0.5).set_delay(0.3)
	tw.chain().tween_callback(queue_free)


## Hunched ogre: broad shoulders, tiny head, club. Faces -Z.
func _build() -> void:
	var skin := _mat(Color(0.42, 0.48, 0.36))
	var skin_hi := _mat(Color(0.5, 0.57, 0.44))
	var hide := _mat(Color(0.29, 0.2, 0.13))
	var wood := _mat(Color(0.43, 0.3, 0.17))
	var iron := _mat(Color(0.55, 0.56, 0.6))
	_eye_mat = StandardMaterial3D.new()
	_eye_mat.albedo_color = Color(1.0, 0.8, 0.35)
	_eye_mat.emission_enabled = true
	_eye_mat.emission = Color(1.0, 0.75, 0.3)
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.2
	cap.height = 3.4
	shape.shape = cap
	shape.position.y = 1.7
	add_child(shape)
	_add(_sphere(1.25, 2.2), Vector3(0, 2.0, 0), skin, Vector3(1.2, 1.0, 0.95))      # torso
	_add(_sphere(0.9, 1.4), Vector3(0, 2.6, 0.25), skin_hi, Vector3(1.5, 0.8, 0.9))   # hunch
	_add(_box(Vector3(1.9, 0.7, 1.4)), Vector3(0, 1.15, 0), hide)                    # loincloth
	_add(_sphere(0.38, 0.7), Vector3(0, 2.75, -0.75), skin_hi)                        # head
	for side: float in [-1.0, 1.0]:
		var eye := MeshInstance3D.new()
		eye.mesh = _sphere(0.07, 0.14)
		eye.material_override = _eye_mat
		eye.position = Vector3(side * 0.14, 2.8, -1.08)
		add_child(eye)
		_add(_cone(0.06, 0.18), Vector3(side * 0.16, 2.55, -1.08), _mat(Color(0.95, 0.92, 0.8)))
		_add(_capsule(0.3, 1.0), Vector3(side * 0.55, 0.55, 0), skin)                 # legs
	_add(_capsule(0.34, 1.6), Vector3(-1.45, 1.8, -0.2), skin, Vector3.ONE, Vector3(0, 0, -0.25))
	_club = Node3D.new()
	_club.position = Vector3(1.4, 2.4, -0.2)
	add_child(_club)
	var arm := MeshInstance3D.new()
	arm.mesh = _capsule(0.34, 1.4)
	arm.material_override = skin
	arm.position = Vector3(0, -0.5, 0)
	_club.add_child(arm)
	var shaft := MeshInstance3D.new()
	shaft.mesh = _cone(0.35, 2.6)
	shaft.rotation.x = PI
	shaft.material_override = wood
	shaft.position = Vector3(0, -1.6, -1.2)
	shaft.rotation = Vector3(-PI * 0.5 - 0.3, 0, 0)
	_club.add_child(shaft)
	for i in 3:
		var spike := MeshInstance3D.new()
		spike.mesh = _cone(0.1, 0.4)
		spike.material_override = iron
		spike.position = Vector3(-0.25 + 0.25 * i, -1.6, -2.3)
		spike.rotation.x = -PI * 0.5
		_club.add_child(spike)
	# The shockwave, flat on the ground, hidden until a slam.
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	_ring.mesh = torus
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(1.0, 0.75, 0.4, 0.8)
	_ring.material_override = _ring_mat
	_ring.position.y = 0.3
	_ring.visible = false
	_ring.top_level = true
	add_child(_ring)
	_ring.global_position = global_position + Vector3.UP * 0.3 if is_inside_tree() else position


func _process(_d: float) -> void:
	if _ring != null and _ring.visible:
		_ring.global_position = global_position + Vector3.UP * 0.3


func _add(mesh: Mesh, pos: Vector3, mat: Material, scl := Vector3.ONE, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.scale = scl
	m.rotation = rot
	add_child(m)
	return m


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m


func _sphere(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	s.radial_segments = 10
	s.rings = 6
	return s


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _cone(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = 6
	return c


func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 8
	return c
