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
var two := false           # the last part: two people on one phone, touches only
var two_wait := 0
var two_balls := 0
var two_swings := 0
var two_was_shot := false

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

## The scorecard must add up after a real match through the 3D scene.
func tallies(st: RefCounted) -> void:
	for inn in st.scores:
		var runs := 0
		var out := 0
		for b in inn.bats:
			runs += b.r
			out += 1 if b.out != "" else 0
		if runs + inn.extras != inn.runs or out != inn.wickets:
			printerr("SMOKE scorecard mismatch: %d+%d/%d, %d out of %d" % [runs, inn.extras, inn.runs, out, inn.wickets])
			quit(1)
	print("  extras: ", st.scores.map(func(i): return [i.wides, i.noballs, i.byes, i.legbyes]))

func _start() -> void:
	main.opts.overs = [2, 5, 1][matches]
	main.start(matches % 2 == 0)
	main.game.auto_play = true
	if matches == 2:
		# Force a tie so the Super Over runs through the real scene.
		var g = main.game
		for i in 12:
			g.state.apply({"runs": 0, "extras": 0, "wicket": "", "legal": true, "boundary": 0})
		assert(g.state.super_over == 1)
		g.phase = g.S.RESULT
	main.game.finished.connect(func(r):
		var s = main.game.state.scores
		tallies(main.game.state)
		print("Match ", matches, ": ", r, "  ", s[0].runs, " v ", s[1].runs)
		if matches == 2 and main.game.state.super_over >= 1 and main.game.shown_super >= 1:
			used["super over"] = true
		matches += 1)

func _process(_delta: float) -> bool:
	frames += 1
	if finger_down.x >= 0:
		touch(finger_down, false)
		finger_down = Vector2(-1, -1)
		return false
	if two:
		return _two_players()
	if matches != last:
		if main.game:
			main.stop()
		if matches >= 3:
			return _begin_two()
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

func _begin_two() -> bool:
	two = true
	main.opts.overs = 1
	main.practice = false
	main.local2 = true
	main.start(true)
	two_wait = 10
	return false

func _two_players() -> bool:
	if two_wait > 0:
		two_wait -= 1
		return false
	var g = main.game
	var hud = main.hud
	if g.state.current().balls >= 4 or g.state.innings > 0 or frames > 200000:
		if two_swings == 0:
			printerr("SMOKE two players: no shot was played")
			quit(1)
			return true
		main.stop()
		main.local2 = false
		used["two players"] = true
		return _finish()
	if g.phase == g.S.WAIT and g.armed < 0.0:
		assert(hud.bowl_ui.visible and not hud.bat_ui.visible)
		tap(hud.bowl_button)
		two_wait = 8
	elif g.phase == g.S.WAIT:
		# The bowler has finished; the ball must wait for the batter's tap.
		assert(hud.bat_ui.visible and not hud.bowl_ui.visible and not g.marker.visible)
		if hud.arm_guard <= 0.0:
			finger_down = Vector2(640, 300)
			touch(finger_down)
			two_balls += 1
			two_wait = 3
	elif g.phase == g.S.FLIGHT and g.shot_input.is_empty() and g.clock >= g.delivery.arrive - 0.16:
		tap(hud.shots[2])
		two_wait = 2
		two_was_shot = true
	elif two_was_shot and not g.shot_input.is_empty():
		two_swings += 1
		two_was_shot = false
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
	for key in ["shot", "run button", "stance", "field", "replay", "swap sides", "super over", "two players"]:
		if not used.get(key, false):
			printerr("SMOKE missing " + key)
			quit(1)
			return true
	print("SMOKE OK after %d frames" % frames)
	quit(0)
	return true
