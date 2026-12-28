extends Node
## Tournament and World Cup screens, the team editor, and saving a match to finish later.
const Tournament = preload("res://scripts/core/tournament.gd")
const TeamData = preload("res://scripts/core/teams.gd")
const MatchState = preload("res://scripts/core/match_state.gd")
const AI = preload("res://scripts/core/ai.gd")
const Stats = preload("res://scripts/core/stats.gd")

const MATCH_SAVE := "user://match.save"
const CUP_SAVE := "user://tournament.save"
const CAREER_SAVE := "user://career.save"

var main: Node
var slot := "cup"       # which competition is on screen: "cup" or "career"
var cups := {"cup": {}, "career": {}}
var career := {}        # the career record; its current season is cups.career
var cup: Dictionary:
	get:
		return cups[slot]
	set(value):
		cups[slot] = value
var rng := RandomNumberGenerator.new()
var kind := "league"

func setup(owner_main: Node) -> void:
	main = owner_main
	rng.randomize()
	cups.cup = _read(CUP_SAVE)
	career = _read(CAREER_SAVE)
	cups.career = career.get("cup", {})

func _save_cup() -> void:
	if slot == "cup":
		_write(CUP_SAVE, cup)
	else:
		career.cup = cup
		_write(CAREER_SAVE, career)

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() < 4:
		return {}
	var data = f.get_var()
	return data if data is Dictionary else {}

static func _write(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_var(data)
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)

static func _delete(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)

# ---- Saving a match ----

func has_saved_match() -> bool:
	return not _read(MATCH_SAVE).is_empty()

## Saves after every ball. info says which tournament fixture this is, if any.
func track(game: Node, info: Dictionary) -> void:
	var save := func():
		if game.state.complete:
			_delete(MATCH_SAVE)
		elif game.phase == game.S.RESULT or game.phase == game.S.WAIT:
			_write(MATCH_SAVE, {"config": game.cfg, "state": game.state.to_dict(), "info": info})
	game.changed.connect(save)
	save.call()
	game.finished.connect(func(_result):
		_delete(MATCH_SAVE)
		if info.has("fixture"):
			slot = info.get("slot", "cup")
			if slot == "career":
				Stats.add(career, game.state, game.my_team)
			Tournament.record(cup, info.fixture, game.state)
			Tournament.advance(cup, _names(), rng)
			if slot == "career" and cup.champion == cup.user:
				career.titles += 1
			_save_cup())

func resume() -> void:
	var data := _read(MATCH_SAVE)
	if data.is_empty():
		main.show_main()
		return
	_open(data.config, data.info, data.state)

func _open(config: Dictionary, info: Dictionary, state: Dictionary) -> void:
	config.quality = main.opts.quality
	main.open_match(main.Match.new(), config)
	if not state.is_empty():
		main.game.restore_state(state)
		main.hud.refresh()
	track(main.game, info)
	main.hud.quit_requested.connect(func():
		main.stop()
		if info.has("fixture"):
			slot = info.get("slot", "cup")
			_show_cup()
		else:
			main.show_main())
	main.hud.restart_requested.connect(func():
		main.stop()
		config.bat_first = randf() < 0.5
		_open(config, info, {}))

# ---- Tournament ----

func _names() -> Array:
	return main.TEAMS.map(func(t): return t.name)

func _text(box: Container, text: String, size := 22) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	box.add_child(l)
	return l

func show_tournament() -> void:
	slot = "cup"
	if not cup.is_empty():
		_show_cup()
		return
	var box: VBoxContainer = main._screen("New competition")
	main._button(box, "Format: %s" % ("League: 6 teams, semi-finals, final" if kind == "league" else "World Cup: 2 groups of 4"), func():
		kind = "worldcup" if kind == "league" else "league"
		show_tournament())
	main._option(box, "team", "Your team", range(main.TEAMS.size()), _names())
	main._overs_row(box)
	main._option(box, "difficulty", "Difficulty", [0, 1, 2], AI.LEVELS)
	_text(box, "Other matches are simulated. Long formats take longer to simulate.", 18)
	main._button(box, "Start", func():
		cup = Tournament.create(kind, main.opts.team, main.opts.overs, main.opts.difficulty, rng)
		Tournament.advance(cup, _names(), rng)
		_save_cup()
		_show_cup())
	main._button(box, "Back", main.show_main)

func _table_text(group: int) -> String:
	var names := _names()
	var text := "Group %s\n" % "AB"[group] if cup.kind == "worldcup" else "Points table\n"
	for id in Tournament.standings(cup, group):
		var row: Dictionary = cup.table[id]
		text += "%s%s   P%d  W%d  L%d  Pts %d  NRR %+.2f\n" % ["> " if id == cup.user else "", names[id],
			row.p, row.w, row.l, row.pts, Tournament.net_run_rate(row)]
	return text

func _show_cup() -> void:
	var names := _names()
	var title := "World Cup" if cup.kind == "worldcup" else "Tournament"
	if slot == "career":
		title = "Career: season %d" % career.season
	var box: VBoxContainer = main._screen(title)
	if slot == "career":
		_text(box, "%s   Played %d  Won %d  Lost %d  Tied %d   Titles %d   %s" % [names[cup.user], career.played,
			career.won, career.lost, career.tied, career.titles, AI.LEVELS[cup.difficulty]], 18)
	var tables := HBoxContainer.new()
	tables.add_theme_constant_override("separation", 40)
	tables.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(tables)
	for g in cup.groups.size():
		_text(tables, _table_text(g), 18)
	var recent := ""
	for f in cup.fixtures.filter(func(f): return f.winner != -2).slice(-4):
		recent += "%s v %s: %s\n" % [names[f.a], names[f.b], f.text]
	_text(box, recent, 17)
	var next := Tournament.next_user_fixture(cup)
	if cup.champion >= 0:
		_text(box, "CHAMPIONS: %s%s" % [names[cup.champion], "  (that is you!)" if cup.champion == cup.user else ""], 32)
	elif next >= 0:
		var f: Dictionary = cup.fixtures[next]
		var other: int = f.b if f.a == cup.user else f.a
		main._button(box, "Play %s: v %s" % [{"group": "next match", "semi": "semi-final", "final": "THE FINAL"}[f.stage], names[other]],
			func(): _play(next))
	# Side by side, so the screen still fits under a long points table.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var buttons: Array[Button] = []
	if slot == "cup":
		buttons.append(main._button(row, "End this competition" if cup.champion < 0 else "Clear and start again", func():
			_drop_fixture_save()
			cup = {}
			_delete(CUP_SAVE)
			show_tournament()))
	else:
		if cup.champion >= 0:
			main._button(box, "Start season %d" % (career.season + 1), next_season)
			box.move_child(box.get_child(box.get_child_count() - 1), row.get_index())
		buttons.append(main._button(row, "Player statistics", show_stats))
		buttons.append(main._button(row, "Retire", _confirm_retire))
	buttons.append(main._button(row, "Back", main.show_main))
	for button in buttons:
		button.custom_minimum_size.x = 300

## A half-played match of the competition being removed must not come back.
func _drop_fixture_save() -> void:
	var info: Dictionary = _read(MATCH_SAVE).get("info", {})
	if info.has("fixture") and info.get("slot", "cup") == slot:
		_delete(MATCH_SAVE)

# ---- Career ----

func show_career() -> void:
	slot = "career"
	if not career.is_empty():
		_show_cup()
		return
	var box: VBoxContainer = main._screen("New career")
	_text(box, "Lead one team season after season. Win the title and the next season is harder.\nPlayer statistics are kept for every match you play.", 20)
	main._option(box, "team", "Your team", range(main.TEAMS.size()), _names())
	main._overs_row(box)
	main._option(box, "difficulty", "Starting difficulty", [0, 1, 2], AI.LEVELS)
	main._button(box, "Start career", func():
		slot = "career"
		career = {"season": 1, "played": 0, "won": 0, "lost": 0, "tied": 0, "titles": 0, "stats": {}}
		cup = Tournament.create("league", main.opts.team, main.opts.overs, main.opts.difficulty, rng)
		Tournament.advance(cup, _names(), rng)
		_save_cup()
		_show_cup())
	main._button(box, "Back", main.show_main)

func next_season() -> void:
	slot = "career"
	var harder: int = cup.difficulty + (1 if cup.champion == cup.user else 0)
	career.season += 1
	cup = Tournament.create("league", cup.user, cup.overs, mini(harder, 2), rng)
	Tournament.advance(cup, _names(), rng)
	_save_cup()
	_show_cup()

func _confirm_retire() -> void:
	var box: VBoxContainer = main._screen("Retire?")
	_text(box, "The career record and statistics will be deleted.")
	main._button(box, "Yes, delete it", func():
		slot = "career"
		_drop_fixture_save()
		career = {}
		cup = {}
		_delete(CAREER_SAVE)
		main.show_main())
	main._button(box, "Keep playing", show_career)

func show_stats() -> void:
	slot = "career"
	var box: VBoxContainer = main._screen("Player statistics")
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 24)
	box.add_child(grid)
	for head in ["Player", "Inns", "Runs", "Best", "Average", "Strike rate", "Wickets", "Economy"]:
		_text(grid, head, 18)
	for i in 11:
		var p: Dictionary = career.stats.get(i, Stats.blank_player())
		for value in [main.TEAMS[cup.user].players[i], str(p.inns), str(p.runs), str(p.best),
				"%.1f" % (float(p.runs) / p.outs) if p.outs > 0 else "-",
				"%.0f" % (p.runs * 100.0 / p.balls) if p.balls > 0 else "-",
				str(p.wickets), "%.1f" % (p.conceded * 6.0 / p.bowled) if p.bowled > 0 else "-"]:
			_text(grid, value, 18)
	main._button(box, "Back", show_career)

func _play(index: int) -> void:
	var f: Dictionary = cup.fixtures[index]
	var config := {"overs": cup.overs, "difficulty": cup.difficulty, "night": main.opts.night, "weather": main.opts.weather,
		"quality": main.opts.quality, "commentary": main.opts.commentary, "super_over": true, "practice": false,
		"bat_first": rng.randf() < 0.5, "tournament": true, "done_label": "Back to tournament",
		"teams": [main.TEAMS[f.a].duplicate(true), main.TEAMS[f.b].duplicate(true)]}
	# teams[0] is always fixture side a; my_team says which one the player controls.
	config.my_team = 0 if f.a == cup.user else 1
	_open(config, {"fixture": index, "slot": slot}, {})

# ---- Team editor ----

func show_teams(index := 0) -> void:
	var team: Dictionary = main.TEAMS[index]
	var box: VBoxContainer = main._screen("Edit team")
	var top := HBoxContainer.new()
	box.add_child(top)
	main._button(top, "Next team >", func(): show_teams((index + 1) % main.TEAMS.size())).custom_minimum_size.x = 220
	var name_edit := _edit(top, team.name, 300)
	name_edit.text_changed.connect(func(t: String): team.name = t if t.strip_edges() != "" else TeamData.DEFAULTS[index].name)
	var colors := HBoxContainer.new()
	colors.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(colors)
	for part in ["shirt", "trousers"]:
		var b: Button = main._button(colors, "%s colour" % part.capitalize(), func(): pass)
		b.custom_minimum_size.x = 260
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(60, 56)
		swatch.color = team[part]
		colors.add_child(swatch)
		b.pressed.connect(func():
			var at := 0
			for i in TeamData.KIT.size():
				if Color(TeamData.KIT[i]).is_equal_approx(team[part]):
					at = i
			team[part] = Color(TeamData.KIT[(at + 1) % TeamData.KIT.size()])
			swatch.color = team[part])
	var grid := GridContainer.new()
	grid.columns = 4
	box.add_child(grid)
	for i in 11:
		var e := _edit(grid, team.players[i], 200)
		e.placeholder_text = "Player %d" % (i + 1)
		e.text_changed.connect(func(t: String): team.players[i] = t if t.strip_edges() != "" else TeamData.DEFAULTS[index].players[i])
	_text(box, "6th name keeps wicket. 7th to 11th bowl: fast, fast, medium, off spin, leg spin.", 18)
	main._button(box, "Save", func():
		TeamData.save_all(main.TEAMS)
		main.show_settings())
	main._button(box, "Reset this team", func():
		main.TEAMS[index] = TeamData.DEFAULTS[index].duplicate(true)
		TeamData.save_all(main.TEAMS)
		show_teams(index))

func _edit(box: Container, text: String, width: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.max_length = 16
	e.custom_minimum_size = Vector2(width, 50)
	box.add_child(e)
	return e
