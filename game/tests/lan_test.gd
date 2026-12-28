extends SceneTree
## One of two game processes that play a LAN match against each other.
## godot --headless --path . -s tests/lan_test.gd -- host|guest [lag seconds] [drop]
var main: Node
var role := ""
var drop := false
var dropped := false
var frames := 0
var step := 0
var wait_until := 0
var started := Time.get_ticks_msec()
var resumed := false

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0]
	drop = "drop" in args
	Engine.time_scale = 4.0
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.ready.connect(func(): pass)
	wait_until = 5

func _state() -> String:
	var st = main.game.state
	return var_to_str([st.scores, st.history, st.complete, st.batting_first, st.super_over]).md5_text()

func _process(_d: float) -> bool:
	frames += 1
	var lobby = main.lobby
	var args := OS.get_cmdline_user_args()
	if frames == 3:
		main.net.lag = float(args[1]) if args.size() > 1 else 0.0
		main.opts.player_name = role
		main.opts.player_id = "test-" + role
		main.opts.overs = 1
		if role == "host":
			lobby._create_room()
		else:
			lobby._show_search()
	if Time.get_ticks_msec() - started > 150000:
		printerr(role, " TIMEOUT")
		quit(1)
		return true
	if frames < 5:
		return false
	if main.game == null:
		if role == "host" and lobby.guest_ready:
			lobby._start_match()
			main.game.auto_play = true
		elif role == "guest":
			if step == 0 and not main.net.rooms.is_empty():
				var ip: String = main.net.rooms.keys()[0]
				print("guest found room '", main.net.rooms[ip].name, "' at ", ip)
				lobby._join(ip)
				step = 1
			elif step == 0 and Time.get_ticks_msec() - started > 8000:
				print("guest: discovery found nothing, joining by IP")
				lobby._join("127.0.0.1")
				step = 1
			elif step == 1 and not lobby.lobby_info.is_empty() and not lobby.guest_ready:
				lobby.guest_ready = true
				lobby._send_ready()
		return false
	var g = main.game
	g.auto_play = true
	if drop and role == "guest" and not dropped and g.ball_no == 4 and g.phase == g.S.FLIGHT:
		print("guest: cutting the connection mid-ball")
		dropped = true
		main.net.close()
		lobby._on_peer_left()
	if dropped and not resumed and main.net.peer_id != 0 and g.is_processing() and g.ball_no >= 4:
		resumed = true
		print("guest: rejoined at ball ", g.ball_no)
	if g.phase == g.S.DONE:
		if step != 9:
			step = 9
			wait_until = Time.get_ticks_msec() + (4000 if role == "host" else 1500)
			var st = g.state
			print(role, " RESULT ", st.result(), " | ", st.scores[0].runs, "/", st.scores[0].wickets, " ", st.scores[1].runs, "/",
				st.scores[1].wickets, " balls ", g.ball_no, " state ", _state())
		elif Time.get_ticks_msec() > wait_until:
			if drop and role == "guest" and not resumed:
				printerr("guest never rejoined")
				quit(1)
			quit(0)
			return true
	return false
