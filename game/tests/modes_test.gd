extends SceneTree
## Tournament rules, saving and resuming, team editing and the menu screens.
const Tournament = preload("res://scripts/core/tournament.gd")
const Sim = preload("res://scripts/core/sim.gd")
const TeamData = preload("res://scripts/core/teams.gd")

var fails := 0
var passes := 0
var main: Node
var frames := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		printerr("FAIL: " + what)

func _initialize() -> void:
	for path in ["user://match.save", "user://tournament.save", "user://teams.cfg"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var names: Array = TeamData.DEFAULTS.map(func(t): return t.name)
	check(TeamData.DEFAULTS.size() == 8, "eight teams")
	for t in TeamData.DEFAULTS:
		check(t.players.size() == 11, t.name + " has eleven")
	for kind in ["league", "worldcup"]:
		for n in 4:
			var cup := Tournament.create(kind, n, 2, 1, rng)
			Tournament.advance(cup, names, rng)
			var guard := 0
			# Play the user's fixtures through the simulator until there is a champion.
			while cup.champion < 0 and guard < 20:
				guard += 1
				var i := Tournament.next_user_fixture(cup)
				if i < 0:
					break
				var f: Dictionary = cup.fixtures[i]
				Tournament.record(cup, i, Sim.play_match([names[f.a], names[f.b]], 2, 0, 1, rng))
				Tournament.advance(cup, names, rng)
			check(cup.champion >= 0, "%s %d has a champion" % [kind, n])
			var groups: int = cup.fixtures.filter(func(f): return f.stage == "group").size()
			check(groups == (15 if kind == "league" else 12), "group fixtures %d" % groups)
			check(cup.fixtures.size() == groups + 3, "two semis and a final")
			var points := 0
			for id in cup.table:
				points += cup.table[id].pts
			check(points == groups * 2, "two points per group match, got %d" % points)

func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
	if frames == 3:
		# Every menu screen builds.
		main.show_main()
		main.show_settings()
		main.show_help()
		main.show_setup(false)
		main.modes.show_teams(5)
		main.modes.show_tournament()
		main.lobby.show_start()
		# A renamed team is saved and loaded.
		main.TEAMS[0].name = "My XI"
		main.TEAMS[0].players[3] = "Ibby"
		TeamData.save_all(main.TEAMS)
		var back := TeamData.load_all()
		check(back[0].name == "My XI" and back[0].players[3] == "Ibby", "team edits persist")
		# Save part way through a match and resume it.
		main.opts.overs = 5
		main.practice = false
		main.start(true)
		for i in 9:
			Sim.play_ball(main.game.state, 1, main.game.rng)
		main.game._ready_ball()
		var before: String = var_to_str(main.game.state.scores)
		main.stop()
		check(main.modes.has_saved_match(), "match was saved")
		main.modes.resume()
		check(var_to_str(main.game.state.scores) == before, "resumed with the same scorecard")
		main.stop()
	if frames == 6:
		# A tournament match played in the 3D scene counts in the table, whichever side the player is.
		main.opts.overs = 1
		main.opts.team = 2
		main.modes.kind = "worldcup"
		main.modes.cup = Tournament.create("worldcup", 2, 1, 1, main.modes.rng)
		Tournament.advance(main.modes.cup, main.modes._names(), main.modes.rng)
		var index := Tournament.next_user_fixture(main.modes.cup)
		main.modes._play(index)
		var g = main.game
		var f: Dictionary = main.modes.cup.fixtures[index]
		check(g.cfg.teams[g.my_team].name == main.TEAMS[2].name, "player controls their own team")
		while not g.state.complete:
			Sim.play_ball(g.state, 1, g.rng)
		g.phase = g.S.RESULT
		g._next_ball()
		check(main.modes.cup.fixtures[index].winner != -2 and main.modes.cup.table[2].p == 1, "result recorded")
		check(not main.modes.has_saved_match(), "finished match is not offered again")
		main.hud.quit_requested.emit()
		check(main.game == null and main.menu != null, "back to the tournament screen")
	if frames > 8:
		for path in ["user://match.save", "user://tournament.save", "user://teams.cfg", "user://settings.cfg"]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		print("MODES: %d passed, %d failed" % [passes, fails])
		quit(1 if fails else 0)
		return true
	return false
