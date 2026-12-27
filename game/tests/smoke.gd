extends SceneTree
## Plays whole matches through the real 3D scene with automatic input, at high speed.
var main: Node
var frames := 0
var runs := 0
var balls_seen := 0

func _init() -> void:
	root.ready.connect(func(): pass)

func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func _start() -> void:
	main.opts.overs = 2
	main.start(runs % 2 == 0)
	main.game.auto_play = true
	main.game.finished.connect(func(r):
		print("Match ", runs, ": ", r, "  ", main.game.state.scores[0].runs, " v ", main.game.state.scores[1].runs)
		runs += 1)

var last_runs := -1

func _process(_delta: float) -> bool:
	frames += 1
	if runs != last_runs:
		if main.game:
			main.stop()
		if runs >= 2:
			print("SMOKE OK after %d frames" % frames)
			quit(0)
			return true
		last_runs = runs
		_start()
		return false
	var g = main.game
	if g.user_batting() and g.phase == g.S.FLIGHT and g.shot_input.is_empty() and g.clock >= g.delivery.arrive - 0.12:
		g.swing(["drive", "loft", "defend", "sweep"][frames % 4], float(frames % 180 - 90))
	if g.phase == g.S.WAIT and not g.last_ball.is_empty() and frames % 40 == 0:
		balls_seen += 1
		if balls_seen == 1:
			g.replay()
	if frames > 200000:
		printerr("SMOKE TIMEOUT")
		quit(1)
		return true
	return false
