extends Node3D
class_name Drawbridge

## A raised drawbridge over a chasm, a rune glowing in front of it. Shoot the
## rune (your own shots, like a breach wall's) and the bridge slams down in
## time for you to ride across. Miss it and you hit the raised bridge and
## fall: back to the checkpoint, where you can still shoot it.
##
## Origin: the far bank's edge, on its top surface. The bridge spans back
## toward -Z.

const RUNE := preload("res://blocks/breach_rune.gd")

@export var span := 26.0
@export var width := 12.0
@export var stone := Color(0.4, 0.38, 0.36)

var lowered := false
var _pivot: Node3D
var _rune: Node3D


func _ready() -> void:
	var wood := _mat(Color(0.38, 0.26, 0.15))
	var iron := _mat(Color(0.16, 0.15, 0.15))
	var rock := Cobble.material(stone)
	_pivot = Node3D.new()
	_pivot.rotation.x = deg_to_rad(84.0)   # raised
	add_child(_pivot)
	var deck := AnimatableBody3D.new()
	deck.sync_to_physics = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width, 1.0, span)
	shape.shape = box
	deck.add_child(shape)
	deck.add_child(_box(Vector3.ZERO, Vector3(width, 1.0, span), wood))
	for x: float in [-width * 0.5 + 0.4, width * 0.5 - 0.4]:
		deck.add_child(_box(Vector3(x, 0.6, 0.0), Vector3(0.5, 0.4, span), iron))
	var plank := 2.0
	while plank < span:
		deck.add_child(_box(Vector3(0, 0.52, -span * 0.5 + plank), Vector3(width, 0.06, 0.25), iron))
		plank += 3.0
	deck.position = Vector3(0.0, -0.5, -span * 0.5)
	_pivot.add_child(deck)
	# Gatehouse: two towers and a lintel on the far bank.
	for side: float in [-1.0, 1.0]:
		add_child(_box(Vector3(side * (width * 0.5 + 3.0), 11.0, 3.0), Vector3(5.0, 22.0, 6.0), rock))
	add_child(_box(Vector3(0.0, 24.0, 3.0), Vector3(width + 11.0, 4.0, 6.0), rock))
	# The rune hangs in front of the raised bridge, high, so you see it
	# coming down the wave before.
	_rune = Node3D.new()
	_rune.name = "Rune"
	_rune.set_script(RUNE)
	_rune.position = Vector3(0.0, 18.0, -3.0)
	add_child(_rune)


## The rune was shot (breach_rune.gd calls this on its parent).
func shatter() -> void:
	if lowered:
		return
	lowered = true
	if _rune != null:
		_rune.queue_free()
		_rune = null
	var t := create_tween()
	t.tween_property(_pivot, "rotation:x", 0.0, 0.7).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	Sfx.play(self, "thunder", -4.0, 1.5)
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer
	if player != null:
		player.shake(0.6)


func _box(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	return m


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	return m
