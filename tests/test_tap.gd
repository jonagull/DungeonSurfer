## A trackpad tap (press and release in one instant) must still fire.
extends Node
func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	main.save_path = ""
	add_child(main)
	var player: SurfPlayer = main.get_node("Player")
	player.set_weapon("staff")
	for i in 30: await get_tree().physics_frame
	var shots := [0]
	get_tree().node_added.connect(func(n): if n is Fireball: shots[0] += 1)
	for k in 3:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			Input.parse_input_event(e)
		Input.flush_buffered_events()
		for i in 120: await get_tree().physics_frame
	print("taps 3 -> fireballs %d" % shots[0])
	# Double barrel: tap, tap (second barrel right behind), then a tap 0.1 s
	# before the reload ends must fire the moment it does.
	player.set_weapon("shotgun")
	var tap := func() -> void:
		for down in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = down
			Input.parse_input_event(e)
		Input.flush_buffered_events()
	var hz := Engine.physics_ticks_per_second
	var before: int = shots[0]
	tap.call()
	for i in 3: await get_tree().physics_frame
	var per: int = shots[0] - before
	tap.call()
	for i in int(player.shotgun_refire * hz) + 3: await get_tree().physics_frame
	var two: int = (shots[0] - before) / maxi(per, 1)
	for i in int((player.shotgun_reload - 0.1 - player.shotgun_refire) * hz): await get_tree().physics_frame
	var during: int = (shots[0] - before) / maxi(per, 1)
	tap.call()
	for i in 30: await get_tree().physics_frame
	var three: int = (shots[0] - before) / maxi(per, 1)
	print("double barrel: after 2 taps %d blasts, mid-reload %d, early tap -> %d" % [two, during, three])
	print("PASS" if before == 3 and two == 2 and during == 2 and three == 3 else "FAIL")
	get_tree().quit()
