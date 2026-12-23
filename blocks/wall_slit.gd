extends Node3D
class_name WallSlit

## An arrow slit in the canyon wall, Depth 4 on. A red glow, then a heavy bolt
## down your line every few seconds. One clean hit into the slit shatters it.
## Faces -Z (into the canyon). No collision body: weapons find it by group.

const ARROW := preload("res://blocks/arrow.tscn")

@export var fire_every := 3.0
@export var fire_range := 120.0
@export var health := 1

var _player: SurfPlayer
var _cool := 0.0
var _glow_mat: StandardMaterial3D
var _dying := false


func _ready() -> void:
	add_to_group("enemies")
	_cool = randf_range(0.5, fire_every)
	_build()


func _physics_process(delta: float) -> void:
	if _dying:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return
	var to := _player.global_position - global_position
	if to.length() > fire_range:
		return
	_cool -= delta
	# The glow swells as it draws: the tell.
	_glow_mat.emission_energy_multiplier = 1.0 + 5.0 * clampf(1.0 - _cool / 0.8, 0.0, 1.0)
	if _cool <= 0.0:
		_cool = fire_every
		var bolt: Area3D = ARROW.instantiate()
		bolt.speed = 72.0
		bolt.speed_drain = 0.16
		bolt.damage = 10.0
		var host := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
		host.add_child(bolt)
		var muzzle := global_position + to.normalized() * 1.5
		bolt.global_position = muzzle
		var flight: float = muzzle.distance_to(_player.global_position) / bolt.speed
		bolt.look_at(_player.global_position + Vector3.UP * 0.9 + _player.velocity * flight * 0.5, Vector3.UP)
		bolt.scale = Vector3.ONE * 1.6
		Sfx.play(self, "fireball", -8.0, 0.6)


func die() -> void:
	if _dying:
		return
	health -= 1
	if health > 0:
		return
	_dying = true
	Sparks.burst(self, global_position, Color(1.0, 0.35, 0.2), 18, 9.0, 1.0, 0.5)
	DustPuff.spawn(self, global_position - Vector3.UP, 1.6, Color(0.35, 0.33, 0.36))
	Sfx.play(self, "smack", 0.0, 0.7)
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer
	if player != null:
		player.add_kill()
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.25)
	tw.tween_callback(queue_free)


func _build() -> void:
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.18, 0.16, 0.18)
	var slit := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(2.6, 7.0, 1.0)
	slit.mesh = b
	slit.material_override = frame
	add_child(slit)
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.albedo_color = Color(1.0, 0.3, 0.2)
	_glow_mat.emission_enabled = true
	_glow_mat.emission = Color(1.0, 0.25, 0.15)
	var glow := MeshInstance3D.new()
	var g := BoxMesh.new()
	g.size = Vector3(0.7, 5.4, 0.3)
	glow.mesh = g
	glow.material_override = _glow_mat
	glow.position.z = -0.45
	add_child(glow)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.35, 0.24, 0.13)
	var bow := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(2.4, 0.25, 0.3)
	bow.mesh = bb
	bow.material_override = wood
	bow.position = Vector3(0, 0.2, -0.75)
	add_child(bow)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.3, 0.2)
	light.light_energy = 2.0
	light.omni_range = 12.0
	light.position.z = -2.0
	add_child(light)
