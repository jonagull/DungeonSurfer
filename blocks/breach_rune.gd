extends Node3D

## The target on a breach wall. In group "rune_targets", which the player's
## own shots check (player/fireball.gd, player/fire_wave.gd) and the auto
## weapons do not -- breaking a wall is something you choose to do.

const RADIUS := 2.4

var _t := 0.0
var _mat: StandardMaterial3D


func _ready() -> void:
	add_to_group("rune_targets")
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(0.75, 0.45, 1.0)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = RADIUS
	cyl.bottom_radius = RADIUS
	cyl.height = 0.3
	disc.mesh = cyl
	disc.material_override = _mat
	disc.rotation.x = PI * 0.5
	add_child(disc)
	# A pale cross in the middle so it reads as a mark, not a light.
	for a in [0.0, PI * 0.5]:
		var bar := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(RADIUS * 1.5, 0.45, 0.2)
		bar.mesh = box
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.95, 1.0)
		bar.material_override = m
		bar.rotation.z = a + PI * 0.25
		bar.position.z = -0.25
		add_child(bar)
	var light := OmniLight3D.new()
	light.light_color = Color(0.7, 0.45, 1.0)
	light.light_energy = 3.0
	light.omni_range = 14.0
	light.position.z = -2.0
	add_child(light)


func _process(delta: float) -> void:
	_t += delta
	var pulse := 0.5 + 0.5 * sin(_t * 5.0)
	_mat.albedo_color = Color(0.6, 0.35, 0.95).lerp(Color(0.95, 0.8, 1.0), pulse)
	rotation.z = _t * 0.8


func die() -> void:
	var wall := get_parent()
	if wall != null and wall.has_method("shatter"):
		wall.shatter()
