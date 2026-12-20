@tool
extends SurfRamp
class_name SurfCurvedRamp

## A surf wall swept along a curve: the "banana". It dips below a straight
## line (you dive and build speed), comes back up at the end (you get thrown
## out), and can bow sideways (you carve a corner).
##
## Same idea as SurfRamp -- properties in the Inspector, mesh and collider
## rebuilt from them -- but built as one continuous surface rather than a box.
## One surface matters: stacking pitched boxes leaves seams, and a seam is an
## invisible wall at surf speed.
##
## Unlike SurfRamp the origin is the *centre line of the channel* at the start,
## not this wall's edge: both walls of a wave share one curve, and `gap` puts
## this wall's low edge that far to its side. Shapes are tuned in the Wave
## Shape Lab artifact; its settings line maps 1:1 onto these properties.

## Lower at the end than at the start. Must be > 0 or a slow rider can get
## stuck rocking in the dip -- with no friction, any net drop gets you out.
@export_range(0.0, 80.0, 0.5) var drop := 14.0:
	set(v):
		drop = v
		_rebuild()
## How far the middle sags below the straight line. This is the banana.
@export_range(0.0, 60.0, 0.5) var dip := 26.0:
	set(v):
		dip = v
		_rebuild()
## One dip, or a rollercoaster of several.
@export_range(1, 3) var dips := 1:
	set(v):
		dips = v
		_rebuild()
## Where in each dip the lowest point sits, 0..1. Later = steeper upturn.
@export_range(0.05, 0.95, 0.05) var kick := 0.6:
	set(v):
		kick = v
		_rebuild()
## Sideways bow, seen from above, in metres. Starts and ends on the centre line.
@export_range(-60.0, 60.0, 0.5) var bend := 0.0:
	set(v):
		bend = v
		_rebuild()
## Sideways shift by the end, in metres: the wave sweeps across and the track
## carries on from there. Several in a row the same way make a long turn.
@export_range(-120.0, 120.0, 0.5) var shift := 0.0:
	set(v):
		shift = v
		_rebuild()
## Real turn, in degrees: the centre line arcs round by this much, so the
## track leaves heading a new way. + turns toward +X. Sections stay square to
## the curve, so the walls bank round the corner.
@export_range(-90.0, 90.0, 0.5) var turn := 0.0:
	set(v):
		turn = v
		_rebuild()
## Ridge instead of channel: the top edge sits on the centre line and the
## wall faces *outward*, so a left and a right wall back to back make a CS-style
## wedge you can surf on either side.
@export var ridge := false:
	set(v):
		ridge = v
		_rebuild()
## Distance from the channel's centre line to this wall's low edge (for a
## ridge: from the centre line to the top edge).
@export_range(0.0, 40.0, 0.5) var gap := 8.0:
	set(v):
		gap = v
		_rebuild()

## Mesh resolution: one cross-section every this many metres.
const STEP := 3.0


## The channel's centre line at fraction u (0..1), in local space.
func centre(u: float) -> Vector3:
	var sweep := u * u * (3.0 - 2.0 * u)
	var plan := Vector3(0.0, 0.0, u * length)
	if absf(turn) > 0.01:
		# Constant-curvature arc of the same length.
		var th := deg_to_rad(turn)
		var r := length / th
		plan = Vector3(r * (1.0 - cos(th * u)), 0.0, r * sin(th * u))
	return plan + Vector3(bend * sin(PI * u) + shift * sweep, -drop * u + _sag(u), 0.0)


func _sag(u: float) -> float:
	var n := maxi(dips, 1)
	var k := clampf(kick, 0.05, 0.95)
	var seg := mini(int(u * n), n - 1)
	var t := u * n - seg
	# Warp t so each dip's lowest point lands at fraction k of that dip.
	var w := 0.5 * (t / k) if t < k else 0.5 + 0.5 * ((t - k) / (1.0 - k))
	return -dip * sin(PI * w)


## +1 when this wall is on the right of the channel, -1 on the left.
func _out() -> float:
	return -1.0 if side == LEFT_WALL else 1.0


## Cross-section at u: [inner edge, outer edge, face normal, travel tangent].
func _section(u: float) -> Array:
	var e := 0.5 / maxf(length, 1.0)
	var t3 := (centre(minf(u + e, 1.0)) - centre(maxf(u - e, 0.0))).normalized()
	# Horizontal, perpendicular to travel in plan view: +X when heading +Z.
	var flat := Vector3(t3.x, 0.0, t3.z).normalized()
	var across := Vector3(flat.z, 0.0, -flat.x) * _out()
	var a := deg_to_rad(angle)
	var c := centre(u)
	var inner := c + across * gap
	var outer := inner + across * (width * cos(a)) + Vector3.UP * (width * sin(a))
	if ridge:
		# Same heights as a channel wall, mirrored: low edge out, top edge in.
		outer = c + across * gap + Vector3.UP * (width * sin(a))
		inner = c + across * (gap + width * cos(a))
	var n := (outer - inner).normalized().cross(t3).normalized()
	if n.y < 0.0:
		n = -n
	return [inner, outer, n, t3]


func surface_point(along: float, up: float, lift := 0.0) -> Vector3:
	var s := _section(clampf(along / maxf(length, 1.0), 0.0, 1.0))
	var inner: Vector3 = s[0]
	var outer: Vector3 = s[1]
	var local := inner + (outer - inner).normalized() * up + (s[2] as Vector3) * lift
	return transform * local


## Centre line of the channel, `along` metres down, in the parent's space.
func centre_point(along: float) -> Vector3:
	return transform * centre(clampf(along / maxf(length, 1.0), 0.0, 1.0))


func run_length() -> float:
	return length


func _rebuild() -> void:
	if not is_inside_tree():
		return
	for child in get_children():
		if child.owner == null:
			remove_child(child)
			child.queue_free()

	var n := maxi(int(ceil(length / STEP)), 2)
	var sections: Array = []
	for i in n + 1:
		sections.append(_section(float(i) / n))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := PackedVector3Array()
	for i in n:
		var a: Array = sections[i]
		var b: Array = sections[i + 1]
		var ai: Vector3 = a[0]
		var ao: Vector3 = a[1]
		var bi: Vector3 = b[0]
		var bo: Vector3 = b[1]
		var an: Vector3 = a[2]
		var bn: Vector3 = b[2]
		var up := ((an + bn) * 0.5).normalized()
		var th := thickness
		# The face you ride: collision and mesh.
		for tri in [[ai, ao, bi], [ao, bo, bi]]:
			var v := _wind(tri, up)
			faces.append_array(v)
			_tri(st, v, up)
		# Underside and rims, mesh only, so the wall reads as a solid slab.
		var ai2 := ai - an * th
		var ao2 := ao - an * th
		var bi2 := bi - bn * th
		var bo2 := bo - bn * th
		for tri in [[ai2, bi2, ao2], [ao2, bi2, bo2]]:
			_tri(st, _wind(tri, -up), -up)
		var rim_out := (ao - ai).normalized()
		for tri in [[ao, ao2, bo], [ao2, bo2, bo]]:
			_tri(st, _wind(tri, rim_out), rim_out)
		for tri in [[ai, bi, ai2], [ai2, bi, bi2]]:
			_tri(st, _wind(tri, -rim_out), -rim_out)
	# End caps.
	for cap in [[sections[0], -1.0], [sections[n], 1.0]]:
		var s: Array = cap[0]
		var nrm: Vector3 = (s[3] as Vector3) * float(cap[1])
		var i0: Vector3 = s[0]
		var o0: Vector3 = s[1]
		var i1: Vector3 = i0 - (s[2] as Vector3) * thickness
		var o1: Vector3 = o0 - (s[2] as Vector3) * thickness
		for tri in [[i0, o0, i1], [o0, o1, i1]]:
			_tri(st, _wind(tri, nrm), nrm)

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = material_override_color
	mat.roughness = 0.85
	mesh_inst.material_override = mat
	add_child(mesh_inst)

	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	# Either side collides, so a winding mistake can never make a ramp you
	# fall through.
	shape.backface_collision = true
	var col := CollisionShape3D.new()
	col.shape = shape
	add_child(col)


## Order a triangle so it faces `normal`. Godot treats clockwise (seen from
## the front) as the front face.
func _wind(tri: Array, normal: Vector3) -> PackedVector3Array:
	var a: Vector3 = tri[0]
	var b: Vector3 = tri[1]
	var c: Vector3 = tri[2]
	if (b - a).cross(c - a).dot(normal) > 0.0:
		return PackedVector3Array([a, c, b])
	return PackedVector3Array([a, b, c])


func _tri(st: SurfaceTool, v: PackedVector3Array, normal: Vector3) -> void:
	for p in v:
		st.set_normal(normal)
		st.add_vertex(p)
