extends SceneTree
## Saves screenshots for visual checks: godot --path . -s tests/shots.gd -- <folder>
var main: Node
var f := 0
var out := ""
var stage := 0
var wait := 0

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func snap(name: String) -> void:
	root.get_texture().get_image().save_png(out + "/" + name + ".png")

func _process(_d: float) -> bool:
	f += 1
	wait += 1
	var g = main.game
	match stage:
		0:
			if f == 10:
				main.opts.night = false
				main.start(true)
				main.game.rng.seed = 5
				stage = 1
				wait = 0
		1:
			if wait == 40:
				g.toggle_stance()
			if wait == 70:
				snap("1_left_hander")
				g.toggle_stance()
				g.start_ball()
				stage = 2
		2:
			if g.phase == g.S.FLIGHT and g.shot_input.is_empty() and g.clock >= g.delivery.arrive - 0.12:
				g.swing("drive", 35.0)
			if g.can_run() and g.clock > 0.5 and not g.running.active and g.running.done == 0:
				g.call_run()
				wait = 0
			elif g.running != null and g.running.active and wait == 30:
				snap("2_running")
				stage = 3
			elif g.phase == g.S.WAIT:
				g.start_ball()
		3:
			main.stop()
			main.start(false)
			stage = 4
			wait = 0
		4:
			if wait == 30:
				g.toggle_around()
			if wait == 90:
				snap("3_bowling_round")
				main.hud._edit_field()
			if wait == 100:
				snap("4_field_editor")
				quit(0)
				return true
	if f > 3000:
		quit(1)
		return true
	return false
