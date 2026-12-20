@tool
extends Node3D
class_name Chest

## A treasure chest. Ride through it and the game pauses for a loot roll.
##
## Pickup is a distance check, not a physics overlap: at surf speed you cover
## most of a metre per tick, and a generous radius is what makes grabbing one
## off a ramp feel fair.

## How much the roll favours rare tiers, 0..1. The track raises it with depth.
@export_range(0.0, 1.0, 0.05) var luck := 0.0
@export var pickup_radius := 4.0
## Inside this range it drifts to you. Short: you have to ride at it.
@export var magnet_range := 7.0
@export var magnet_speed := 90.0

var _opened := false
var _t := 0.0
var _lid: Node3D
var _body: Node3D


func _ready() -> void:
	_build()
	_t = randf() * TAU


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or _opened:
		return
	_t += delta
	# Bob and turn so it reads as a pickup from far off.
	_body.position.y = 0.6 + sin(_t * 2.2) * 0.25
	_body.rotation.y += delta * 1.2
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var to := player.global_position - (global_position + Vector3(0, 0.8, 0))
	if to.length() < pickup_radius:
		open()
	elif to.length() < magnet_range:
		global_position += to.normalized() * minf(magnet_speed * delta, to.length())


func open() -> void:
	if _opened:
		return
	_opened = true
	var player := get_tree().get_first_node_in_group("player")
	var lucky: int = player.item("lucky_coin") if player != null and player.has_method("item") else 0
	get_tree().call_group("loot_roll", "open_chest", clampf(luck + 0.2 * lucky, 0.0, 1.0))
	# Lid flips, then the chest shrinks away.
	var tween := create_tween()
	tween.tween_property(_lid, "rotation:x", deg_to_rad(-110.0), 0.15)
	tween.tween_property(_body, "scale", Vector3.ONE * 0.05, 0.25)
	tween.tween_callback(queue_free)


func _build() -> void:
	for child in get_children():
		if child.owner == null:
			remove_child(child)
			child.queue_free()
	_body = Node3D.new()
	_body.position.y = 0.6
	add_child(_body)

	var wood := Color(0.45, 0.27, 0.13)
	var gold := Color(1.0, 0.78, 0.3)
	_box(_body, Vector3(1.6, 0.8, 1.0), Vector3(0, 0.4, 0), wood)
	# Gold straps and corners.
	for x: float in [-0.55, 0.55]:
		_box(_body, Vector3(0.14, 0.84, 1.04), Vector3(x, 0.4, 0), gold, 0.6)
	_lid = Node3D.new()
	_lid.position = Vector3(0, 0.8, 0.5)   # hinge on the back edge
	_body.add_child(_lid)
	_box(_lid, Vector3(1.64, 0.4, 1.04), Vector3(0, 0.2, -0.5), wood.darkened(0.1))
	for x: float in [-0.55, 0.55]:
		_box(_lid, Vector3(0.14, 0.44, 1.08), Vector3(x, 0.2, -0.5), gold, 0.6)
	_box(_lid, Vector3(0.26, 0.3, 0.1), Vector3(0, 0.0, -1.05), gold, 1.5)   # lock

	var glow := OmniLight3D.new()
	glow.light_color = gold
	glow.light_energy = 2.0
	glow.omni_range = 9.0
	glow.position.y = 1.4
	_body.add_child(glow)


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, glow := 0.0) -> void:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	m.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	if glow > 0.0:
		mat.metallic = 0.7
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	m.material_override = mat
	parent.add_child(m)
