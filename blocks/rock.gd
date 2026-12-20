@tool
extends StaticBody3D
class_name Rock

## A low-poly boulder you collide with. Shape comes from `rng_seed`, so the
## same seed is the same rock. Origin sits on the ground under its middle.
##
## Low ones (radius under ~1 m) you can hop; big ones you go round.

@export var radius := 2.0:
	set(v):
		radius = v
		_rebuild()
@export var rng_seed := 1:
	set(v):
		rng_seed = v
		_rebuild()
@export var color := Color(0.42, 0.40, 0.38):
	set(v):
		color = v
		_rebuild()


func _ready() -> void:
	_rebuild()


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.owner == null:
			remove_child(child)
			child.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	# A coarse sphere with every vertex pushed in or out: faceted, lumpy, and
	# no two alike.
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 7
	sphere.rings = 4
	var arrays := sphere.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	# Matching positions must move together, or the seams split open.
	var offsets := {}
	for i in verts.size():
		var key := Vector3i((verts[i] * 100.0).round())
		if not offsets.has(key):
			offsets[key] = rng.randf_range(0.78, 1.18)
		verts[i] *= offsets[key]
	# Squash it a little so it sits like a boulder, not a ball.
	var squash := Vector3(rng.randf_range(0.9, 1.3), rng.randf_range(0.55, 0.8), rng.randf_range(0.9, 1.3))
	for i in verts.size():
		verts[i] *= squash
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in idx:
		st.add_vertex(verts[i])
	st.generate_normals()   # flat-ish facets: no shared indices, so per-face
	var mesh := st.commit()

	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	m.material_override = mat
	# Sunk a little into the ground so it never floats on a slope.
	var lift := radius * squash.y * 0.7
	m.position.y = lift
	add_child(m)

	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_convex_shape()
	shape.position.y = lift
	add_child(shape)
	rotation.y = rng.randf() * TAU


## Top of the rock above its origin, for stacking things on it.
func top() -> float:
	for child in get_children():
		if child is MeshInstance3D:
			var aabb := (child as MeshInstance3D).get_aabb()
			return (child as MeshInstance3D).position.y + aabb.end.y
	return radius
