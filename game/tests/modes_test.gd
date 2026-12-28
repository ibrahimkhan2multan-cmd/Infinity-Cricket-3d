extends SceneTree
## Tournament rules, saving and resuming, team editing and the menu screens.
const Tournament = preload("res://scripts/core/tournament.gd")
const Sim = preload("res://scripts/core/sim.gd")
const TeamData = preload("res://scripts/core/teams.gd")
const Stats = preload("res://scripts/core/stats.gd")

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
	for path in ["user://match.save", "user://tournament.save", "user://career.save", "user://teams.cfg"]:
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
	if frames == 7:
		_career()
		_settings()
	if frames > 8:
		for path in ["user://match.save", "user://tournament.save", "user://career.save", "user://teams.cfg", "user://settings.cfg"]:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		print("MODES: %d passed, %d failed" % [passes, fails])
		quit(1 if fails else 0)
		return true
	return false

func _finish_match() -> void:
	var g = main.game
	while not g.state.complete:
		Sim.play_ball(g.state, 1, g.rng)
	g.phase = g.S.RESULT
	g._next_ball()

func _career() -> void:
	var modes = main.modes
	main.opts.overs = 2
	main.opts.team = 4
	main.opts.difficulty = 0
	modes.cups.career = {}
	modes.career = {}
	modes.show_career()
	modes.slot = "career"
	modes.career = {"season": 1, "played": 0, "won": 0, "lost": 0, "tied": 0, "titles": 0, "stats": {}}
	modes.cup = Tournament.create("league", 4, 2, 0, modes.rng)
	Tournament.advance(modes.cup, modes._names(), modes.rng)
	var cup_before: String = var_to_str(modes.cups.cup)
	var games := 0
	while modes.cup.champion < 0 and games < 10:
		modes._play(Tournament.next_user_fixture(modes.cup))
		var mine: int = main.game.my_team
		var state = main.game.state
		_finish_match()
		games += 1
		var runs := 0
		var s: Dictionary = (state.scores if state.history.is_empty() else state.history[0].scores)[0 if (state.batting_first if state.history.is_empty() else state.history[0].batting_first) == mine else 1]
		for b in s.bats:
			runs += b.r
		check(runs == s.runs - s.extras + 0, "batters' runs add up to the total less extras (%d, %d, %d)" % [runs, s.runs, s.extras])
		main.hud.quit_requested.emit()
	var career: Dictionary = modes.career
	check(career.played == games and career.won + career.lost + career.tied == games, "career record counts every match")
	var total := 0
	for i in career.stats:
		total += career.stats[i].runs
	check(total > 0, "player runs recorded")
	check(var_to_str(modes.cups.cup) == cup_before, "career leaves the other tournament alone")
	var reread: Dictionary = modes._read(modes.CAREER_SAVE)
	check(reread.played == games and reread.cup.champion == modes.cup.champion, "career saved")
	modes.show_stats()
	modes.next_season()
	check(modes.career.season == 2 and modes.cup.champion < 0, "second season starts")
	# Two players on one phone: a saved match keeps that setting.
	main.show_setup(false, true)
	main.start(true)
	check(main.game.human_bats() and main.game.human_bowls(), "both sides are people")
	main.stop()
	modes.resume()
	check(main.game.shared(), "resumed as two players")
	main.stop()
	main.local2 = false

func _settings() -> void:
	for quality in 4:
		main.opts.quality = quality
		main._apply_settings()
		main.show_setup(false)
		main.start(true)
		check(main.sfx._bed.playing, "crowd murmur plays in a match")
		main.stop()
		check(not main.sfx._bed.playing, "and stops outside it")
	main.opts.crowd = 0
	main._apply_settings()
	main.start(true)
	check(not main.sfx._bed.playing, "crowd volume off")
	main.stop()
	main.opts.fps = 30
	main._apply_settings()
	check(Engine.max_fps == 30, "frame limit applies")
	main.opts.fps = 0
	main.opts.quality = 1
	main._apply_settings()
	main.show_settings()
