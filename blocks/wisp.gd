extends Node3D
class_name Wisp

## A flying enemy that hangs over the track and patrols back and forth across
## it: a moving target you shoot or dodge, never a chaser. Flying into one
## costs speed, same as an arrow.
##
## Three kinds, one script:
##   wisp   -- small, quick, dies to anything.
##   bomber -- slow, swollen, pulsing. Gets close and blows up: knocks you
##             sideways off your line. Killed first, it blows up harmlessly for
##             you and takes the swarm around it with it.
##   elite  -- big and gold, takes several hits, drops a chest.
##
## No collision body: weapons find it through the "enemies" group by distance,
## so a fast bolt cannot tunnel past it. The body sits 0.9 m up, where bolts
## aim at every enemy.

const CHEST := preload("res://blocks/chest.tscn")

@export_enum("wisp", "bomber", "elite") var kind := "wisp"
## Swings this far either side of `home`, along `axis`, at this rate (rad/s).
@export var patrol_range := 14.0
@export var patrol_speed := 0.9
## Centre of the patrol. Unset, it is wherever the wisp is on its first tick.
var home := Vector3.ZERO
var axis := Vector3.RIGHT
@export var hit_drain := 0.1
## Health taken by touching one, and by a bomber's blast.
@export var touch_damage := 12.0
@export var blast_damage := 20.0
@export var coin_drop := 2
@export var hp := 1
## Bomber: blows up this close to you, and its blast reaches this far.
@export var fuse_range := 5.0
@export var blast_radius := 9.0
@export var knockback := 22.0

var velocity := Vector3.ZERO
var _home_set := false
var _phase := 0.0
var _dying := false
var _player: SurfPlayer
var _t := 0.0
var _wings: Array[Node3D] = []
var _body: MeshInstance3D
var _mat: StandardMaterial3D
var _colour := Color.WHITE
var _flash := 0.0


func _ready() -> void:
	add_to_group("enemies")
	_t = randf() * TAU
	_phase = randf() * TAU
	if home != Vector3.ZERO:
		_home_set = true
	match kind:
		"bomber":
			patrol_speed *= 0.6
			coin_drop = 4
		"elite":
			patrol_speed *= 0.5
			patrol_range *= 1.4
			hp = maxi(hp, 6)
			coin_drop = 12
			scale = Vector3.ONE * 2.4
	_build()


func _physics_process(delta: float) -> void:
	if _dying:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as SurfPlayer
		if _player == null:
			return
	var to := _player.global_position + Vector3(0.0, 0.2, 0.0) - global_position
	var dist := to.length()
	if kind == "bomber" and dist < fuse_range:
		_explode(true)
		return
	if dist < 1.8 * scale.x:
		_player.take_hit(hit_drain * (2.0 if kind == "elite" else 1.0), touch_damage * (2.0 if kind == "elite" else 1.0))
		_vanish()
		return
	if not _home_set:
		home = global_position
		_home_set = true
	_phase += delta * patrol_speed
	var target := home + axis * sin(_phase) * patrol_range + Vector3.UP * sin(_phase * 1.7) * 1.2
	velocity = (target - global_position) / maxf(delta, 0.0001)
	global_position = target
	_t += delta * (8.0 if kind == "elite" else 14.0)
	for i in _wings.size():
		_wings[i].rotation.z = (1.0 if i == 0 else -1.0) * sin(_t) * 0.7
	# Bombers swell and glow faster the closer they get: the tell.
	if kind == "bomber":
		var near := clampf(1.0 - dist / 40.0, 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(_t * (1.0 + 3.0 * near))
		_body.scale = Vector3.ONE * (1.0 + 0.25 * pulse)
		_mat.emission_energy_multiplier = 2.0 + 6.0 * pulse * near
	_flash = maxf(_flash - delta * 6.0, 0.0)
	_mat.albedo_color = _colour.lerp(Color.WHITE, _flash)


## Hit by a weapon. Elites soak a few; everything else dies.
func die() -> void:
	if _dying:
		return
	hp -= 1
	if hp > 0:
		_flash = 1.0
		Sfx.play(self, "zap", 0.0, 1.6)
		return
	_dying = true
	Sparks.burst(self, global_position, _colour, 20, 10.0, 1.2, 0.6, -3.0)
	var player := get_tree().get_first_node_in_group("player") as SurfPlayer
	var worth := player.get_multiplier() if player != null else 1
	Coin.burst(_host(), global_position + Vector3(0, 0.9, 0), coin_drop, worth)
	if player != null:
		player.add_kill()
	match kind:
		"bomber":
			_explode(false)
			return
		"elite":
			var chest: Chest = CHEST.instantiate()
			chest.luck = 0.5
			_host().add_child(chest)
			chest.global_position = global_position
			if player != null:
				player.arsenal().add_xp(25)
				player.big_kill()
	Sfx.play(self, "kill", -6.0, randf_range(1.2, 1.5) / scale.x)
	Sfx.play(self, "zap", 0.0, randf_range(1.8, 2.2))
	_vanish()


## `on_player`: it reached you and the blast is aimed at you. Otherwise it was
## shot down and the blast only clears the swarm around it.
func _explode(on_player: bool) -> void:
	_dying = true
	var at := global_position + Vector3(0, 0.9, 0)
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == self or e == null or not is_instance_valid(e) or e.get("_dying") == true:
			continue
		if e.global_position.distance_to(global_position) < blast_radius and e.has_method("die"):
			e.die()
	if on_player and _player != null:
		var away := _player.global_position - global_position
		away.y = 0.0
		away = away.normalized() if away.length() > 0.1 else Vector3.RIGHT
		_player.velocity += away * knockback + Vector3.UP * 7.0
		_player.take_hit(0.08, blast_damage)
		_player.shake(1.0)
	elif _player != null:
		_player.shake(0.4)
	_boom(at)
	Sfx.play(self, "thunder", -6.0, 1.8)
	queue_free()


func _boom(at: Vector3) -> void:
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	ball.mesh = sphere
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.5, 0.15, 0.7)
	ball.material_override = m
	_host().add_child(ball)
	ball.global_position = at
	var tw := ball.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * blast_radius, 0.3)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.3)
	tw.chain().tween_callback(ball.queue_free)


func _host() -> Node:
	return get_tree().current_scene if get_tree().current_scene != null else get_tree().root


func _vanish() -> void:
	_dying = true
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.05, 0.2)
	tw.tween_callback(queue_free)


func _build() -> void:
	_colour = {"wisp": Color(0.55, 1.0, 0.75), "bomber": Color(1.0, 0.4, 0.15),
		"elite": Color(1.0, 0.8, 0.25)}[kind]
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = _colour
	_mat.emission_enabled = true
	_mat.emission = _colour
	_mat.emission_energy_multiplier = 3.0
	_body = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	var r := 0.85 if kind == "bomber" else 0.55
	sphere.radius = r
	sphere.height = r * 2.0
	_body.mesh = sphere
	_body.material_override = _mat
	_body.position = Vector3(0.0, 0.9, 0.0)
	add_child(_body)
	var wing_mat := StandardMaterial3D.new()
	wing_mat.albedo_color = Color(0.25, 0.1, 0.05) if kind == "bomber" else Color(0.12, 0.2, 0.16)
	for side: float in [-1.0, 1.0]:
		var pivot := Node3D.new()
		pivot.position = Vector3(side * 0.4, 0.95, 0.0)
		add_child(pivot)
		var wing := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1.1, 0.06, 0.6)
		wing.mesh = box
		wing.material_override = wing_mat
		wing.position = Vector3(side * 0.55, 0.0, 0.0)
		pivot.add_child(wing)
		_wings.append(pivot)
