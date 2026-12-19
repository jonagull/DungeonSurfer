extends Node
class_name StrafeLog

## Records every physics tick of your movement to a CSV, so a play session can
## be read back afterwards: how far you swing the view to each side, how fast
## the mouse turns, and whether each strafe gained or lost speed.
##
## Only in debug runs with a window (F5 in the editor), never in tests or an
## exported game. Each play writes logs/strafe_<time>.csv in the project.

const UPM := 39.37

var _file: FileAccess
var _player: SurfPlayer
var _t := 0.0
var _last_speed := 0.0


func _ready() -> void:
	_player = get_parent() as SurfPlayer
	if _player == null or not OS.is_debug_build() or DisplayServer.get_name() == "headless":
		set_physics_process(false)
		return
	var dir := "res://logs" if OS.has_feature("editor") else "user://logs"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var path := "%s/strafe_%s.csv" % [dir, stamp]
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		set_physics_process(false)
		return
	print("strafe log: ", ProjectSettings.globalize_path(path))
	_file.store_line("t,state,speed_ups,vy,key,w,yaw_rate_dps,view_vs_vel_deg,wish_vs_vel_deg,ideal_deg,gain_ups,dspeed_ups,hint")


func _physics_process(delta: float) -> void:
	_t += delta
	var p := _player
	var flat := Vector3(p.velocity.x, 0.0, p.velocity.z)
	var speed := flat.length()
	var state := "surf" if p.is_surfing() else ("ground" if p.is_on_floor() else "air")
	var x := Input.get_axis("move_left", "move_right")
	var key := "D" if x > 0.1 else ("A" if x < -0.1 else "-")
	var w := 1 if Input.is_action_pressed("move_forward") else 0
	var dbg := p.get_strafe_debug()
	var view := -p.global_basis.z
	view.y = 0.0
	var view_ang := 0.0
	var wish_ang := 0.0
	if speed > 0.5:
		# Signed, positive = to the left of where you are flying.
		view_ang = rad_to_deg(flat.signed_angle_to(view, Vector3.UP))
		var wish: Vector3 = dbg["wish"]
		if wish != Vector3.ZERO:
			wish_ang = rad_to_deg(flat.signed_angle_to(wish, Vector3.UP))
	# The best wish angle from velocity: just past where your speed along it
	# drops under the air cap. Wider loses gain, narrower brakes.
	var ideal := rad_to_deg(acos(clampf(p.air_cap / maxf(speed, 0.01), 0.0, 1.0)))
	var dspeed := (speed - _last_speed) / maxf(delta, 0.0001)
	_last_speed = speed
	_file.store_line("%.3f,%s,%d,%.2f,%s,%d,%.0f,%.1f,%.1f,%.1f,%.0f,%.0f,%s" % [
		_t, state, roundi(speed * UPM), p.velocity.y, key, w,
		rad_to_deg(float(dbg["yaw_rate"])), view_ang, wish_ang, ideal,
		float(dbg["gain"]) * UPM, dspeed * UPM, p.get_strafe_hint()])


func _exit_tree() -> void:
	if _file != null:
		_file.close()
