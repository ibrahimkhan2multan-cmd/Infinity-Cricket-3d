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
		20: main.show_settings()
		39: snap("2_settings")
		40:
			main.modes.slot = "career"
			var m = main.modes
			m.career = {"season": 1, "played": 0, "won": 0, "lost": 0, "tied": 0, "titles": 0, "stats": {}}
			m.cup = Tournament.create("league", 0, 2, 1, m.rng)
			Tournament.advance(m.cup, m._names(), m.rng)
			m._show_cup()
		59:
			snap("3_career")
			main.modes.cup.champion = 0
			main.modes._show_cup()
		65: pass
		79: snap("4_champion")
		80:
			main.opts.quality = 3
			main.opts.show_fps = true
			main._apply_settings()
			main.show_setup(false, true)
			main.start(true)
		99: snap("5_two_bowler")
		100: main.hud._bowl_pressed()
		102: main.hud._bowl_pressed()
		119: snap("6_two_batter")
		120: main.game.start_ball(main.game.armed)
		158: snap("7_two_ball")
		160: quit(0)
	return false
