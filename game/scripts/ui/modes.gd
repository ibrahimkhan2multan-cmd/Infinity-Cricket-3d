extends Node
## Tournament and World Cup screens, the team editor, and saving a match to finish later.
const Tournament = preload("res://scripts/core/tournament.gd")
const TeamData = preload("res://scripts/core/teams.gd")
const MatchState = preload("res://scripts/core/match_state.gd")
const AI = preload("res://scripts/core/ai.gd")

const MATCH_SAVE := "user://match.save"
const CUP_SAVE := "user://tournament.save"

var main: Node
var cup := {}
var rng := RandomNumberGenerator.new()
var kind := "league"

func setup(owner_main: Node) -> void:
	main = owner_main
	rng.randomize()
	cup = _read(CUP_SAVE)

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
			Tournament.record(cup, info.fixture, game.state)
			Tournament.advance(cup, _names(), rng)
			_write(CUP_SAVE, cup))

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
		_write(CUP_SAVE, cup)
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
	var box: VBoxContainer = main._screen("World Cup" if cup.kind == "worldcup" else "Tournament")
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
	main._button(box, "End this competition" if cup.champion < 0 else "Clear and start again", func():
		cup = {}
		_delete(CUP_SAVE)
		if _read(MATCH_SAVE).get("info", {}).has("fixture"):
			_delete(MATCH_SAVE)
		show_tournament())
	main._button(box, "Back", main.show_main)

func _play(index: int) -> void:
	var f: Dictionary = cup.fixtures[index]
	var config := {"overs": cup.overs, "difficulty": cup.difficulty, "night": main.opts.night, "weather": main.opts.weather,
		"quality": main.opts.quality, "commentary": main.opts.commentary, "super_over": true, "practice": false,
		"bat_first": rng.randf() < 0.5, "tournament": true, "done_label": "Back to tournament",
		"teams": [main.TEAMS[f.a].duplicate(true), main.TEAMS[f.b].duplicate(true)]}
	# teams[0] is always fixture side a; my_team says which one the player controls.
	config.my_team = 0 if f.a == cup.user else 1
	_open(config, {"fixture": index}, {})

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
