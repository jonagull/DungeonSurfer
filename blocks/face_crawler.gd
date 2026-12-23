extends Node3D
class_name FaceCrawler

## A spider flat against a ramp face, climbing toward the riding line (Ice:
## rime spider with a crystal back; Crypt: a pale bone crawler). An obstacle:
## touch it and it costs speed. Weave round it or burn it on the way.
## Placed by course/endless.gd on a ramp; no collision body.

var ramp: SurfRamp
## Metres along the ramp, and up its face from the low edge.
var along := 40.0
var up := 3.0
@export var climb_speed := 2.2
@export var hp := 1
@export var bone := false

var _player: SurfPlayer
var _legs: Array[Node3D] = []
var _t := 0.0
var _dying := false


func _ready() -> void:
	add_to_group("enemies")
	_t = randf() * TAU
	_build()
	_place()


func _physics_process(delta: float) -> void:
	if _dying or ramp == null or not is_instance_valid(ramp):
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return
	_t += delta
	var near := global_position.distance_to(_player.global_position)
	# Wakes and scuttles up toward the line when you come close.
	if near < 90.0:
		up = minf(up + climb_speed * delta, ramp.width * 0.55)
		_place()
		for i in _legs.size():
			_legs[i].rotation.y = sin(_t * 16.0 + i * 1.3) * 0.35
	if near < 2.4:
		_player.take_hit(0.12, 8.0)
		die()


func _place() -> void:
	if ramp == null:
		return
	var p: Vector3 = ramp.surface_point(along, up, 0.35)
	var n: Vector3 = (ramp.surface_point(along, up, 1.0) - p).normalized()
	var upslope: Vector3 = (ramp.surface_point(along, up + 1.0, 0.35) - p).normalized()
	# A sibling of its ramp, so the ramp's piece-space points are ours too.
	position = p
	# Belly on the face, head pointing up the slope.
	var fwd := upslope
	var right := fwd.cross(n).normalized()
	basis = Basis(right, n, -fwd).orthonormalized()


func die() -> void:
	if _dying:
		return
	hp -= 1
	if hp > 0:
		return
	_dying = true
	Sparks.burst(self, global_position, Color(0.75, 0.9, 1.0) if not bone else Color(0.9, 0.88, 0.8), 12, 6.0, 0.8, 0.4)
	Sfx.play(self, "smack", -4.0, randf_range(1.4, 1.7))
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer
	if player != null:
		player.add_kill()
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.2)
	tw.tween_callback(queue_free)


## Body, head, eight jointed legs splayed flat; crystals on the back.
func _build() -> void:
	var body_c := Color(0.86, 0.83, 0.74) if bone else Color(0.17, 0.23, 0.29)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = body_c
	mat.roughness = 0.8
	var body := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.8
	s.height = 1.0
	body.mesh = s
	body.material_override = mat
	body.scale = Vector3(1.0, 0.6, 1.3)
	body.position = Vector3(0, 0.35, 0.3)
	add_child(body)
	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.45
	hs.height = 0.7
	head.mesh = hs
	head.material_override = mat
	head.position = Vector3(0, 0.3, -0.75)
	add_child(head)
	var eye := StandardMaterial3D.new()
	eye.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye.albedo_color = Color(1.0, 0.3, 0.2) if not bone else Color(0.55, 1.0, 0.6)
	for i in 3:
		var e := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = 0.07
		es.height = 0.14
		e.mesh = es
		e.material_override = eye
		e.position = Vector3(-0.12 + 0.12 * i, 0.45, -1.12)
		add_child(e)
	var leg_mat := StandardMaterial3D.new()
	leg_mat.albedo_color = body_c.darkened(0.25)
	for side: float in [-1.0, 1.0]:
		for k in 4:
			var pivot := Node3D.new()
			pivot.position = Vector3(side * 0.5, 0.3, -0.4 + k * 0.3)
			pivot.rotation.y = side * (0.6 - k * 0.4)
			add_child(pivot)
			var leg := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(1.4, 0.1, 0.1)
			leg.mesh = lb
			leg.material_override = leg_mat
			leg.position = Vector3(side * 0.7, 0.15, 0)
			leg.rotation.z = side * 0.35
			pivot.add_child(leg)
			_legs.append(pivot)
	if not bone:
		var crystal := StandardMaterial3D.new()
		crystal.albedo_color = Color(0.75, 0.9, 1.0, 0.85)
		crystal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		crystal.emission_enabled = true
		crystal.emission = Color(0.55, 0.85, 1.0)
		crystal.emission_energy_multiplier = 0.8
		for i in 3:
			var c := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 0.18
			cm.height = 0.9 - i * 0.15
			cm.radial_segments = 6
			c.mesh = cm
			c.material_override = crystal
			c.position = Vector3(-0.25 + 0.25 * i, 0.9, 0.3 + (i % 2) * 0.2)
			c.rotation.z = (i - 1) * 0.3
			add_child(c)
