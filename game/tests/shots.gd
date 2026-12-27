extends SceneTree
## Saves screenshots for visual checks: godot --path . -s tests/shots.gd -- <folder>
var main: Node
var f := 0
var out := ""
var flight_shot := false
var play_frames := 0

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func snap(name: String) -> void:
	root.get_texture().get_image().save_png(out + "/" + name + ".png")

func _process(_d: float) -> bool:
	f += 1
	if f == 20:
		snap("1_menu")
		main.opts.quality = 2
		main._apply_settings()
		main.start(true)
		main.game.rng.seed = 11
	if f == 60:
		snap("2_batting")
		main.game.start_ball()
	var g = main.game
	if g and f > 60 and f < 400:
		if g.phase == g.S.FLIGHT and g.shot_input.is_empty():
			if not flight_shot and g.clock > g.delivery.arrive * 0.6:
				snap("3_flight")
				flight_shot = true
			if g.clock >= g.delivery.arrive - 0.12:
				g.swing("loft", 30.0)
		if g.phase == g.S.PLAY:
			play_frames += 1
			if play_frames == 25:
				snap("4_play")
	if f == 400:
		main.stop()
		main.opts.night = true
		main.start(false)
	if f == 450:
		snap("5_bowling_night")
		quit(0)
		return true
	return false
