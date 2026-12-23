extends Node3D
class_name LootGoblin

## A fat goblin with a bulging sack, waiting on the track ahead. When you get
## close he bolts down the wave faces at his own pace: faster than you and he
## gets away (into a hole in the wall), slower and you run him down. Every hit
## knocks coins out of the sack; killing him spills the lot and drops a chest.
## Being fast is how you get him.
##
## Placed by the swarm director (course/director.gd). No collision body: the
## weapons find him through the "enemies" group, like wisps.

const CHEST := preload("res://blocks/chest.tscn")

## The Endless level, for the track's centre line (centre_at, track_z).
var level: Node
## Where he is along the track, in track-space metres.
var tz := 0.0
## His run speed, m/s. You need to beat it to catch him.
var speed := 33.0
var hp := 10
## He gives up and escapes after this long, or this far ahead of you.
@export var run_time := 25.0
@export var escape_gap := 200.0
@export var wake_range := 120.0

var _player: SurfPlayer
var _running := false
var _dying := false
var _t := 0.0
var _side := 1.0
var _flash := 0.0
var _coin_t := 0.0
var _legs: Array[Node3D] = []
var _skin_mat: StandardMaterial3D
var _sack: Node3D


func _ready() -> void:
	add_to_group("enemies")
	_build()
	_side = 1.0 if randf() < 0.5 else -1.0
	_place(0.0)


func _physics_process(delta: float) -> void:
	if _dying or level == null:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return
	var ptz: float = level.track_z(_player.global_position)
	var gap := tz - ptz
	_t += delta
	if not _running:
		# Counting his coins, until you get close.
		_sack.rotation.z = sin(_t * 3.0) * 0.1
		if gap < wake_range:
			_running = true
			_t = 0.0
			Sfx.play(self, "kill", -2.0, 2.2)
			var announcer := get_tree().get_first_node_in_group("announcer")
			if announcer != null:
				announcer.announce("LOOT GOBLIN!", Color(1.0, 0.8, 0.25))
		_place(delta)
		return
	tz += speed * delta
	set_meta("tz", tz)
	if gap > escape_gap or _t > run_time or level.centre_at(tz).is_empty():
		_escape()
		return
	# Weaves across his face and now and then cuts over to the other one.
	if randf() < delta * 0.25:
		_side = -_side
	_place(delta)
	# Legs pump, the sack bounces, a coin now and then marks his trail.
	for i in _legs.size():
		_legs[i].rotation.x = sin(_t * 18.0 + PI * i) * 0.9
	_sack.position.y = 1.3 + absf(sin(_t * 18.0)) * 0.15
	_coin_t -= delta
	if _coin_t <= 0.0:
		_coin_t = 0.6
		Coin.burst(_host(), global_position + Vector3.UP, 1, 1)
	_flash = maxf(_flash - delta * 6.0, 0.0)
	_skin_mat.albedo_color = Color(0.44, 0.62, 0.30).lerp(Color.WHITE, _flash)


## On a wave face beside the track centre: cast down onto whatever is there.
## Between waves (nothing below) he leaps the gap at the same height.
func _place(delta: float) -> void:
	var at: Array = level.centre_at(tz)
	if at.is_empty():
		return
	var centre: Vector3 = at[0]
	var across: Vector3 = at[1]
	var lateral := _side * 13.0 + sin(_t * 1.4) * 3.0
	var from := centre + across * lateral + Vector3.UP * 45.0
	var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 90.0)
	if _player != null:
		q.exclude = [_player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var target: Vector3 = hit.position if not hit.is_empty() else centre + across * lateral + Vector3.UP * 8.0
	if delta <= 0.0:
		global_position = target
	else:
		global_position = global_position.lerp(target, 1.0 - exp(-14.0 * delta))
	# Faces down the track, the way he runs.
	var fwd := Vector3(across.z, 0.0, -across.x)
	if fwd.length() > 0.01:
		look_at(global_position + fwd, Vector3.UP)


## Hit by a weapon: coins out of the sack, and he runs a little faster.
func die() -> void:
	if _dying:
		return
	hp -= 1
	_flash = 1.0
	var worth := _player.get_multiplier() if _player != null else 1
	Coin.burst(_host(), global_position + Vector3.UP * 1.2, 2, worth)
	if hp > 0:
		Sfx.play(self, "coin", -2.0, randf_range(0.8, 1.0))
		_running = true
		return
	_dying = true
	Coin.burst(_host(), global_position + Vector3.UP * 1.2, 25, worth)
	var chest: Chest = CHEST.instantiate()
	chest.luck = 0.6
	_host().add_child(chest)
	chest.global_position = global_position
	if _player != null:
		_player.add_kill()
		_player.big_kill()
		_player.arsenal().add_xp(30)
	Sfx.play(self, "kill", 0.0, 1.6)
	Sparks.burst(self, global_position + Vector3.UP, Color(1.0, 0.8, 0.25), 30, 12.0, 1.4, 0.7)
	var announcer := get_tree().get_first_node_in_group("announcer")
	if announcer != null:
		announcer.announce("SACK SPLIT!", Color(1.0, 0.8, 0.25))
	_vanish()


## Too slow: he dives into the wall and is gone.
func _escape() -> void:
	_dying = true
	var announcer := get_tree().get_first_node_in_group("announcer")
	if announcer != null:
		announcer.announce("he got away...", Color(0.7, 0.65, 0.55))
	DustPuff.spawn(self, global_position, 1.2, Color(0.3, 0.28, 0.3))
	_vanish()


func _vanish() -> void:
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.25)
	tw.tween_callback(queue_free)


func _host() -> Node:
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root


## Primitives for now: a round green goblin, big ears, a sack bigger than he
## is with gold spilling out the top. Swap for a model when there is one.
func _build() -> void:
	scale = Vector3.ONE * 1.3
	_skin_mat = _mat(Color(0.44, 0.62, 0.30))
	var cloth := _mat(Color(0.45, 0.28, 0.16))
	var sack_mat := _mat(Color(0.55, 0.42, 0.25))
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.8, 0.25)
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.75, 0.2)
	gold.emission_energy_multiplier = 1.5
	gold.metallic = 0.8
	_part(_sphere(0.55, 0.9), Vector3(0, 0.75, 0), cloth)         # round belly
	_part(_sphere(0.36, 0.66), Vector3(0, 1.35, -0.15), _skin_mat)  # head, forward
	for side: float in [-1.0, 1.0]:
		var ear := _part(_cone(0.12, 0.55), Vector3(side * 0.34, 1.45, -0.1), _skin_mat)
		ear.rotation.z = side * deg_to_rad(75.0)
		var eye := _part(_sphere(0.06, 0.12), Vector3(side * 0.13, 1.42, -0.46), gold)
		eye.scale = Vector3.ONE
		var leg_pivot := Node3D.new()
		leg_pivot.position = Vector3(side * 0.22, 0.45, 0)
		add_child(leg_pivot)
		var leg := MeshInstance3D.new()
		leg.mesh = _capsule(0.1, 0.45)
		leg.material_override = _skin_mat
		leg.position = Vector3(0, -0.22, 0)
		leg_pivot.add_child(leg)
		_legs.append(leg_pivot)
	_sack = Node3D.new()
	_sack.position = Vector3(0, 1.3, 0.55)
	add_child(_sack)
	var bag := MeshInstance3D.new()
	bag.mesh = _sphere(0.75, 1.3)
	bag.material_override = sack_mat
	_sack.add_child(bag)
	for i in 5:
		var coin := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.14
		c.bottom_radius = 0.14
		c.height = 0.04
		coin.mesh = c
		coin.material_override = gold
		coin.position = Vector3(randf_range(-0.3, 0.3), 0.6 + i * 0.05, randf_range(-0.2, 0.2))
		coin.rotation = Vector3(randf() * 0.8, randf() * TAU, randf() * 0.8)
		_sack.add_child(coin)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.8, 0.3)
	light.light_energy = 2.0
	light.omni_range = 8.0
	light.position = Vector3(0, 2.0, 0.5)
	add_child(light)


func _part(mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	add_child(m)
	return m


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _sphere(r: float, h: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = h
	return s


func _cone(r: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	return c


func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	return c
