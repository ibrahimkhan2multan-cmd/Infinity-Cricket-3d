extends SceneTree
## Saves screenshots for visual checks: godot --path . -s tests/shots.gd -- <folder>
const Tournament = preload("res://scripts/core/tournament.gd")
var main: Node
var f := 0
var out := ""

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)

func snap(name: String) -> void:
	root.get_texture().get_image().save_png(out + "/" + name + ".png")

func _process(_d: float) -> bool:
	f += 1
	# Frames are only drawn just before each screenshot; this needs --fixed-fps.
	RenderingServer.render_loop_enabled = f % 20 >= 14
	match f:
		10: main.show_main()
		19: snap("1_main")
		20: main.lobby.show_start()
		39: snap("2_lan")
		40:
			main.lobby._create_room()
		59: snap("3_room")
		60:
			main.net.close()
			main.modes.cup = Tournament.create("worldcup", 0, 2, 1, main.modes.rng)
			Tournament.advance(main.modes.cup, main.modes._names(), main.modes.rng)
			main.modes._show_cup()
		79: snap("4_worldcup")
		80:
			main.modes.cup = {}
			main.modes.show_teams(0)
		99: snap("5_teams")
		100:
			main.show_setup(false)
		119: snap("6_setup")
		120:
			main.opts.weather = 2
			main.opts.night = true
			main.start(true)
		150:
			main.game.start_ball()
		238:
			snap("7_rain_night")
		240: quit(0)
	return false
