extends CharacterBody3D
class_name SurfPlayer

## Emitted when the player runs out of level: a long fall, or a hazard volume.
## The player does NOT decide what happens next -- in story mode that is a
## respawn, in arcade mode it ends the run -- so the rule lives in main.gd.
signal fell
## Health ran out. Same deal as `fell`: main.gd decides what that costs.
signal died

## Health. Arrows, wisps and bomber blasts take it; it creeps back after a
## few seconds without a hit, and each level-up heals a chunk.
@export var max_health := 100.0
@export var regen_delay := 5.0
@export var regen_per_second := 3.0
@export var level_up_heal := 20.0
## A volley of arrows landing in one tick counts once.
@export var hit_grace := 0.2
var health := 100.0
## Console cheats. god: no damage, no hazards. noclip: fly through walls.
var god := false
var noclip := false
## Seconds left of a frost wraith's chill: half air-strafe gain.
var _chill := 0.0
## Arcane Greatsword (shop unlock, key 3): seconds between slashes, the
## crescent's reach, and the pass-through cleave's reach at a standstill
## (it grows with speed).
@export var sword_cooldown := 0.42
@export var slash_reach := 22.0
@export var cleave_reach := 3.5
var _cleaved := {}
var _since_hit := 99.0
## Phoenix Feathers spent this run.
var _phoenix_used := 0

## Quake/Source-style movement controller tuned for surfing.
##
## The whole feel comes from one idea: acceleration is applied along the wish
## direction, but only up to the point where your velocity's *projection* onto
## that direction reaches a cap. On the ground the cap is your run speed, so you
## can never exceed it. In the air the cap is tiny (~0.8 m/s), so once you are
## moving fast, almost any sideways wish direction is still "under cap" and you
## keep gaining speed. That is air-strafing, and surfing is air-strafing while a
## steep ramp holds you up against gravity.

@export_group("Ground")
## Top speed while running on a floor (m/s).
@export var max_speed := 7.0
## Top speed on a floor with sprint held. Ground speed barely matters once you
## are surfing -- this is for crossing pads and lining up the next drop-in.
@export var sprint_speed := 11.5
## How hard you reach max_speed. Source sv_accelerate.
@export var ground_accel := 10.0
## Source sv_friction. Only applied on floors, never on ramps or in air.
@export var friction := 5.0
## Below this speed friction bites at a constant rate. Source sv_stopspeed.
@export var stop_speed := 2.5

@export_group("Air / Surf")
## Source sv_airaccelerate. Surf servers run 100-150; CS:GO deathmatch is 12.
## Higher = more forgiving, you gain speed with sloppier mouse movement.
@export var air_accel := 150.0
## THE surf number. Source air_speed_cap = 30 u/s. Lower it and strafing gives
## less per-tick gain; raise it and you accelerate absurdly fast.
@export var air_cap := 0.8
## Source sv_gravity 800 u/s^2.
@export var gravity := 20.0
## Source jump impulse, ~302 u/s.
@export var jump_force := 7.6
## Hold space to keep hopping (classic bhop). Feels better than tapping.
@export var auto_bhop := true

@export_group("Speed limits")
## Optional brake: above this horizontal speed (m/s), soft_drag eats a share of
## the excess per second. Off by default (soft_drag 0), like a CS surf server:
## there is no drag in Source at all, so speed keeps climbing for as long as
## the track keeps going down. Left in as a tuning slider.
@export var soft_speed := 24.0
## Share of the excess over soft_speed lost per second. 0 = no brake.
@export var soft_drag := 0.0
## Ceiling per axis, Source's sv_maxvelocity. Surf servers run 3500 u/s,
## which is 89 m/s -- it only exists to stop physics blowing up, and you
## rarely reach it.
@export var max_velocity := 89.0

@export_group("Air dash")
## Shift in the air. Rather than *adding* speed, it brings your speed along the
## dash direction *up to* this value -- the same clamp `_accelerate` uses. So it
## rescues a bad line or crosses a gap when you are slow, and does nothing at
## all when you are already fast. Without that clamp a dash refreshed every
## segment would be a free speed farm and the whole surf economy collapses.
@export var dash_speed := 16.0
## Off: Shift is a ground sprint only. On a ramp the dash refreshed every
## time you touched the wall, so spamming it was a free speed button.
@export var air_dash := false
## Slide: Shift on the ground above `slide_min_speed`. Friction almost off,
## gravity pulls you down slopes, camera drops low. Below the threshold Shift
## is still a sprint. Starting a slide kicks you forward once per cooldown.
@export var slide_min_speed := 8.0
@export var slide_friction := 0.35
@export var slide_kick := 3.0
@export var slide_kick_cooldown := 1.2
@export var slide_cam_drop := 0.8
## One dash per trip through the air, restored on touching anything.
@export var dash_cooldown := 0.3

@export_group("Scoring")
## Gold multiplier ceiling, and the speed (m/s) each step costs. Killing while
## fast pays more, which is the whole point: without it, stopping to shoot is
## strictly better than shooting on the move, and combat fights the surfing
## instead of feeding it.
@export var max_multiplier := 5
@export var multiplier_step := 12.0

@export_group("Camera")
@export var mouse_sensitivity := 0.0022
@export var base_fov := 78.0
## Extra FOV at fov_max_speed. Big part of "feeling fast".
@export var fov_gain := 28.0
@export var fov_max_speed := 70.0
## Camera roll when strafing, degrees.
@export var strafe_roll := 2.2
@export var third_person_distance := 6.0

@export_group("Combat")
## Right mouse. Narrows the view for aiming and slows the mouse to match, so
## the same hand movement covers fewer degrees.
@export var zoom_fov := 42.0
@export var zoom_sensitivity := 0.45
@export var fireball_cooldown := 0.45
## Arcane shotgun: a cone of short-lived bolts, each able to kill one enemy, so
## one blast clears a cluster. Slower to fire and useless at range.
## Double barrel: one barrel per click, the second right behind the first,
## then a reload (player/double_barrel.gd plays it).
@export var shotgun_refire := 0.13
@export var shotgun_reload := 0.85
@export var shotgun_pellets := 9
## Half-angle of the cone, degrees.
@export var shotgun_spread := 8.0
## Metres a pellet flies before fizzling.
@export var shotgun_range := 45.0
## Momentum magic: the shotgun's charge runs 0..1 between these speeds (m/s),
## the same range the gold multiplier climbs over. Full charge: more pellets,
## a tighter cone, longer reach, bigger hits, and the gun's runes blaze.
## Blast-jump: m/s of shove at point blank, fading to 0 at blast_jump_range m.
@export var blast_jump := 11.0
@export var blast_jump_range := 7.0
@export var charge_speed_min := 12.0
@export var charge_speed_max := 48.0
## How far ahead to look for what the crosshair is covering.
@export var aim_distance := 900.0
@export var start_in_third_person := false
## Weapons fire on their own (player/arsenal.gd): you steer, the build kills.
## The left mouse button fires an aimed shot on top, either way.
@export var auto_attack := true
## Every kill shoves you this many m/s along your travel: killing is how you
## go faster, so a mob pad is a speed boost if you carve through it.
@export var kill_boost := 0.5
## How far the wizard tilts onto the ramp face, 0 = stays upright, 1 = lies flat
## against it. Around two thirds reads as carving without looking broken.
@export var model_bank := 0.65
## Extra lean into the strafe, degrees.
@export var model_lean := 16.0

@export_group("World")
## Facing applied on respawn. The course runs toward +Z and Godot's forward is
## -Z, so a fresh spawn needs turning around or you walk off the back.
@export var spawn_yaw := PI
## Respawn after this long touching nothing at all. Measured as airtime rather
## than depth below a checkpoint, because a pitched segment legitimately drops
## you hundreds of metres below where you entered it -- a depth test would fire
## mid-ride. Any real gap is crossed in well under a second.
@export var fall_timeout := 2.5
## Backstop on levels with a known bottom, which catch falls by height instead.
@export var tracked_fall_timeout := 10.0

var course: Node = null

var _pitch := 0.0
var _checkpoint := 0
var _third_person := false
var _spawn := Vector3(0, 5, 0)
var _best_speed := 0.0
var _surface_normal := Vector3.ZERO
var _air_time := 0.0
var _dash_ready := true
var _dash_timer := 0.0
var _dash_fx := 0.0
var _sliding := false
## Grit and sparks thrown up from your feet while sliding.
var _slide_sparks: Sparks
var _slide_kick_timer := 0.0
var _fire_timer := 0.0
## "staff" (long range, one bolt) or "shotgun" (close blast). Keys 1 and 2, or
## the Esc menu.
var weapon := "staff"
var _zooming := false
var _hit_fx := 0.0
var _coins := 0
var _coin_bonus := 0.0
var _kills := 0
var _run_start_z := 0.0
var _distance := 0.0
var _off_floor_time := 0.0
## Strafe coach: speed gained per second from air strafing (smoothed), what is
## going wrong if anything, and the mouse turn since the last tick.
var _strafe_gain := 0.0
var _strafe_hint := ""
var _mouse_yaw := 0.0
var _yaw_rate := 0.0
var _hint_hold := 0.0
var _last_gain := 0.0
var _last_wish := Vector3.ZERO

@onready var _cam_pivot: Node3D = $CamPivot
@onready var _spring: SpringArm3D = $CamPivot/SpringArm3D
@onready var _camera: Camera3D = $CamPivot/SpringArm3D/Camera3D
@onready var _model: Node3D = $Wizard
## First-person hand and staff. Shown only when the wizard model is hidden.
@onready var _viewmodel: Node3D = $CamPivot/SpringArm3D/Camera3D/Viewmodel
## Items from chests this run. See player/items.gd for the list.
@onready var _inventory: Inventory = $Inventory
## Air jumps spent since last touching a floor or ramp (Double Jump item).
var _air_jumps := 0
var _arsenal: Arsenal
var _fire_wave: FireWave
var _shake := 0.0
## True while Chain Lightning is killing, so its kills do not chain again.
var _chaining := false


const FIREBALL := preload("res://player/fireball.tscn")


func _ready() -> void:
	# Goblins find the player through this group.
	add_to_group("player")
	# A ramp only surfs if the engine refuses to treat it as standable ground.
	# Source's limit is normal.y >= 0.7 (~45.6 deg); ours is 45, and the course
	# builds ramps steeper than that so they always slide.
	floor_max_angle = deg_to_rad(45.0)
	floor_snap_length = 0.2
	floor_stop_on_slope = true
	floor_constant_speed = false
	# Critical for surf: let the body slide *along* steep slopes instead of
	# being stopped dead by them.
	floor_block_on_wall = false
	slide_on_ceiling = true
	wall_min_slide_angle = deg_to_rad(5.0)

	_arsenal = Arsenal.new()
	_arsenal.name = "Arsenal"
	add_child(_arsenal)
	_fire_wave = FireWave.new()
	_fire_wave.name = "FireWave"
	add_child(_fire_wave)
	_spring.add_excluded_object(get_rid())
	_camera.fov = base_fov
	_camera.far = 6000.0
	_set_third_person(start_in_third_person)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## A press seen this tick. A trackpad tap sends press and release in the same
## instant, so "is the button held" alone never saw it and nothing fired.
var _attack_queued := false
## Seconds a click stays queued. A click a moment before the shotgun is ready
## fires the instant it is, instead of being dropped -- dropped clicks felt
## like input lag. Quake-style: holding the button refires too.
const ATTACK_BUFFER := 0.25
var _attack_buffer := 0.0
## Shells in the double barrel.
var _shells := 2
## View kick from a shot, radians of pitch. Quake's punchangle: the view snaps
## up and springs back, rather than shaking.
var _punch := 0.0
var _hit_marker := false


## The hardware button state, read directly. On macOS a click's press can reach
## the game only together with its release, so every shot fired late; asking
## the OS whether the button is down right now does not wait for that event.
## Only while playing (mouse captured), so menu clicks never fire.
static func mouse_held(mask: MouseButtonMask) -> bool:
	return OS.get_name() == "macOS" and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED \
		and DisplayServer.mouse_get_button_state() & mask != 0


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("attack"):
		_attack_queued = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := mouse_sensitivity * (zoom_sensitivity if _zooming else 1.0)
		rotate_y(-event.relative.x * sens)
		_mouse_yaw += -event.relative.x * sens
		_pitch = clampf(_pitch - event.relative.y * sens, -1.55, 1.55)
		_cam_pivot.rotation.x = _pitch
	elif event.is_action_pressed("toggle_view"):
		_set_third_person(not _third_person)
	elif event.is_action_pressed("weapon_1"):
		set_weapon("staff")
	elif event.is_action_pressed("weapon_2"):
		set_weapon("shotgun")
	elif event is InputEventKey and event.pressed and not event.echo \
			and (event as InputEventKey).physical_keycode == KEY_3 and Profile.rank("greatsword") > 0:
		set_weapon("sword")
	elif event.is_action_pressed("respawn"):
		respawn(_checkpoint)
	elif event.is_action_pressed("restart_course"):
		respawn(0)


func _physics_process(delta: float) -> void:
	_chill = maxf(_chill - delta, 0.0)
	if weapon == "sword":
		_cleave()
	if noclip:
		_noclip_move(delta)
		return
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	# Wish direction is in world space, derived from where you are looking.
	var wish_dir := (global_basis * Vector3(input.x, 0.0, input.y))
	wish_dir.y = 0.0
	wish_dir = wish_dir.normalized()

	# Same order as Source's FullWalkMove: jump first, then friction. A jump
	# leaves the ground *before* friction runs, so holding space through a
	# landing (a bhop) costs no speed at all. The other way round, every
	# landing on a pad shaves a tick of friction off your run.
	_last_wish = wish_dir
	_last_gain = 0.0
	var on_floor := is_on_floor()
	if on_floor:
		var jump_pressed := (
			Input.is_action_pressed("jump") if auto_bhop
			else Input.is_action_just_pressed("jump")
		)
		if jump_pressed:
			velocity.y = jump_force
			on_floor = false
			DustPuff.spawn(self, global_position, 0.8)
	var was_sliding := _sliding
	_sliding = on_floor and Input.is_action_pressed("sprint") \
		and get_horizontal_speed() > (slide_min_speed if not was_sliding else 3.0)
	_slide_kick_timer = maxf(_slide_kick_timer - delta, 0.0)
	_slide_fx()
	if _sliding:
		if not was_sliding:
			_start_slide()
		_slide(wish_dir, delta)
	elif on_floor:
		_apply_friction(delta)
		var ground_top := sprint_speed if Input.is_action_pressed("sprint") else max_speed
		_accelerate(wish_dir, ground_top, ground_accel, delta)
	else:
		# No friction in the air. This is why speed is preserved across gaps.
		var before := get_horizontal_speed()
		# Source's AirAccelerate: the cap (air_cap) limits how far speed along
		# the wish direction can be raised, but the *rate* uses your full
		# ground wish speed. That makes the rate ~8x the cap per tick, so a
		# fast flick of the mouse drags your velocity round with your view
		# (costing a little speed on a sharp turn) instead of leaving the view
		# ahead of your velocity, where every tick brakes you.
		_accelerate(wish_dir, air_cap * _boots(), air_accel * (0.5 if _chill > 0.0 else 1.0), delta, max_speed)
		_coach_strafe(input, wish_dir, get_horizontal_speed() - before, delta)
		# Half the gravity before the move and half after, as Source does: the
		# position follows the true arc, so jump heights do not depend on the
		# tick rate.
		velocity.y -= gravity * delta * 0.5
		if air_dash and Input.is_action_just_pressed("sprint"):
			_try_dash(wish_dir)
		# Double Jump: a fresh press in the air, never while pinned to a ramp
		# (that would be a free launch off every wave).
		if Input.is_action_just_pressed("jump") and _air_jumps < item("double_jump") \
				and not is_on_wall():
			_air_jumps += 1
			velocity.y = maxf(velocity.y, 0.0) + jump_force * 1.1
			DustPuff.spawn(self, global_position, 0.8, Color(0.75, 0.6, 1.0))

	var was_on_floor := is_on_floor()
	move_and_slide()
	_clamp_to_ceiling()
	_clip_velocity_to_surfaces()
	if not on_floor and not is_on_floor():
		velocity.y -= gravity * delta * 0.5
	_limit_speed(delta)
	# Landing puff, only after real air time (surfing counts as air here), so
	# walking over a bump does not puff.
	if is_on_floor() and not was_on_floor and _off_floor_time > 0.35:
		DustPuff.spawn(self, global_position, 1.4)
	_off_floor_time = 0.0 if is_on_floor() else _off_floor_time + delta

	_distance = maxf(_distance, _progress() - _run_start_z)
	_update_progress()
	_update_camera(input.x, delta)
	_model.set_state(get_horizontal_speed(), is_surfing(), is_on_floor(), input.x,
		Vector2(input.x, input.y).length() > 0.1)
	_update_model(input.x, delta)

	_zooming = Input.is_action_pressed("zoom")
	_fire_timer = maxf(_fire_timer - delta, 0.0)
	if _shells == 0 and _fire_timer <= 0.0:
		_shells = 2
	if _attack_queued or Input.is_action_pressed("attack") or mouse_held(MOUSE_BUTTON_MASK_LEFT):
		_attack_buffer = ATTACK_BUFFER
	else:
		_attack_buffer = maxf(_attack_buffer - delta, 0.0)
	_attack_queued = false
	if _attack_buffer > 0.0 and _fire_timer <= 0.0 and not get_tree().paused:
		_attack_buffer = 0.0
		_shoot_fireball()
	_dash_timer = maxf(_dash_timer - delta, 0.0)
	_dash_fx = maxf(_dash_fx - delta * 2.5, 0.0)
	_hit_fx = maxf(_hit_fx - delta * 1.6, 0.0)
	_since_hit += delta
	health = minf(health, max_hp())
	if _since_hit > regen_delay and health < max_hp():
		health = minf(health + regen_per_second * delta, max_hp())
	if is_on_floor() or is_on_wall():
		_air_time = 0.0
		_dash_ready = true
		_air_jumps = 0
	else:
		_air_time += delta
	# A level that knows where its bottom is (Endless) respawns you as soon as
	# you drop below it, and never mid-flight. Hand-built levels have no
	# bottom, so they use the air timer.
	var bottom: float = course.kill_height(global_position) if course != null else -INF
	if bottom > -INF:
		if global_position.y < bottom or _air_time > tracked_fall_timeout:
			fell.emit()
	elif _air_time > fall_timeout:
		fell.emit()


## Works out whether your air strafe is gaining speed and, if not, why. The
## three classic mistakes: holding W, turning the mouse the opposite way to the
## strafe key, and turning faster than the speed allows (the wish direction
## swings behind you and the "acceleration" brakes instead).
func _coach_strafe(input: Vector2, wish_dir: Vector3, gained: float, delta: float) -> void:
	# Mouse events arrive once per rendered frame, not per physics tick, so
	# smooth the turn rate or it reads as "not turning" every other tick.
	_yaw_rate = lerpf(_yaw_rate, _mouse_yaw / delta, 1.0 - exp(-15.0 * delta))
	_mouse_yaw = 0.0
	_last_gain = gained / delta
	_strafe_gain = lerpf(_strafe_gain, _last_gain, 1.0 - exp(-6.0 * delta))
	var hint := ""
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if is_surfing() or absf(input.x) < 0.1:
		hint = ""
	elif input.y < -0.1:
		hint = "let go of W"
	elif absf(_yaw_rate) > 0.15 and signf(_yaw_rate) == signf(input.x):
		# Mouse right turns yaw negative; D is input.x > 0. Same sign = opposite ways.
		hint = "turn the mouse the same way as the key"
	elif flat.length() > 1.0 and wish_dir.dot(flat.normalized()) < 0.0:
		hint = "mouse too fast"
	elif absf(_yaw_rate) <= 0.15:
		hint = "turn the mouse while you strafe"
	# Hold a hint briefly so it can be read rather than flickering.
	_hint_hold -= delta
	if hint != "":
		_strafe_hint = hint
		_hint_hold = 0.5
	elif _hint_hold <= 0.0:
		_strafe_hint = ""


## For the strafe log: this tick's raw strafe gain (m/s per s), wish direction
## and smoothed mouse turn rate (rad/s, positive = turning left).
func get_strafe_debug() -> Dictionary:
	return {"gain": _last_gain, "wish": _last_wish, "yaw_rate": _yaw_rate}


## Speed per second your air strafe is adding right now (negative = losing).
func get_strafe_gain() -> float:
	return _strafe_gain


## Empty when the strafe is fine, otherwise what to fix.
func get_strafe_hint() -> String:
	return _strafe_hint


## Shift in the air. Dashes along your movement input, or straight ahead if you
## are not holding anything.
func _try_dash(wish_dir: Vector3) -> void:
	if not _dash_ready or _dash_timer > 0.0:
		return
	var dir := wish_dir
	if dir == Vector3.ZERO:
		dir = -global_basis.z
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		return
	dir = dir.normalized()

	var current := velocity.dot(dir)
	if current < dash_speed:
		velocity += dir * (dash_speed - current)
	_dash_ready = false
	_dash_timer = dash_cooldown
	_dash_fx = 1.0
	DustPuff.spawn(self, global_position + Vector3(0.0, 0.6, 0.0), 0.9, Color(0.9, 0.93, 1.0))


## Redirect velocity along every surface we touched this tick.
##
## This is the single most important function for surf feel, and Godot will not
## do it for you: in MOTION_MODE_GROUNDED, move_and_slide() slides the body's
## *position* along a wall but deliberately leaves `velocity` alone, so running
## into a wall does not steer you. That is right for a corridor shooter and
## fatal for surf -- without this the ramp holds you up but you never accelerate
## along it, you just hang there falling at gravity speed.
##
## Source's TryPlayerMove does the same thing (ClipVelocity against each plane
## it hits). Removing only the into-the-surface component leaves the along-the
## surface component untouched, so gravity's pull down the slope accumulates
## tick after tick -- that accumulation *is* your speed.
func _clip_velocity_to_surfaces() -> void:
	_surface_normal = Vector3.ZERO
	for i in get_slide_collision_count():
		var normal := get_slide_collision(i).get_normal()
		# Remember the ramp we are riding so the model can bank onto it.
		if _surface_normal == Vector3.ZERO and normal.y < cos(floor_max_angle):
			_surface_normal = normal
		if velocity.dot(normal) < 0.0:
			velocity = velocity.slide(normal)


## Optional soft drag above soft_speed (off by default), then Source's
## CheckVelocity: each axis clamped to max_velocity. Per axis, like Source,
## so falling is bounded too.
func _limit_speed(delta: float) -> void:
	if soft_drag > 0.0:
		var flat := Vector2(velocity.x, velocity.z)
		var speed := flat.length()
		if speed > soft_speed:
			var target := speed - (speed - soft_speed) * (1.0 - exp(-soft_drag * delta))
			flat *= target / speed
			velocity.x = flat.x
			velocity.z = flat.y
	# Endless caps horizontal speed by your level: eased down toward the cap
	# rather than clipped, so hitting it feels like drag, not a wall.
	var level_cap: float = course.speed_cap(_arsenal.level) * _boots() \
		if course != null and _arsenal != null else INF
	var flat_v := Vector2(velocity.x, velocity.z)
	if flat_v.length() > level_cap:
		var eased := level_cap + (flat_v.length() - level_cap) * exp(-4.0 * delta)
		flat_v *= eased / flat_v.length()
		velocity.x = flat_v.x
		velocity.z = flat_v.y
	var cap := max_velocity * _boots()
	velocity = velocity.clamp(Vector3.ONE * -cap, Vector3.ONE * cap)


## Quake's classic accelerate(). Only closes the gap between your current speed
## *along wish_dir* and the cap, so it can never push you past the cap in that
## direction -- but it says nothing about your total speed, which is exactly the
## loophole that air-strafing exploits.
## `rate_speed` is the wish speed the rate is based on, when it differs from
## the cap (Source's AirAccelerate: capped at 30 u/s, rate from 250 u/s).
func _accelerate(wish_dir: Vector3, wish_speed: float, accel: float, delta: float,
		rate_speed := -1.0) -> void:
	if wish_dir == Vector3.ZERO:
		return
	var current := velocity.dot(wish_dir)
	var add_speed := wish_speed - current
	if add_speed <= 0.0:
		return
	var rate := wish_speed if rate_speed < 0.0 else rate_speed
	velocity += wish_dir * minf(accel * rate * delta, add_speed)


func _start_slide() -> void:
	DustPuff.spawn(self, global_position, 1.1)
	if _slide_kick_timer <= 0.0:
		_slide_kick_timer = slide_kick_cooldown
		var flat := Vector3(velocity.x, 0.0, velocity.z)
		velocity += flat.normalized() * slide_kick
		_dash_fx = maxf(_dash_fx, 0.5)
	Sfx.play(self, "fireball", -14.0, 0.5)


## Low friction, a little steering, and slopes pull you along.
func _slide(wish_dir: Vector3, delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	var drop := maxf(speed, stop_speed) * slide_friction * delta
	var k := maxf(speed - drop, 0.0) / maxf(speed, 0.001)
	velocity.x *= k
	velocity.z *= k
	# Steer by turning the velocity toward where you hold, keeping its size.
	# Only with Slide Runes: without them a slide is committed to its line.
	var runes := item("slide_runes")
	if runes > 0 and wish_dir.length() > 0.1 and speed > 0.5:
		var turned := flat.normalized().slerp(wish_dir, minf(2.0 * runes * delta, 1.0)) * speed * k
		velocity.x = turned.x
		velocity.z = turned.z
	var n := get_floor_normal()
	var downhill := Vector3.DOWN - n * n.dot(Vector3.DOWN)
	velocity += downhill * gravity * delta


func chill(seconds: float) -> void:
	_chill = maxf(_chill, seconds)


## Ice pads (course/zones.gd) are nearly frictionless.
func _zone_friction() -> float:
	if course == null:
		return 1.0
	return Zones.get_value(course.zone_at(global_position), "friction", 1.0)


## Under the dungeon vault: kick as high as you like, but stop under it
## instead of flying out through the roof.
func _clamp_to_ceiling() -> void:
	if course == null or noclip:
		return
	var top: float = course.ceiling_height(global_position) - 2.5
	if global_position.y > top:
		global_position.y = top
		velocity.y = minf(velocity.y, 0.0)


func is_sliding() -> bool:
	return _sliding


func _slide_fx() -> void:
	if _slide_sparks == null:
		_slide_sparks = Sparks.trail(self, Color(1.0, 0.75, 0.45), 0.7, 36)
		_slide_sparks.position = Vector3(0, 0.1, 0)
		var pm := _slide_sparks.process_material as ParticleProcessMaterial
		pm.spread = 50.0
		pm.initial_velocity_min = 2.0
		pm.initial_velocity_max = 5.0
		pm.gravity = Vector3(0, -12.0, 0)
	if _slide_sparks.emitting != _sliding:
		_slide_sparks.emitting = _sliding


## Source's friction curve: linear in speed, but with a floor so you actually
## come to a stop instead of asymptoting.
func _apply_friction(delta: float) -> void:
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	var speed := flat.length()
	if speed < 0.1:
		velocity.x = 0.0
		velocity.z = 0.0
		return
	var drop := maxf(speed, stop_speed) * friction * _zone_friction() * delta
	var scale := maxf(speed - drop, 0.0) / speed
	velocity.x *= scale
	velocity.z *= scale


func _update_camera(strafe_input: float, delta: float) -> void:
	_cam_pivot.position.y = move_toward(_cam_pivot.position.y,
		1.6 - (slide_cam_drop if _sliding else 0.0), delta * 6.0)
	var speed := get_horizontal_speed()
	_best_speed = maxf(_best_speed, speed)
	var t := clampf(speed / fov_max_speed, 0.0, 1.0)
	# The dash punches the FOV out briefly, so it reads even when it added no
	# speed (which, by design, is most of the time).
	var target_fov := base_fov + fov_gain * t + 9.0 * _dash_fx
	if _zooming:
		target_fov = zoom_fov
	# Snappier into the zoom than the speed-driven drift, or aiming feels soupy.
	var rate := 14.0 if _zooming else 6.0
	_camera.fov = lerpf(_camera.fov, target_fov, 1.0 - exp(-rate * delta))
	var target_roll := deg_to_rad(-strafe_roll * strafe_input)
	_camera.rotation.z = lerpf(_camera.rotation.z, target_roll, 1.0 - exp(-8.0 * delta))
	_punch = lerpf(_punch, 0.0, 1.0 - exp(-18.0 * delta))
	_camera.rotation.x = _punch
	# Screen shake: squared, so small kicks stay subtle and blasts really hit.
	_shake = maxf(_shake - delta * 2.5, 0.0)
	var s := _shake * _shake * 0.35
	_camera.h_offset = randf_range(-s, s)
	_camera.v_offset = randf_range(-s, s)


## Lays the wizard over onto the ramp face and leans them into the turn.
##
## Standing bolt upright while skating a 50-degree wall looks wrong from behind,
## and this is the whole reason third person is worth having: the tilt is what
## makes the ramp read as a surface you are carving rather than one you are
## stuck to.
func _update_model(strafe_input: float, delta: float) -> void:
	if not _third_person:
		return

	var up := Vector3.UP
	if is_surfing() and _surface_normal != Vector3.ZERO:
		up = Vector3.UP.lerp(_surface_normal, model_bank).normalized()

	# Face the way we are actually travelling, not the way the mouse points.
	var fwd := Vector3(velocity.x, 0.0, velocity.z)
	if fwd.length_squared() < 1.0:
		fwd = -global_basis.z
	fwd = fwd.normalized()

	var right := fwd.cross(up)
	if right.length_squared() < 0.001:
		return
	right = right.normalized()
	fwd = up.cross(right).normalized()

	var target := Basis(right, up, -fwd).rotated(fwd, deg_to_rad(model_lean * strafe_input))
	var current := _model.global_transform.basis.get_rotation_quaternion()
	var blended := current.slerp(target.get_rotation_quaternion(), 1.0 - exp(-9.0 * delta))
	_model.global_transform = Transform3D(Basis(blended), global_position)


func _update_progress() -> void:
	# Only bank progress while actually riding something -- otherwise a long
	# fall past a segment would "unlock" a checkpoint you never reached.
	if course == null or not (is_on_floor() or is_surfing()):
		return
	var points: Array = course.checkpoints
	var here := _progress()
	for i in range(points.size() - 1, -1, -1):
		if here > course.checkpoint_progress(i) - 5.0:
			_checkpoint = i
			return


func _set_third_person(on: bool) -> void:
	_third_person = on
	_spring.spring_length = third_person_distance if on else 0.0
	_model.visible = on
	_viewmodel.visible = not on
	if not on:
		# Leave the model upright so it is not stuck mid-bank when we return.
		_model.transform = Transform3D.IDENTITY


func heal_full() -> void:
	health = max_hp()
	_since_hit = 99.0


func heal(amount: float) -> void:
	health = minf(health + amount, max_hp())


## Max health after items: Glass Cannon takes 30 a stack, never below 20.
func max_hp() -> float:
	return maxf(max_health + 15.0 * Profile.rank("vitality") - 30.0 * item("glass_cannon"), 20.0)


## Weapon fire-rate multiplier from items (Quick Cast, Momentum at speed).
func fire_rate_scale() -> float:
	var k := pow(0.9, item("quick_cast"))
	if get_horizontal_speed() > 40.0:
		k *= pow(0.8, item("momentum"))
	return k


func respawn(index: int) -> void:
	_checkpoint = index
	if course != null and index < course.checkpoints.size():
		_spawn = course.checkpoints[index]
	global_position = _spawn
	velocity = Vector3.ZERO
	_air_time = 0.0
	_dash_ready = true
	_dash_timer = 0.0
	rotation.y = spawn_yaw
	if course != null and index < course.checkpoints.size():
		rotation.y += course.checkpoint_heading(index)
	_pitch = 0.0
	_cam_pivot.rotation.x = 0.0


func is_surfing() -> bool:
	return is_on_wall() and not is_on_floor()


## Normal of the ramp currently being ridden, or zero when not surfing.
func get_surface_normal() -> Vector3:
	return _surface_normal


## Throw a fireball at whatever the crosshair is covering.
##
## The obvious version -- spawn at the camera, fly along the camera's forward --
## is wrong in third person. The camera sits several metres behind the wizard, so
## the fireball appeared behind you and travelled *parallel* to your aim rather
## than converging on it: it always passed beside what the crosshair was on.
##
## Instead: raycast from the camera through the screen centre to find the point
## you are actually pointing at, then throw from the wizard toward that point.
## Correct in both views, and the fireball comes out of the mage.
func set_weapon(w: String) -> void:
	weapon = w
	_fire_timer = 0.0
	_shells = 2
	_viewmodel.set_weapon(w)


func _weapon_cooldown() -> float:
	if weapon == "sword":
		return sword_cooldown * fire_rate_scale()
	if weapon == "shotgun":
		return shotgun_refire if _shells > 0 else shotgun_reload * fire_rate_scale()
	return fireball_cooldown * fire_rate_scale()


## Big Bolts and Piercing Bolts, on any bolt before it is added to the world.
func _apply_bolt_items(bolt: Fireball) -> void:
	var big := 1.0 + 0.35 * item("big_bolts")
	bolt.size_scale *= big
	bolt.enemy_radius *= big
	bolt.pierce = 2 * item("piercing")


func _shoot_fireball() -> void:
	if weapon == "sword":
		_fire_timer = _weapon_cooldown()
		_slash()
		return
	if weapon == "shotgun" and _shells <= 0:
		return
	if weapon == "shotgun":
		var barrel := 2 - _shells
		_shells -= 1
		var c := shotgun_charge()
		# Charged blasts sound heavier: louder and a little deeper.
		Sfx.play(self, "shotgun", 3.0 * c, (randf_range(1.05, 1.2) if barrel == 0 else randf_range(0.95, 1.05)) - 0.12 * c)
		_punch += 0.045 * (1.0 + 0.6 * c)
		_fire_timer = _weapon_cooldown()
		_viewmodel.fire_barrel(barrel, _fire_timer if _shells == 0 else 0.0)
	else:
		Sfx.play(self, "fireball", -4.0, randf_range(0.92, 1.08))
		Sfx.play(self, "cast", 0.0, randf_range(1.4, 1.6))
		_fire_timer = _weapon_cooldown()
		if _viewmodel.visible:
			_viewmodel.cast()

	var cam := _camera.global_position
	var look := -_camera.global_basis.z
	var eye := _cam_pivot.global_position
	# Start the aim ray level with the wizard rather than at the camera, but
	# still on the camera's centre line. In third person the camera sits metres
	# behind you, and a ray from there happily hits the ramp between camera and
	# player -- aiming you at your own feet.
	var start := cam + look * cam.distance_to(eye)
	var target := start + look * aim_distance

	var query := PhysicsRayQueryParameters3D.create(start, target)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.has("position"):
		target = hit["position"]

	# Out of the wizard, not out of the camera.
	var muzzle := eye
	var to_target := target - muzzle
	if to_target.length_squared() < 1.0:
		to_target = look
		target = muzzle + look * aim_distance
	muzzle += to_target.normalized() * 1.2

	var host := get_tree().current_scene
	if host == null:
		host = get_tree().root
	if weapon == "shotgun":
		_fire_pellets(host, muzzle, to_target.normalized())
		return
	var ball: Fireball = FIREBALL.instantiate()
	_apply_bolt_items(ball)
	host.add_child(ball)
	ball.global_position = muzzle
	ball.look_at(target, Vector3.UP)


## Shotgun: pellets spread evenly over a disc of the cone, with a little jitter,
## so the pattern is dependable rather than a lottery.
##
## Hitscan, like Quake: each pellet is resolved on the tick you click. A ray
## finds the wall it would stop at, then a pellet sweeps that whole stretch at
## once (fireball.gd's swept check, so items like Piercing still apply). What
## you see is a tracer from the gun's real muzzle and a puff where it lands.
func _fire_pellets(host: Node, muzzle: Vector3, dir: Vector3) -> void:
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
	var right := dir.cross(up).normalized()
	up = right.cross(dir).normalized()
	var c := shotgun_charge()
	var cone := tan(deg_to_rad(shotgun_spread * (1.0 - 0.35 * c)))
	var pellets := shotgun_pellets + 3 * item("extra_pellets") + roundi(4.0 * c)
	var reach := shotgun_range * (1.0 + 0.6 * c)
	var space := get_world_3d().direct_space_state
	var tick := 1.0 / Engine.physics_ticks_per_second
	var from_gun: Vector3 = _viewmodel.shotgun_muzzle() if _viewmodel.visible else muzzle
	# Purple at a jog, white-hot pink at full charge.
	var tint := Color(0.75, 0.35, 1.0).lerp(Color(1.0, 0.75, 1.0), c)
	var kills_before := _kills
	var blast_dist := INF
	for i in pellets:
		# Centre pellet, then rings by golden angle.
		var r := sqrt(float(i) / maxf(pellets - 1, 1)) * cone
		var a := i * 2.39996 + randf_range(-0.2, 0.2)
		var d := (dir + right * cos(a) * r + up * sin(a) * r).normalized()
		var end := muzzle + d * reach
		var q := PhysicsRayQueryParameters3D.create(muzzle, end)
		q.exclude = [get_rid()]
		var hit := space.intersect_ray(q)
		if hit.has("position"):
			end = hit["position"]
		var dist := muzzle.distance_to(end)
		if i == 0 and hit.has("position"):
			blast_dist = dist
		var p: Fireball = FIREBALL.instantiate()
		p.max_range = maxf(dist, 0.1)
		p.speed = (dist + 1.0) / tick
		p.enemy_radius = 2.2 * (1.0 + 0.35 * c)
		p.size_scale = 0.35
		_apply_bolt_items(p)
		p.tint = tint
		p.visible = false
		host.add_child(p)
		p.global_position = muzzle
		p.look_at(muzzle + d, Vector3.UP if absf(d.y) < 0.99 else Vector3.RIGHT)
		var killed := p.sweep(tick)
		Fireball.tracer(host, from_gun, end, tint)
		if hit.has("position") and not killed:
			Sparks.burst(self, end, tint, 4, 6.0, 0.6, 0.25)
	# Several goblins in one blast: a heavier shake and a rising crunch per
	# extra kill. ponytail: no hit-stop, it read as lag on the Mac.
	# Arcane blast-jump: a point-blank shot into a wall or the floor shoves you
	# away from it. Fire at your feet to pop up, at a ramp to kick off it.
	if blast_dist < blast_jump_range:
		velocity -= dir * blast_jump * (1.0 - blast_dist / blast_jump_range)
	var multi := _kills - kills_before
	if multi >= 2:
		shake(0.15 * multi)
		Sfx.play(self, "smack", 2.0, 0.8 + 0.15 * multi)


## Momentum magic, 0..1 from charge_speed_min to charge_speed_max.
func shotgun_charge() -> float:
	return clampf((get_horizontal_speed() - charge_speed_min)
		/ (charge_speed_max - charge_speed_min), 0.0, 1.0)


## A pellet or bolt killed something: the crosshair flashes a hit marker.
func hit_confirmed() -> void:
	_hit_marker = true


## True once per hit, for the HUD.
func take_hit_marker() -> bool:
	var h := _hit_marker
	_hit_marker = false
	return h


## Taken an arrow: lose a slice of speed.
##
## Speed is the resource the whole game runs on -- lose enough and you slide off
## the ramp by yourself -- so draining it is punishment and threat at once, and
## it never yanks control away the way a stun or a knockback would.
## `fraction` of your speed is lost; `damage` comes off your health.
func take_hit(fraction: float, damage := 0.0) -> void:
	if god:
		return
	fraction *= pow(0.75, item("thick_robe"))
	if damage > 0.0 and _since_hit >= hit_grace and health > 0.0:
		_since_hit = 0.0
		health -= damage * pow(0.75, item("thick_robe"))
		if health <= 0.0 and _phoenix_used < item("phoenix_feather"):
			_phoenix_used += 1
			health = 30.0
			_hit_fx = 0.0
			shake(0.8)
			boost_fx(1.5)
			var announcer := get_tree().get_first_node_in_group("announcer")
			if announcer != null:
				announcer.announce("PHOENIX!", Color(1.0, 0.6, 0.2))
		elif health <= 0.0:
			health = 0.0
			died.emit()
	velocity.x *= 1.0 - fraction
	velocity.z *= 1.0 - fraction
	_hit_fx = 1.0
	flow().on_hit()
	Sfx.play(self, "hit")


## Gold multiplier at the current speed, 1 upward.
func get_multiplier() -> int:
	return clampi(1 + int(get_horizontal_speed() / multiplier_step), 1, max_multiplier)


## Furthest point down the course reached this run, in metres.
func get_distance() -> float:
	return _distance


## A hazard volume, or anything else that should end the attempt.
func perish() -> void:
	if god:
		return
	fell.emit()


## Fly where you look: WASD, Space up, Shift fast. No collision, no falls.
func _noclip_move(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := _camera.global_basis * Vector3(input.x, 0.0, input.y)
	if Input.is_action_pressed("jump"):
		dir.y += 1.0
	var speed := 60.0 if Input.is_action_pressed("sprint") else 20.0
	velocity = dir.normalized() * speed
	global_position += velocity * delta
	_air_time = 0.0


func collect_coin(value: int) -> void:
	# Gold Sense (shop): +10% per rank, fractions carried to the next coin.
	_coin_bonus += value * 0.1 * Profile.rank("gold_sense")
	var extra := int(_coin_bonus)
	_coin_bonus -= extra
	_coins += value + extra


## How far along the course you are: z on a straight level, along the track
## on Endless.
func _progress() -> float:
	return course.progress_of(global_position) if course != null else global_position.z


func shake(amount: float) -> void:
	_shake = minf(_shake + amount, 1.5)


## An elite down: a heavy shake and a few frames of hit-stop, so it lands.
func big_kill() -> void:
	shake(0.9)
	Engine.time_scale = 0.08
	get_tree().create_timer(0.07, true, false, true).timeout.connect(
		func() -> void: Engine.time_scale = 1.0)


func arsenal() -> Arsenal:
	return _arsenal


func add_kill() -> void:
	_kills += 1
	# XP comes straight from the kill, worth more the faster you are going.
	# Not from coins: at surf speed you fly past most of them.
	if _arsenal != null:
		_arsenal.add_xp(2 + get_multiplier())
	var flat := Vector3(velocity.x, 0.0, velocity.z)
	if flat.length() > 5.0:
		velocity += flat.normalized() * kill_boost
	shake(0.12)
	flow().on_kill()
	if item("vampiric") > 0:
		heal(1.0 * item("vampiric"))
	if item("chain_lightning") > 0 and not _chaining:
		_chain_from(get_meta("last_kill_at", global_position))


## Stack count of an item from this run's chests.
func item(id: String) -> int:
	return _inventory.count(id) if _inventory != null else 0


func inventory() -> Inventory:
	return _inventory


## Swift Boots: strafe gain and top speed both scale with it.
func _boots() -> float:
	return 1.0 + 0.04 * item("swift_boots")


## Chain Lightning: the nearest live goblins to a kill die too, with a bolt
## drawn to each.
func _chain_from(at: Vector3) -> void:
	var targets: Array = []
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e) or e.get("_dying") == true:
			continue
		var d := e.global_position.distance_to(at)
		if d > 0.5 and d < 30.0:
			targets.append([d, e])
	targets.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_chaining = true
	for i in mini(2 * item("chain_lightning"), targets.size()):
		var e: Node3D = targets[i][1]
		_zap(at + Vector3(0, 1, 0), e.global_position + Vector3(0, 1, 0))
		e.die()
	_chaining = false


func _zap(from: Vector3, to: Vector3) -> void:
	var host := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var bolt := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	var length := from.distance_to(to)
	mesh.size = Vector3(0.25, 0.25, length)
	bolt.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.7, 0.85, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.6, 0.8, 1.0)
	mat.emission_energy_multiplier = 6.0
	bolt.material_override = mat
	host.add_child(bolt)
	bolt.global_position = (from + to) * 0.5
	if length > 0.01:
		bolt.look_at(to, Vector3.UP if absf((to - from).normalized().y) < 0.99 else Vector3.RIGHT)
	var tw := bolt.create_tween()
	tw.tween_property(bolt, "scale", Vector3(0.1, 0.1, 1.0), 0.18)
	tw.tween_callback(bolt.queue_free)


func flow() -> Flow:
	return $Flow


func get_coins() -> int:
	return _coins


func get_kills() -> int:
	return _kills


## Cleared at the start of a run, not on a checkpoint respawn -- dying to a
## goblin should cost you progress, not your whole purse.
func reset_score() -> void:
	_phoenix_used = 0
	heal_full()
	_coins = 0
	_kills = 0
	_distance = 0.0
	_run_start_z = _progress()
	flow().reset()
	if _inventory != null:
		_inventory.reset()
	if _arsenal != null:
		_arsenal.reset()
	if _fire_wave != null:
		_fire_wave.reset()
	_air_jumps = 0


## 0 just after firing, 1 when the next fireball is ready. Drives the crosshair.
func get_fire_ready() -> float:
	# The double barrel shows its state on the gun (the receiver gems and the
	# reload itself), so its crosshair stays still.
	if weapon == "shotgun":
		return 1.0
	var cooldown := _weapon_cooldown()
	if cooldown <= 0.0:
		return 1.0
	return clampf(1.0 - _fire_timer / cooldown, 0.0, 1.0)


func is_zooming() -> bool:
	return _zooming


## 1 right after being hit, decaying to 0. For UI feedback.
func get_hit_fx() -> float:
	return _hit_fx


## 1 right after a dash, decaying to 0. For camera and UI feedback.
## A punch of FOV and shake for boosts (breach walls).
func boost_fx(amount := 1.0) -> void:
	_dash_fx = maxf(_dash_fx, amount)


func fire_wave() -> FireWave:
	return _fire_wave


## Where the camera looks (the crosshair), in world space.
func get_aim_basis() -> Basis:
	return _camera.global_basis


func get_dash_fx() -> float:
	return _dash_fx


func get_horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func get_best_speed() -> float:
	return _best_speed


func get_checkpoint() -> int:
	return _checkpoint


## Left click with the sword: a crescent of violet light sweeps out ahead and
## cuts everything in a wide cone, runes included.
func _slash() -> void:
	var look := -_camera.global_basis.z
	var eye := _cam_pivot.global_position
	var cut := 0
	for group: String in ["enemies", "rune_targets"]:
		for node in get_tree().get_nodes_in_group(group):
			var e := node as Node3D
			if e == null or not is_instance_valid(e) or not e.has_method("die"):
				continue
			var to := e.global_position + Vector3.UP * 0.9 - eye
			if to.length() < slash_reach and look.dot(to.normalized()) > 0.6:
				e.die()
				cut += 1
	if cut > 0:
		_hit_marker = true
		shake(0.15)
	Sfx.play(self, "fireball", -6.0, randf_range(1.6, 1.8))
	Sfx.play(self, "zap", -6.0, randf_range(0.7, 0.8))
	if _viewmodel.visible:
		_viewmodel.slash()
	_crescent(eye + look * 1.5, look)


## The visible crescent: a thin glowing ring, flattened and flung forward.
func _crescent(at: Vector3, dir: Vector3) -> void:
	var host := get_tree().current_scene if get_tree().current_scene != null else get_tree().root
	var arc := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 24
	arc.mesh = torus
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.8, 0.6, 1.0, 0.85)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	arc.material_override = m
	arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(arc)
	arc.global_position = at
	arc.look_at(at + dir, Vector3.UP)
	arc.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	arc.scale = Vector3(2.0, 0.4, 0.6)
	var tw := arc.create_tween().set_parallel(true)
	tw.tween_property(arc, "global_position", at + dir * slash_reach * 0.8, 0.25)
	tw.tween_property(arc, "scale", Vector3(7.0, 0.4, 1.6), 0.25)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
	tw.chain().tween_callback(arc.queue_free)


## Holding the sword, you are the blade: anything you fly through is cut.
## Reach grows with speed, and each enemy is cut at most every quarter second.
func _cleave() -> void:
	var speed := get_horizontal_speed()
	if speed < 12.0:
		return
	var reach := cleave_reach + speed * 0.04
	var now := Time.get_ticks_msec()
	if _cleaved.size() > 256:
		_cleaved.clear()
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Node3D
		if e == null or not is_instance_valid(e) or not e.has_method("die"):
			continue
		if (e.global_position + Vector3.UP * 0.9).distance_to(global_position + Vector3.UP * 0.9) > reach:
			continue
		var id := e.get_instance_id()
		if now - int(_cleaved.get(id, -1000)) < 250:
			continue
		_cleaved[id] = now
		e.die()
		_hit_marker = true
		Sparks.burst(self, e.global_position + Vector3.UP, Color(0.8, 0.6, 1.0), 10, 8.0, 0.8, 0.3)
		Sfx.play(self, "smack", -4.0, randf_range(1.2, 1.4))
		if _viewmodel.visible:
			_viewmodel.slash()
