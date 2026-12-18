@tool
extends AnimatableBody3D
class_name Skiff

## A floating deck that drifts side to side, carrying goblin archers.
##
## Moves along its own local X: base position + sin(t * speed + phase) * travel.
## It is an AnimatableBody so anything standing on it rides along, and goblins
## on the deck need no changes -- they find the player themselves.

const GOBLIN := preload("res://blocks/goblin_archer.tscn")

@export var deck := Vector3(8.0, 1.0, 8.0):
	set(v):
		deck = v
		_rebuild()
@export_range(0, 2) var goblins := 2:
	set(v):
		goblins = v
		_rebuild()
@export var travel := 30.0
@export var speed := 0.6
@export var phase := 0.0
@export var color := Color(0.46, 0.33, 0.24):
	set(v):
		color = v
		_rebuild()

var _base := Vector3.ZERO
var _t := 0.0


func _ready() -> void:
	sync_to_physics = true
	_base = position
	_rebuild()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_t += delta
	position = _base + basis.x * sin(_t * speed + phase) * travel


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.owner == null:
			remove_child(child)
			child.queue_free()

	var offset := Vector3(0.0, -deck.y * 0.5, 0.0)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = deck
	shape.shape = box
	shape.position = offset
	add_child(shape)

	var mesh_inst := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = deck
	mesh_inst.mesh = mesh
	mesh_inst.position = offset
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh_inst.material_override = mat
	add_child(mesh_inst)

	# Goblins stand on the deck, spread across it.
	for i in goblins:
		var g: Node3D = GOBLIN.instantiate()
		var spread := 0.0 if goblins == 1 else (i - 0.5) * deck.x * 0.5
		g.position = Vector3(spread, 0.0, 0.0)
		add_child(g)
