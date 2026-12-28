extends Node
## Menus and match start/stop.
const Match = preload("res://scripts/match/match.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const Sfx = preload("res://scripts/match/sfx.gd")
const UiTheme = preload("res://scripts/ui/theme.gd")
const AI = preload("res://scripts/core/ai.gd")
const Lan = preload("res://scripts/net/lan.gd")
const Lobby = preload("res://scripts/ui/lobby.gd")

const SAVE := "user://settings.cfg"
const TEAMS := [
	{"name": "Indus Falcons", "shirt": Color("0f7a48"), "trousers": Color("0a4a2c"),
		"players": ["Zayan", "Rehan", "Faris", "Hamdan", "Ashar", "Taimur", "Noman", "Saqib", "Irfan", "Junaid", "Waleed"]},
	{"name": "Coral Sharks", "shirt": Color("e0642a"), "trousers": Color("1d3557"),
		"players": ["Marlow", "Keane", "Ruben", "Castell", "Dorsey", "Finch", "Orrin", "Pike", "Sellers", "Vance", "Yates"]},
	{"name": "Northern Wolves", "shirt": Color("2a55c0"), "trousers": Color("16306e"),
		"players": ["Anders", "Brandt", "Eskil", "Halvor", "Ivar", "Jorund", "Leif", "Magne", "Rurik", "Stellan", "Torben"]},
	{"name": "Desert Kings", "shirt": Color("e2b318"), "trousers": Color("7a1f2b"),
		"players": ["Arjun", "Devan", "Harith", "Kabir", "Lokesh", "Manav", "Nirav", "Ojas", "Pranav", "Rudra", "Tejas"]},
]
const QUALITY := ["Low", "Medium", "High"]

var opts := {"team": 0, "opponent": 1, "overs": 2, "difficulty": 1, "night": false, "super_over": true, "quality": 1, "sound": true, "player_name": "", "player_id": ""}
var sfx: Node
var layer: CanvasLayer
var menu: Control
var game: Node3D
var hud: Control
var practice := false
var net: Node
var lobby: Node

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
	show_main()

func _load() -> void:
	var f := ConfigFile.new()
	if f.load(SAVE) == OK:
		for k in opts:
			opts[k] = f.get_value("opts", k, opts[k])

func _save() -> void:
	var f := ConfigFile.new()
	for k in opts:
		f.set_value("opts", k, opts[k])
	f.save(SAVE)

func _apply_settings() -> void:
	sfx.volume = 0.8 if opts.sound else 0.0
	var vp := get_viewport()
	vp.scaling_3d_scale = [0.67, 0.85, 1.0][opts.quality]
	vp.msaa_3d = Viewport.MSAA_2X if opts.quality == 2 else Viewport.MSAA_DISABLED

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
	box.add_theme_constant_override("separation", 12)
	center.add_child(box)
	var l := Label.new()
	l.text = title
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 56)
	l.add_theme_color_override("font_color", Color("ffcc33"))
	box.add_child(l)
	return box

func _button(box: Container, text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(460, 60)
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
	_button(box, "Quick Match", func(): show_setup(false))
	_button(box, "Multiplayer (LAN)", lobby.show_start)
	_button(box, "Practice (nets)", func(): show_setup(true))
	_button(box, "Settings", show_settings)
	_button(box, "How to play", show_help)

func show_setup(is_practice: bool) -> void:
	practice = is_practice
	var box := _screen("Practice" if practice else "Quick Match")
	var names := TEAMS.map(func(t): return t.name)
	_option(box, "team", "Your team", [0, 1, 2, 3], names)
	_option(box, "opponent", "Opponent", [0, 1, 2, 3], names)
	if not practice:
		_overs_row(box)
	_option(box, "difficulty", "Difficulty", [0, 1, 2], AI.LEVELS)
	_option(box, "night", "Time", [false, true], ["Day", "Night"])
	if not practice:
		_option(box, "super_over", "Tie", [true, false], ["Super Over", "Stays a tie"])
	if practice:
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
	_option(box, "quality", "Graphics", [0, 1, 2], QUALITY)
	_option(box, "sound", "Sound", [true, false], ["On", "Off"])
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
		"quality": opts.quality, "practice": practice, "bat_first": bat_first, "teams": [TEAMS[opts.team], TEAMS[opponent]]})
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
	hud = Hud.new()
	hud.theme = UiTheme.make()
	layer.add_child(hud)
	hud.setup(game)
	if game.is_lan:
		hud.quit_requested.connect(lobby.quit_match)
		hud.restart_requested.connect(lobby.rematch)

func stop() -> void:
	get_tree().paused = false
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
