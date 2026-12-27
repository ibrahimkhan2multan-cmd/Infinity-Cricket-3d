extends SceneTree
## Plays whole matches through the real 3D scene. Batting uses real screen touches.
var main: Node
var frames := 0
var matches := 0
var last := -1
var used := {}
var replayed := false
var replay_runs := -1
var finger_down := Vector2(-1, -1)

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func touch(pos: Vector2, pressed := true) -> void:
	var e := InputEventScreenTouch.new()
	e.position = root.get_final_transform() * pos
	e.pressed = pressed
	Input.parse_input_event(e)

func tap(c: Control) -> void:
	finger_down = c.get_global_rect().get_center()
	touch(finger_down)

func _start() -> void:
	main.opts.overs = 2
	main.start(matches % 2 == 0)
	main.game.auto_play = true
	main.game.finished.connect(func(r):
		var s = main.game.state.scores
		print("Match ", matches, ": ", r, "  ", s[0].runs, " v ", s[1].runs)
		matches += 1)

func _process(_delta: float) -> bool:
	frames += 1
	if finger_down.x >= 0:
		touch(finger_down, false)
		finger_down = Vector2(-1, -1)
		return false
	if matches != last:
		if main.game:
			main.stop()
		if matches >= 3:
			return _finish()
		last = matches
		_start()
		return false
	var g = main.game
	var hud = main.hud
	if hud.overlay != null:
		return false
	if g.user_batting():
		if g.phase == g.S.FLIGHT and g.shot_input.is_empty() and g.clock >= g.delivery.arrive - 0.16:
			# Point the wheel, then tap a shot button.
			var wheel: Vector2 = hud.pad.get_global_rect().get_center()
			touch(wheel + Vector2(60, -60))
			touch(wheel + Vector2(60, -60), false)
			tap(hud.shots[[2, 3, 0, 1][frames % 4]])
			used["shot"] = true
		elif g.can_run() and hud.runs[0].visible and hud.run_guard <= 0.0 and g.clock > 0.6 and frames % 25 == 0:
			tap(hud.runs[0])
			used["run button"] = true
		elif g.phase == g.S.WAIT and frames % 50 == 0 and not used.has("stance"):
			var before: int = g.hand()
			g.toggle_stance()
			assert(g.hand() == -before)
			used["stance"] = true
	elif g.phase == g.S.WAIT:
		if not used.has("field"):
			hud._edit_field()
			var editor = hud.overlay
			var spot: Vector2 = editor.to_screen(Vector2(editor.spots[3].x * editor.hand, editor.spots[3].y))
			var down := InputEventMouseButton.new()
			down.button_index = MOUSE_BUTTON_LEFT
			down.pressed = true
			down.position = spot
			editor._gui_input(down)
			var drag := InputEventMouseMotion.new()
			drag.position = spot + Vector2(40, 30)
			editor._gui_input(drag)
			editor.done.emit(editor.preset, editor.spots)
			assert(g.field_preset == "Custom")
			g.toggle_around()
			g.cycle_throw()
			used["field"] = true
	if g.phase == g.S.WAIT and not g.last_ball.is_empty() and not replayed and g.last_ball.outcome.runs > 0 and g.last_ball.outcome.boundary == 0 and g.last_ball.outcome.shot.hit:
		replay_runs = g.last_ball.outcome.runs
		g.replay()
		replayed = g.phase == g.S.FLIGHT
	if replayed and g.replaying and g.phase == g.S.RESULT and not used.has("replay"):
		if g.running != null and g.running.done == replay_runs:
			used["replay"] = true
		else:
			printerr("SMOKE replay ran %s, expected %d" % [g.running.done if g.running else "nothing", replay_runs])
			quit(1)
			return true
	if frames > 200000:
		printerr("SMOKE TIMEOUT")
		quit(1)
		return true
	return false

func _finish() -> bool:
	# Practice mode: switch from batting to bowling and back.
	main.practice = true
	main.start(true)
	main.game.swap_sides()
	var bowling: bool = not main.game.user_batting()
	main.game.swap_sides()
	if bowling and main.game.user_batting():
		used["swap sides"] = true
	print("Used: ", used.keys())
	for key in ["shot", "run button", "stance", "field", "replay", "swap sides"]:
		if not used.get(key, false):
			printerr("SMOKE missing " + key)
			quit(1)
			return true
	print("SMOKE OK after %d frames" % frames)
	quit(0)
	return true
