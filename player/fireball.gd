extends Area3D
class_name Fireball

## The player's fireball. One hit kills a goblin. Flies until it hits something.
##
## Two separate hit sizes, and the split matters:
##
## A single generous sphere seems right -- you are usually firing while pinned
## to a tilted wall at 25 m/s, and a pinpoint projectile under those conditions
## is a coin flip. But a fat sphere also collides with *terrain*, and the wall
## you are surfing is roughly an arm's length away, so the fireball detonated
## the moment it spawned. Shooting while surfing simply did not work; the only
## place it functioned was standing on a flat pad next to a goblin.
##
## So: a small shape for terrain, and a generous distance check for enemies.
## Forgiving where it should be, tight where it has to be. The distance check
## also cannot tunnel, which a 160 m/s projectile otherwise would.

@export var speed := 160.0
## Effectively unlimited -- it just cannot live forever if it never hits a thing.
@export var max_range := 3000.0
## Small, so it does not catch the ramp you are riding.
@export var terrain_radius := 0.5
## Generous, because aiming at speed is hard enough already.
@export var enemy_radius := 2.8
## Terrain is ignored until the fireball has cleared this much, so the surface
## the player is standing on or surfing against cannot swallow it at birth.
## Short enough that a genuine wall a few metres ahead still stops it.
@export var arm_distance := 2.5
## Visual size, 1 = the staff's fireball. Shotgun pellets are smaller.
@export var size_scale := 1.0
## Colour of the bolt and its light. Black keeps the scene's own colours.
@export var tint := Color.BLACK
## Extra enemies this bolt passes through before stopping (Piercing Bolts).
@export var pierce := 0

var _hit: Array[Node] = []

var _travelled := 0.0


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = terrain_radius
	shape.shape = sphere
	add_child(shape)
	body_entered.connect(_on_body_entered)
	var mesh := get_node_or_null("Mesh") as MeshInstance3D
	if mesh != null:
		mesh.scale = Vector3.ONE * size_scale
		if tint != Color.BLACK:
			var mat := (mesh.material_override as StandardMaterial3D).duplicate()
			mat.albedo_color = tint
			mat.emission = tint
			mesh.material_override = mat
	# Shotgun pellets fly as stretched streaks; the staff's ball trails embers.
	if mesh != null and size_scale < 0.6:
		mesh.scale = Vector3(0.45, 0.45, 3.2) * size_scale
	elif mesh != null:
		Sparks.trail(self, Color(1.0, 0.5, 0.15) if tint == Color.BLACK else tint, size_scale * 1.3, 48)
	var light := get_node_or_null("Light") as OmniLight3D
	if light != null:
		light.omni_range *= size_scale
		light.light_energy *= size_scale
		if tint != Color.BLACK:
			light.light_color = tint


func _physics_process(delta: float) -> void:
	var step := speed * delta
	global_position += -global_basis.z * step
	_travelled += step

	if _check_enemies():
		return
	if _travelled > max_range:
		queue_free()


## Kill the first enemy within reach. Distance rather than overlap, so a fast
## projectile cannot skip past a goblin between two physics ticks.
func _check_enemies() -> bool:
	# Breach-wall runes: a little more generous than a goblin.
	for node in get_tree().get_nodes_in_group("rune_targets"):
		var rune := node as Node3D
		if is_instance_valid(rune) and global_position.distance_to(rune.global_position) < enemy_radius + 2.4:
			_impact()
			rune.die()
			queue_free()
			return true
	var r2 := enemy_radius * enemy_radius
	for node in get_tree().get_nodes_in_group("enemies"):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy):
			continue
		if global_position.distance_squared_to(enemy.global_position + Vector3(0, 0.9, 0)) < r2 \
				and not enemy in _hit:
			_hit.append(enemy)
			_kill(enemy)
			if pierce > 0:
				pierce -= 1
				continue
			queue_free()
			return true
	return false


func _on_body_entered(body: Node3D) -> void:
	# Never detonate on the wizard who threw it.
	if body is SurfPlayer:
		return
	if body is GoblinArcher:
		if body in _hit:
			return
		_hit.append(body)
		_kill(body)
		if pierce > 0:
			pierce -= 1
			return
		queue_free()
		return
	# Terrain. Ignore it until we are clear of whatever we were standing on.
	if _travelled < arm_distance:
		return
	_impact()
	queue_free()


## Sparks (and for the staff, smoke) where the bolt lands.
func _impact() -> void:
	var c := Color(1.0, 0.5, 0.15) if tint == Color.BLACK else tint
	if size_scale < 0.6:
		Sparks.burst(self, global_position, c, 5, 7.0, 0.7, 0.3)
	else:
		Sparks.burst(self, global_position, c, 18, 11.0, 1.2, 0.55)
		DustPuff.spawn(self, global_position - Vector3(0, 0.15, 0), 1.2, Color(0.35, 0.32, 0.34))


## Mark where the kill happened, for Chain Lightning, then kill.
func _kill(enemy: Node) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player != null and enemy is Node3D:
		player.set_meta("last_kill_at", (enemy as Node3D).global_position)
	_impact()
	if enemy.has_method("die"):
		enemy.die()
