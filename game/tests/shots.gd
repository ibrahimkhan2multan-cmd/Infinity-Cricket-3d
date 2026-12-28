extends SceneTree
## Saves screenshots for visual checks: godot --path . -s tests/shots.gd -- <folder>
var main: Node
var f := 0
var out := ""

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func snap(name: String) -> void:
	root.get_texture().get_image().save_png(out + "/" + name + ".png")

func _ball(runs := 0, wicket := "", how := "") -> Dictionary:
	return {"runs": runs, "extras": 0, "wicket": wicket, "how": how, "legal": true, "boundary": 0}

func _process(_d: float) -> bool:
	f += 1
	# Frames are only drawn just before each screenshot; this needs --fixed-fps.
	RenderingServer.render_loop_enabled = f % 20 >= 14
	var g = main.game
	match f:
		10: main.show_setup(false)
		19: snap("1_setup")
		20:
			main.opts.overs = 20
			main.start(false)
		59:
			snap("2_bowling")
		60:
			# A few overs of play, then open the scorecard.
			var wickets := [3, 17, 29]
			for i in 33:
				g.state.ensure_bowler(g.rng)
				g.state.apply(_ball(0, "Bowled", "b Zayan") if i in wickets else _ball([0, 1, 2, 4, 1, 0][i % 6]))
			var nb := _ball(1)
			nb.legal = false
			nb.noball = true
			nb.extras = 1
			g.state.apply(nb)
			g._ready_ball()
		79: snap("3_free_hit")
		80: main.hud._scorecard()
		99: snap("4_scorecard")
		100:
			main.hud._close()
			paused = false
			main.opts.overs = 1
			main.stop()
			main.start(true)
		110:
			for i in 12:
				g.state.apply(_ball(1))
			g.phase = g.S.RESULT
			g._next_ball()
		119: snap("5_super_over")
		120: quit(0)
	return false
