extends Node
## LAN screens and the session: create or find a room, ready up, start, rejoin.
const Lan = preload("res://scripts/net/lan.gd")
const MatchLan = preload("res://scripts/match/match_lan.gd")

const FIRST := ["Random toss", "Host bats first", "Guest bats first"]

var main: Node
var net: Node
var host_team := 0
var guest_team := 1
var first := 0
var guest_name := ""
var guest_id := ""
var guest_ready := false
var lobby_info := {}     # guest's copy of the host's settings
var join_ip := ""
var config := {}         # of the running match
var status: Label
var list: VBoxContainer
var retrying := false
var retry_in := 0.0

func setup(owner_main: Node) -> void:
	main = owner_main
	net = main.net
	net.connected.connect(_on_connected)
	net.peer_joined.connect(func(): _status("A player is connecting..."))
	net.peer_left.connect(_on_peer_left)
	net.failed.connect(_on_failed)
	net.received.connect(_on_message)
	net.rooms_changed.connect(_show_rooms)

# ---- Screens ----

func _label(box: Container, text: String, size := 24) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	box.add_child(l)
	return l

func _field(box: Container, text: String, hint: String) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = hint
	e.max_length = 20
	e.alignment = HORIZONTAL_ALIGNMENT_CENTER
	e.custom_minimum_size = Vector2(460, 54)
	box.add_child(e)
	return e

func _status(text: String) -> void:
	if status != null and is_instance_valid(status):
		status.text = text

func show_start(note := "") -> void:
	net.close()
	retrying = false
	var box: VBoxContainer = main._screen("LAN Multiplayer")
	_label(box, "Both phones on the same Wi-Fi, or one on the other's hotspot. No internet needed.", 20)
	var name_field := _field(box, main.opts.player_name, "Your name")
	name_field.text_changed.connect(func(t: String):
		main.opts.player_name = t
		main._save())
	main._button(box, "Create room", _create_room)
	main._button(box, "Find rooms", _show_search)
	main._button(box, "Back", main.show_main)
	status = _label(box, note)

func _name() -> String:
	var n: String = main.opts.player_name.strip_edges()
	return n if n != "" else "Player"

func _create_room() -> void:
	if net.host(_name()) != OK:
		return
	guest_name = ""
	guest_ready = false
	host_team = main.opts.team
	_show_host_lobby()

func _team_names() -> Array:
	return main.TEAMS.map(func(t): return t.name)

func _show_host_lobby() -> void:
	var box: VBoxContainer = main._screen("Your room")
	var ips: Array = Lan.local_ips()
	_label(box, "IP address for manual joining: %s" % (", ".join(ips) if not ips.is_empty() else "none found, check Wi-Fi or hotspot"), 22)
	_label(box, ("Player: %s (%s)" % [guest_name, "ready" if guest_ready else "not ready"]) if guest_name != "" else "Waiting for a player to join...")
	main._button(box, "Your team: %s" % _team_names()[host_team], func():
		host_team = (host_team + 1) % main.TEAMS.size()
		_lobby_changed())
	main._overs_row(box, _send_lobby)
	main._button(box, "Batting: %s" % FIRST[first], func():
		first = (first + 1) % FIRST.size()
		_lobby_changed())
	main._option(box, "night", "Time", [false, true], ["Day", "Night"])
	var start: Button = main._button(box, "Start match", _start_match)
	start.disabled = not guest_ready
	main._button(box, "Close room", show_start)
	status = _label(box, "")

func _lobby_changed() -> void:
	_show_host_lobby()
	_send_lobby()

func _send_lobby() -> void:
	net.send({"t": "lobby", "host": _name(), "team": host_team, "overs": main.opts.overs, "first": first})

func _show_search() -> void:
	net.search()
	var box: VBoxContainer = main._screen("Find a room")
	list = VBoxContainer.new()
	box.add_child(list)
	_label(box, "Or type the host's IP address:", 22)
	var ip_field := _field(box, join_ip, "192.168.43.1")
	main._button(box, "Join by IP", func(): _join(ip_field.text))
	main._button(box, "Back", show_start)
	status = _label(box, "")
	_show_rooms()

func _show_rooms() -> void:
	if list == null or not is_instance_valid(list):
		return
	for c in list.get_children():
		c.queue_free()
	if net.rooms.is_empty():
		_label(list, "Searching for rooms...")
	for ip in net.rooms:
		var room: Dictionary = net.rooms[ip]
		var b: Button = main._button(list, "%s  (%s)%s" % [room.name, ip, "" if room.open else "  busy"], func(): _join(ip))
		b.name = "Room"

func _join(ip: String) -> void:
	join_ip = ip.strip_edges()
	_status("Connecting to %s..." % join_ip)
	net.join(join_ip)

func _show_guest_lobby() -> void:
	var box: VBoxContainer = main._screen("Joined room")
	if lobby_info.is_empty():
		_label(box, "Waiting for the host...")
	else:
		_label(box, "Host: %s  -  %s\n%d overs, %s" % [lobby_info.host, _team_names()[lobby_info.team], lobby_info.overs, FIRST[lobby_info.first]])
		main._button(box, "Your team: %s" % _team_names()[guest_team], func():
			guest_team = (guest_team + 1) % main.TEAMS.size()
			guest_ready = false
			_send_ready()
			_show_guest_lobby())
		main._button(box, "Ready" if not guest_ready else "Ready. Waiting for host", func():
			guest_ready = not guest_ready
			_send_ready()
			_show_guest_lobby())
	main._button(box, "Leave", show_start)
	status = _label(box, "")

func _send_ready() -> void:
	net.send({"t": "lobby_ready", "ready": guest_ready, "team": guest_team})

# ---- Session ----

func _on_connected() -> void:
	net.send({"t": "hello", "v": net.PROTOCOL, "name": _name(), "id": main.opts.player_id})
	if not retrying:
		lobby_info = {}
		guest_ready = false
		_show_guest_lobby()

func _on_failed(reason: String) -> void:
	if retrying:
		return    # keep trying until the player gives up
	_status(reason)

func _on_message(msg: Dictionary) -> void:
	var kind: String = msg.get("t", "")
	if net.hosting:
		match kind:
			"hello": _on_hello(msg)
			"lobby_ready":
				if main.game == null:
					guest_ready = bool(msg.ready)
					guest_team = clampi(int(msg.team), 0, main.TEAMS.size() - 1)
					_show_host_lobby()
			"bye":
				_end_match()
				guest_name = ""
				guest_id = ""
				guest_ready = false
				_show_host_lobby()
				_status("The other player left the match.")
		return
	match kind:
		"lobby":
			if main.game != null:
				_end_match()
				guest_ready = false
			lobby_info = msg
			_show_guest_lobby()
		"start", "resume":
			retrying = false
			_end_match()
			_begin(msg.config, msg.get("snapshot", {}))
		"reject":
			show_start(str(msg.reason))
		"bye":
			_end_match()
			show_start("The host closed the room.")

func _on_hello(msg: Dictionary) -> void:
	if int(msg.get("v", 0)) != net.PROTOCOL:
		net.send({"t": "reject", "reason": "The two phones have different game versions. Update both."})
		return
	if main.game != null:
		if msg.id != guest_id:
			net.send({"t": "reject", "reason": "That room is in the middle of another match."})
			return
		net.send({"t": "resume", "config": config, "snapshot": main.game.snapshot()})
		main.game.link_restored()
		return
	guest_name = str(msg.name).left(20)
	guest_id = str(msg.id)
	guest_ready = false
	_show_host_lobby()
	_send_lobby()

func _on_peer_left() -> void:
	if main.game != null:
		main.game.link_lost()
		if not net.hosting:
			retrying = true
			retry_in = 2.0
		return
	if net.hosting:
		guest_name = ""
		guest_ready = false
		_show_host_lobby()
		_status("The other player disconnected.")
	else:
		show_start("Lost the connection to the host.")

func _process(delta: float) -> void:
	if not retrying:
		return
	retry_in -= delta
	if retry_in <= 0.0:
		retry_in = 4.0
		net.join(join_ip)

func _start_match() -> void:
	if not guest_ready or main.game != null:
		return
	var host_bats := first == 1 or (first == 0 and randf() < 0.5)
	config = {"overs": main.opts.overs, "difficulty": 1, "night": main.opts.night, "quality": main.opts.quality,
		"practice": false, "super_over": true, "commentary": main.opts.commentary, "bat_first": host_bats,
		"teams": [main.TEAMS[host_team].duplicate(true), main.TEAMS[guest_team].duplicate(true)]}
	if host_team == guest_team:
		config.teams[1] = main.TEAMS[(guest_team + 1) % main.TEAMS.size()].duplicate(true)
	config.teams[0].name += " (%s)" % _name()
	config.teams[1].name += " (%s)" % guest_name
	net.send({"t": "start", "config": config})
	_begin(config, {})

func _begin(match_config: Dictionary, snapshot: Dictionary) -> void:
	config = match_config
	var local := config.duplicate(true)
	local.quality = main.opts.quality   # graphics and commentary stay each phone's own choice
	local.commentary = main.opts.commentary
	var game := MatchLan.new()
	game.net = net
	game.hosting = net.hosting
	local.my_team = 0 if net.hosting else 1
	local.bat_first = config.bat_first if net.hosting else not config.bat_first
	main.open_match(game, local)
	if not snapshot.is_empty():
		game.restore(snapshot)
		main.hud.refresh()

func _end_match() -> void:
	if main.game != null:
		main.stop()

## The HUD's "Quit" and "Play again" during a LAN match.
func quit_match() -> void:
	net.send({"t": "bye"})
	_end_match()
	retrying = false
	# Give the goodbye a moment to leave before closing the link.
	get_tree().create_timer(0.4).timeout.connect(func():
		if main.game == null:
			show_start())
	main._screen("Leaving...")

func rematch() -> void:
	_end_match()
	guest_ready = false
	_show_host_lobby()
	_send_lobby()
