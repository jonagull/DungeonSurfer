extends Node
# Flow is the arcade score. It must sit at 1.0 when you are slow, build when you
# are fast in the air, never pass its cap, and make the same kill pay more at
# speed. Each of these fails quietly -- a flow that never builds just looks like
# a player who is not good yet.

var _failures: Array[String] = []


func _ready() -> void:
	var main: Node = load("res://main.tscn").instantiate()
	add_child(main)
	var player: SurfPlayer = main.get_node("Player")
	var flow: Flow = player.flow()
	await get_tree().physics_frame

	# Standing still on the spawn.
	main._start_run()
	for tick in 120:
		await get_tree().physics_frame
	_check("flow stays 1.0 standing still (%.2f)" % flow.flow, is_equal_approx(flow.flow, 1.0))

	# The same kill, standing still.
	player.velocity = Vector3.ZERO
	flow.flow = 1.0
	flow.on_kill()
	var slow_kill := flow.last_kill_points

	# Fast in the air, far from any geometry. Keep topping speed up so gravity
	# and the air cap do not matter; 60 s of flow_gain is far past the cap.
	player.global_position = Vector3(40000, 5000, 40000)
	flow.flow = 1.0
	var rose := false
	for tick in 120 * 30:
		player.velocity = Vector3(0, 0, 60.0)
		player._air_time = 0.0   # no fall timeout: this is a test rig, not a fall
		await get_tree().physics_frame
		if tick == 120 and flow.flow > 1.2:
			rose = true
	_check("flow rises when fast in the air", rose)
	_check("flow reaches and holds max_flow (%.2f)" % flow.flow,
		is_equal_approx(flow.flow, flow.max_flow))

	player.velocity = Vector3(0, 0, 60.0)
	flow.on_kill()
	var fast_kill := flow.last_kill_points
	print("  kill at rest: %d   kill at speed + full flow: %d" % [slow_kill, fast_kill])
	_check("a fast kill pays at least 3x a standing one", fast_kill >= slow_kill * 3)

	flow.on_fall()
	_check("on_fall() resets flow", is_equal_approx(flow.flow, 1.0))
	flow.reset()
	_check("reset() clears score", flow.score == 0)

	print("")
	if _failures.is_empty():
		print("PASS")
	else:
		for f in _failures:
			print("FAIL: " + f)
	get_tree().quit()


func _check(what: String, ok: bool) -> void:
	print("  %s: %s" % [what, str(ok)])
	if not ok:
		_failures.append(what)
