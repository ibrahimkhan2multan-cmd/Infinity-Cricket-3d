extends Node
## Menus and match start/stop.
const Match = preload("res://scripts/match/match.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const Sfx = preload("res://scripts/match/sfx.gd")
const UiTheme = preload("res://scripts/ui/theme.gd")
const AI = preload("res://scripts/core/ai.gd")
const Lan = preload("res://scripts/net/lan.gd")
const Lobby = preload("res://scripts/ui/lobby.gd")
const Modes = preload("res://scripts/ui/modes.gd")
const TeamData = preload("res://scripts/core/teams.gd")

const SAVE := "user://settings.cfg"
const QUALITY := ["Low", "Medium", "High", "Ultra"]
const LOUD := [0.0, 0.35, 0.7, 1.0]
const LOUD_NAMES := ["Off", "Low", "Medium", "High"]

var TEAMS: Array = TeamData.load_all()
var opts := {"team": 0, "opponent": 1, "overs": 2, "difficulty": 1, "night": false, "super_over": true, "quality": 1, "effects": 2, "crowd": 2, "fps": 60, "show_fps": false, "resolution": 0.0, "player_name": "", "player_id": "", "weather": 0, "commentary": true}
var sfx: Node
var layer: CanvasLayer
var menu: Control
var game: Node3D
var hud: Control
var practice := false
var local2 := false   # two people sharing this phone
var net: Node
var lobby: Node
var modes: Node

func _ready() -> void:
	_load()
	sfx = Sfx.new()
	add_child(sfx)
	_apply_settings()
	layer = CanvasLayer.new()
	add_child(layer)
	if opts.player_id == "":
		opts.player_id = "%08x%08x" % [randi(), Time.get_ticks_usec()]
		_save()
	net = Lan.new()
	net.name = "Lan"   # must match on both phones
	add_child(net)
	lobby = Lobby.new()
	add_child(lobby)
	lobby.setup(self)
	modes = Modes.new()
	add_child(modes)
	modes.setup(self)
	show_main()

func _load() -> void:
	var f := ConfigFile.new()
	if f.load(SAVE) == OK:
		for k in opts:
			opts[k] = f.get_value("opts", k, opts[k])
		if not f.get_value("opts", "sound", true):   # setting from before 0.5.0
			opts.effects = 0
			opts.crowd = 0

func _save() -> void:
	var f := ConfigFile.new()
	for k in opts:
		f.set_value("opts", k, opts[k])
	f.save(SAVE)

func _apply_settings() -> void:
	sfx.volume = LOUD[opts.effects]
	sfx.set_crowd(LOUD[opts.crowd])
	Engine.max_fps = opts.fps   # 0 leaves it to the screen
	var vp := get_viewport()
	vp.scaling_3d_scale = opts.resolution if opts.resolution > 0.0 else [0.67, 0.85, 1.0, 1.0][opts.quality]
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][opts.quality]

func _screen(title: String) -> VBoxContainer:
	if menu:
		menu.queue_free()
	menu = ColorRect.new()
	menu.color = Color("071a12")
	menu.theme = UiTheme.make()
	layer.add_child(menu)
	menu.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	menu.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	center.add_child(box)
	var l := Label.new()
	l.text = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 44)
	l.add_theme_color_override("font_color", Color("ffcc33"))
	box.add_child(l)
	return box

func _button(box: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(460, 52)
	b.pressed.connect(func():
		sfx.play("click")
		action.call())
	box.add_child(b)
	return b

## A button that cycles through values and stores the choice.
func _option(box: Container, key: String, label: String, values: Array, names: Array) -> void:
	var b := _button(box, "", func(): pass)
	var show_value := func(): b.text = "%s:  %s" % [label, names[values.find(opts[key])]]
	show_value.call()
	b.pressed.connect(func():
		opts[key] = values[(values.find(opts[key]) + 1) % values.size()]
		show_value.call()
		_save()
		_apply_settings())

## The middle button steps through the usual lengths; - and + set any other.
func _overs_row(box: Container, after := Callable()) -> void:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	var minus := _button(row, "-", func(): pass)
	var value := _button(row, "", func(): pass)
	var plus := _button(row, "+", func(): pass)
	minus.custom_minimum_size.x = 90
	plus.custom_minimum_size.x = 90
	value.custom_minimum_size.x = 260
	var change := func(overs: int):
		opts.overs = clampi(overs, 1, 50)
		value.text = "Overs:  %d" % opts.overs
		_save()
		if after.is_valid():
			after.call()
	change.call(opts.overs)
	minus.pressed.connect(func(): change.call(opts.overs - 1))
	plus.pressed.connect(func(): change.call(opts.overs + 1))
	value.pressed.connect(func():
		var usual := [2, 5, 10, 20, 50]
		var higher := usual.filter(func(n): return n > opts.overs)
		change.call(higher[0] if not higher.is_empty() else usual[0]))

func show_main() -> void:
	var box := _screen("INFINITY CRICKET")
	if modes.has_saved_match():
		_button(box, "Resume saved match", modes.resume)
	_button(box, "Quick Match", func(): show_setup(false))
	_button(box, "Career", modes.show_career)
	_button(box, "Tournament / World Cup", modes.show_tournament)
	_button(box, "Multiplayer (LAN)", lobby.show_start)
	_button(box, "Two players, one phone", func(): show_setup(false, true))
	_button(box, "Practice (nets)", func(): show_setup(true))
	_button(box, "Settings", show_settings)
	_button(box, "How to play", show_help)

func show_setup(is_practice: bool, two_players := false) -> void:
	practice = is_practice
	local2 = two_players
	var box := _screen("Practice" if practice else ("Two players" if local2 else "Quick Match"))
	var names := TEAMS.map(func(t): return t.name)
	_option(box, "team", "Player 1" if local2 else "Your team", range(TEAMS.size()), names)
	_option(box, "opponent", "Player 2" if local2 else "Opponent", range(TEAMS.size()), names)
	if not practice:
		_overs_row(box)
	_option(box, "difficulty", "Fielding" if local2 else "Difficulty", [0, 1, 2], AI.LEVELS)
	_option(box, "night", "Time", [false, true], ["Day", "Night"])
	_option(box, "weather", "Weather", [0, 1, 2], ["Clear", "Overcast", "Rain"])
	if not practice and not local2:
		_option(box, "super_over", "Tie", [true, false], ["Super Over", "Stays a tie"])
	if local2:
		_button(box, "Player 1 bats first", func(): start(true))
		_button(box, "Player 2 bats first", func(): start(false))
	elif practice:
		_button(box, "Practise batting", func(): start(true))
		_button(box, "Practise bowling", func(): start(false))
	else:
		_button(box, "Toss", show_toss)
	_button(box, "Back", show_main)

func show_toss() -> void:
	var box := _screen("Toss: call it")
	var call_it := func(heads: bool):
		var landed := randf() < 0.5
		var box2 := _screen("It is " + ("heads" if landed else "tails"))
		if landed == heads:
			_button(box2, "You won: bat first", func(): start(true))
			_button(box2, "You won: bowl first", func(): start(false))
		else:
			var they_bat := randf() < 0.5
			_button(box2, "Opponent chose to %s. Play" % ("bat" if they_bat else "bowl"), func(): start(not they_bat))
	_button(box, "Heads", func(): call_it.call(true))
	_button(box, "Tails", func(): call_it.call(false))
	_button(box, "Back", func(): show_setup(false))

func show_settings() -> void:
	var box := _screen("Settings")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)
	_option(grid, "quality", "Graphics", [0, 1, 2, 3], QUALITY)
	_option(grid, "resolution", "3D resolution", [0.0, 0.5, 0.67, 0.85, 1.0], ["Auto", "50%", "67%", "85%", "100%"])
	_option(grid, "fps", "Frame rate limit", [30, 60, 0], ["30", "60", "Screen"])
	_option(grid, "show_fps", "Show FPS", [false, true], ["Off", "On"])
	_option(grid, "effects", "Effects volume", [0, 1, 2, 3], LOUD_NAMES)
	_option(grid, "crowd", "Crowd volume", [0, 1, 2, 3], LOUD_NAMES)
	_option(grid, "commentary", "Commentary text", [true, false], ["On", "Off"])
	_button(grid, "Edit teams and players", modes.show_teams)
	_button(box, "Back", show_main)

func show_help() -> void:
	var box := _screen("How to play")
	var l := Label.new()
	l.text = "BATTING\nTap the pitch to face a ball. Point the wheel where you want to hit.\nTap DEFEND, SWEEP, STROKE or LOFT just as the ball reaches you.\nSWEEP toward OFF is a reverse sweep.\n\nRUNNING\nTap RUN after you hit. Tap it again for a second run. GO BACK cancels a risky one.\n\nBOWLING\nPick the bowler and delivery, drag on the pitch to aim,\npress BOWL, then STOP with the needle in the green.\nSet your field, bowl over or round the wicket, and choose where to throw.\n\nRULES\nNo-ball gives a free hit: only a run-out counts. Each bowler has an over limit\nand cannot bowl two overs running. LBW, stumpings, byes and leg byes apply."
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 20)
	box.add_child(l)
	_button(box, "Back", show_main)

func start(bat_first: bool) -> void:
	var opponent: int = opts.opponent
	if opponent == opts.team:
		opponent = (opponent + 1) % TEAMS.size()
	open_match(Match.new(), {"overs": opts.overs, "difficulty": opts.difficulty, "night": opts.night, "super_over": opts.super_over,
		"quality": opts.quality, "weather": opts.weather, "commentary": opts.commentary, "practice": practice, "local2": local2, "bat_first": bat_first, "teams": [TEAMS[opts.team], TEAMS[opponent]]})
	if not practice:
		modes.track(game, {})
	hud.quit_requested.connect(func():
		stop()
		show_main())
	hud.restart_requested.connect(func():
		stop()
		start(bat_first))

func open_match(match_node: Node3D, config: Dictionary) -> void:
	if menu:
		menu.queue_free()
		menu = null
	game = match_node
	game.sfx = sfx
	game.setup(config)
	add_child(game)
	sfx.ambience(true)
	hud = Hud.new()
	hud.theme = UiTheme.make()
	layer.add_child(hud)
	hud.setup(game)
	hud.show_fps(opts.show_fps)
	if game.is_lan:
		hud.quit_requested.connect(lobby.quit_match)
		hud.restart_requested.connect(lobby.rematch)

func stop() -> void:
	get_tree().paused = false
	sfx.ambience(false)
	sfx.muted = false
	if hud:
		layer.remove_child(hud)
		hud.queue_free()
		hud = null
	if game:
		remove_child(game)
		game.queue_free()
		game = null

func _notification(what: int) -> void:
	# Android back button: pause a match, or return to the main menu.
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if hud:
			hud._pause()
		elif menu:
			show_main()
