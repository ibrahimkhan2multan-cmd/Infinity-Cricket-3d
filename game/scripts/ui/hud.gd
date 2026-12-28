extends Control
## In-match HUD. Batting uses raw touches so aiming and hitting work with two fingers.
const Delivery = preload("res://scripts/core/delivery.gd")
const MatchState = preload("res://scripts/core/match_state.gd")

signal quit_requested
signal restart_requested

const Fielding = preload("res://scripts/core/fielding.gd")
const FieldEditor = preload("res://scripts/ui/field_editor.gd")

var m: Node3D
var score: Label
var info: Label
var banner: Label
var sub: Label
var help: Label
var aim := 0.0          # degrees, positive = off side
var pad: Control
var shots: Array[Control] = []
var runs: Array[Control] = []
var run_guard := 0.0
var arm_guard := 0.0
var fps_label: Label
var stance_button: Button
var side_button: Button
var field_button: Button
var throw_button: Button
var bat_ui: Control
var bowl_ui: Control
var type_button: Button
var var_button: Button
var bowl_button: Button
var camera_button: Button
var replay_button: Button
var meter: Control
var meter_on := false
var meter_t := 0.0
var overlay: Control
var banner_time := 0.0
var link_box: Control

func _label(parent: Node, size: int, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _button(parent: Node, text: String, action: Callable, min_size := Vector2(170, 70)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(func():
		m.sfx.play("click")
		action.call())
	parent.add_child(b)
	return b

## Anchors a control to a corner or edge with a fixed size.
func _place(c: Control, preset: int, offset: Vector2, size: Vector2) -> void:
	c.set_anchors_preset(preset)
	var a := Vector2(c.anchor_left, c.anchor_top)
	c.offset_left = offset.x - size.x * a.x
	c.offset_top = offset.y - size.y * a.y
	c.offset_right = c.offset_left + size.x
	c.offset_bottom = c.offset_top + size.y

func _full(parent: Node) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return c

func setup(match_node: Node3D) -> void:
	m = match_node
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.position = Vector2(20, 14)
	add_child(panel)
	var v := VBoxContainer.new()
	panel.add_child(v)
	score = _label(v, 34)
	info = _label(v, 22)
	banner = _label(self, 72, HORIZONTAL_ALIGNMENT_CENTER)
	_place(banner, Control.PRESET_CENTER_TOP, Vector2(0, 110), Vector2(900, 90))
	sub = _label(self, 26, HORIZONTAL_ALIGNMENT_CENTER)
	_place(sub, Control.PRESET_CENTER_TOP, Vector2(0, 222), Vector2(1100, 70))
	help = _label(self, 22, HORIZONTAL_ALIGNMENT_CENTER)
	_place(help, Control.PRESET_CENTER_TOP, Vector2(0, 300), Vector2(900, 34))

	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_END
	add_child(top)
	_place(top, Control.PRESET_TOP_RIGHT, Vector2(-20, 14), Vector2(600, 62))
	replay_button = _button(top, "Replay", func(): m.replay(), Vector2(130, 60))
	camera_button = _button(top, "Camera", func(): m.cycle_camera(), Vector2(250, 60))
	_button(top, "Pause", _pause, Vector2(120, 60))

	bat_ui = _full(self)
	pad = Control.new()
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bat_ui.add_child(pad)
	_place(pad, Control.PRESET_BOTTOM_LEFT, Vector2(24, -20), Vector2(250, 250))
	pad.draw.connect(_draw_pad)
	var i := 0
	for spec in [["DEFEND", "defend"], ["SWEEP", "sweep"], ["STROKE", "drive"], ["LOFT", "loft"]]:
		var b := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = [Color(0.1, 0.3, 0.55, 0.85), Color(0.35, 0.2, 0.5, 0.85), Color(0.1, 0.45, 0.2, 0.9), Color(0.65, 0.2, 0.12, 0.9)][i]
		style.set_corner_radius_all(24)
		b.add_theme_stylebox_override("panel", style)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_meta("style", spec[1])
		bat_ui.add_child(b)
		_place(b, Control.PRESET_BOTTOM_RIGHT, Vector2(-20 - (1 - i % 2) * 190, -20 - (1 - i / 2) * 120), Vector2(175, 108))
		var l := _label(b, 28, HORIZONTAL_ALIGNMENT_CENTER)
		l.text = spec[0]
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shots.append(b)
		i += 1

	for spec in [["RUN", "run", Color(0.1, 0.5, 0.2, 0.95), Vector2(-210, -20), Vector2(175, 228)],
			["GO BACK", "back", Color(0.65, 0.2, 0.12, 0.95), Vector2(-20, -20), Vector2(175, 228)]]:
		var b := Panel.new()
		var style := StyleBoxFlat.new()
		style.bg_color = spec[2]
		style.set_corner_radius_all(24)
		b.add_theme_stylebox_override("panel", style)
		b.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.set_meta("call", spec[1])
		bat_ui.add_child(b)
		_place(b, Control.PRESET_BOTTOM_RIGHT, spec[3], spec[4])
		var l := _label(b, 32, HORIZONTAL_ALIGNMENT_CENTER)
		l.text = spec[0]
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.visible = false
		runs.append(b)
	stance_button = _button(self, "", func(): m.toggle_stance(), Vector2(290, 64))
	_place(stance_button, Control.PRESET_BOTTOM_LEFT, Vector2(300, -20), Vector2(290, 64))
	var side := VBoxContainer.new()
	side.add_theme_constant_override("separation", 12)
	add_child(side)
	_place(side, Control.PRESET_CENTER_RIGHT, Vector2(-20, 0), Vector2(250, 220))
	side_button = _button(side, "", func(): m.toggle_around(), Vector2(250, 62))
	field_button = _button(side, "", _edit_field, Vector2(250, 62))
	throw_button = _button(side, "", func(): m.cycle_throw(), Vector2(250, 62))

	bowl_ui = _full(self)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	bowl_ui.add_child(row)
	_place(row, Control.PRESET_CENTER_BOTTOM, Vector2(0, -20), Vector2(900, 80))
	type_button = _button(row, "", func(): m.next_bowler(), Vector2(320, 76))
	var_button = _button(row, "", _next_variation, Vector2(240, 76))
	bowl_button = _button(row, "BOWL", _bowl_pressed, Vector2(260, 76))
	meter = Control.new()
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bowl_ui.add_child(meter)
	_place(meter, Control.PRESET_CENTER_BOTTOM, Vector2(0, -110), Vector2(520, 30))
	meter.draw.connect(_draw_meter)

	m.changed.connect(refresh)
	m.message.connect(_show_message)
	m.finished.connect(_show_result)
	if m.is_lan:
		m.link_changed.connect(_on_link)
	refresh()

## Covers the match while the other phone is away.
func _on_link(up: bool) -> void:
	if up:
		if link_box != null:
			link_box.queue_free()
			link_box = null
			overlay = null
		refresh()
		return
	if overlay != null:
		overlay.queue_free()
		overlay = null
	var text := "Waiting for the other player to rejoin." if m.hosting else "Trying to reconnect to the host..."
	var box := _dialog("Connection lost", text + "\nThe unfinished ball will be bowled again.")
	link_box = overlay
	_button(box, "Leave match", func(): quit_requested.emit(), Vector2(360, 72))

func _batter_line(index: int, star: bool) -> String:
	var bat: Dictionary = m.state.current().bats[index]
	return "%s%s %d (%d)" % ["* " if star else "", m.cfg.teams[m.state.batting_team()].players[index], bat.r, bat.b]

func refresh() -> void:
	var st: RefCounted = m.state
	var s: Dictionary = st.current()
	score.text = "%s  %d/%d" % [st.names[st.batting_team()], s.runs, s.wickets]
	var line := "Overs %s" % MatchState.overs_text(s.balls)
	if not st.practice:
		line += " / %d" % st.overs
	if st.innings == 1:
		var need: int = maxi(st.target() - s.runs, 0)
		var left: int = st.overs * 6 - s.balls
		line += "   Target %d (need %d off %d, RRR %.1f)" % [st.target(), need, left, need * 6.0 / maxi(left, 1)]
	line += "\n" + _batter_line(s.striker, true) + "    " + _batter_line(s.non_striker, false)
	if s.bowler >= 0:
		var f: Dictionary = MatchState.figures(s, s.bowler)
		line += "\nBowling: %s  %s-%d-%d" % [m.player_name(1 - st.batting_team(), s.bowler), MatchState.overs_text(f.balls), f.runs, f.wickets]
		if not st.practice:
			line += "  (max %d ov)" % st.max_overs_each()
	info.text = line + "\nThis over: " + " ".join(s.over)
	if st.super_over > 0:
		score.text = "SUPER OVER  " + score.text
	if s.free_hit:
		score.text += "   FREE HIT"
	pad.queue_redraw()
	var waiting: bool = m.phase == m.S.WAIT
	var batting: bool = _batting()
	bat_ui.visible = batting
	bowl_ui.visible = not batting and waiting
	meter.visible = meter_on
	if s.bowler >= 0:
		type_button.text = "%s (%s)" % [m.player_name(1 - st.batting_team(), s.bowler), Delivery.BOWLERS[m.bowler_type]]
	type_button.disabled = s.locked and not st.practice
	var_button.text = m.variation
	camera_button.text = "Cam: " + m.CAMERAS[m.cam_mode]
	replay_button.visible = waiting and not m.last_ball.is_empty() and not m.is_lan
	stance_button.visible = batting and waiting
	stance_button.text = "Stance: %s-hand" % ("Right" if m.hand() > 0 else "Left")
	if m.shared():
		# The bowling controls sit along the bottom, so the stance button moves up.
		_place(stance_button, Control.PRESET_CENTER_LEFT, Vector2(20, -20), Vector2(290, 64))
	side_button.visible = not batting and waiting
	side_button.text = "Round wicket" if m.around else "Over wicket"
	field_button.visible = not batting and waiting
	field_button.text = "Field: " + m.field_preset
	throw_button.visible = not batting and (waiting or m.phase == m.S.PLAY)
	throw_button.text = "Throw: " + m.THROW_CHOICES[m.throw_choice]
	if batting:
		help.text = "Tap the pitch for the next ball. Field: %s" % m.ai_field if waiting else ""
	else:
		help.text = "Drag on the pitch to aim, BOWL, then stop the needle in the green" if waiting else ""
	if m.is_lan and waiting:
		if batting:
			help.text = "You are batting. Wait for the bowler, then set your wheel and time the shot"
		else:
			help.text = "You are bowling. Drag to aim, BOWL, then stop the needle in the green"
	if m.shared() and waiting:
		if batting:
			help.text = "BATTER: set your wheel, then tap the pitch when ready"
		else:
			help.text = "BOWLER (batter look away): drag to aim, BOWL, stop the needle"
	if st.practice and waiting:
		info.text += "\nPractice: wickets do not end the session"

func _edit_field() -> void:
	if meter_on:
		return
	var editor := FieldEditor.new()
	overlay = editor
	add_child(editor)
	editor.open(m.field_preset, m.custom_field, m.hand(), m.bowler_type >= 2)
	editor.done.connect(func(preset: String, custom: Array):
		overlay = null
		editor.queue_free()
		m.set_field(preset, custom)
		refresh())

func _next_variation() -> void:
	var list: Array = Delivery.VARIATIONS[m.bowler_type]
	m.choose_bowler(m.bowler_type, list[(list.find(m.variation) + 1) % list.size()])
	refresh()

func _bowl_pressed() -> void:
	if not meter_on:
		meter_on = true
		meter_t = 0.0
		bowl_button.text = "STOP"
	else:
		meter_on = false
		bowl_button.text = "BOWL"
		var accuracy := absf(_needle() - 0.5) * 2.0
		if m.shared():
			m.armed = accuracy   # the batter starts the ball
			arm_guard = 0.6
		else:
			m.start_ball(accuracy)
	refresh()

## Whether the controls on screen are the batter's.
func _batting() -> bool:
	if m.shared():
		return m.armed >= 0.0 or m.phase != m.S.WAIT
	return m.user_batting()

func show_fps(on: bool) -> void:
	if on and fps_label == null:
		fps_label = _label(self, 20, HORIZONTAL_ALIGNMENT_RIGHT)
		_place(fps_label, Control.PRESET_TOP_RIGHT, Vector2(-24, 82), Vector2(160, 28))

func _needle() -> float:
	return pingpong(meter_t * 1.1, 1.0)

func _draw_meter() -> void:
	var s := meter.size
	meter.draw_rect(Rect2(Vector2.ZERO, s), Color(0.5, 0.1, 0.1, 0.9))
	meter.draw_rect(Rect2(s.x * 0.3, 0, s.x * 0.4, s.y), Color(0.8, 0.65, 0.1))
	meter.draw_rect(Rect2(s.x * 0.44, 0, s.x * 0.12, s.y), Color(0.15, 0.75, 0.25))
	meter.draw_rect(Rect2(s.x * _needle() - 3, -8, 6, s.y + 16), Color.WHITE)

func _draw_pad() -> void:
	var c := pad.size / 2
	pad.draw_circle(c, 120, Color(0.03, 0.08, 0.15, 0.7))
	pad.draw_arc(c, 120, 0, TAU, 48, Color(0.95, 0.72, 0.2), 3)
	# Up is straight down the ground, right is the off side (as seen from behind the batter).
	var a := deg_to_rad(aim)
	var tip := c + Vector2(sin(a), -cos(a)) * 100
	pad.draw_line(c, tip, Color(1, 0.9, 0.3), 8)
	pad.draw_circle(tip, 16, Color(1, 0.9, 0.3))
	var font := get_theme_default_font()
	var right_hand: bool = m.hand() > 0
	pad.draw_string(font, c + Vector2(62, 6), "OFF" if right_hand else "LEG", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	pad.draw_string(font, c + Vector2(-100, 6), "LEG" if right_hand else "OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)

func _input(event: InputEvent) -> void:
	if overlay != null or m == null:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		var p: Vector2 = event.position
		if _batting():
			# RUN and GO BACK replace the shot buttons while the ball is in the field.
			var running_now: bool = runs[0].visible
			if running_now and event is InputEventScreenTouch and event.pressed:
				for b in runs:
					if b.get_global_rect().has_point(p) and run_guard <= 0.0:
						b.modulate = Color(1.7, 1.7, 1.7)
						create_tween().tween_property(b, "modulate", Color.WHITE, 0.2)
						if b.get_meta("call") == "run":
							m.call_run()
						else:
							m.turn_back()
						return
			var rel := p - pad.get_global_rect().get_center()
			if rel.length() < 160:
				if rel.length() > 20:
					aim = rad_to_deg(atan2(rel.x, -rel.y))
					pad.queue_redraw()
				return
			if not running_now and event is InputEventScreenTouch and event.pressed:
				for b in shots:
					if b.get_global_rect().has_point(p):
						b.modulate = Color(1.7, 1.7, 1.7)
						create_tween().tween_property(b, "modulate", Color.WHITE, 0.2)
						m.swing(b.get_meta("style"), aim * m.hand())
						return

func _unhandled_input(event: InputEvent) -> void:
	if overlay != null or m == null:
		return
	if _batting():
		if event is InputEventScreenTouch and event.pressed and m.phase == m.S.WAIT and arm_guard <= 0.0:
			m.start_ball(m.armed)
			refresh()
	elif (event is InputEventScreenTouch and event.pressed) or event is InputEventScreenDrag:
		m.aim_at(event.position)

func _process(delta: float) -> void:
	if m != null:
		var live: bool = m.human_bats() and m.can_run()
		if live != runs[0].visible:
			# A short guard so a late shot tap does not start a run.
			run_guard = 0.35
			for b in runs:
				b.visible = live
			for b in shots:
				b.visible = not live
		run_guard -= delta
	arm_guard -= delta
	if fps_label != null:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if meter_on:
		meter_t += delta
		meter.queue_redraw()
	banner_time -= delta
	if banner_time <= 0.0:
		banner.text = ""
		sub.text = ""
	if help and m and m.phase != m.S.WAIT:
		help.text = ""

func _show_message(text: String, detail: String) -> void:
	banner.text = text
	sub.text = detail
	banner_time = 2.4

func _dialog(title: String, lines: String) -> VBoxContainer:
	overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.7)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	var center := CenterContainer.new()
	overlay.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)
	_label(box, 52, HORIZONTAL_ALIGNMENT_CENTER).text = title
	_label(box, 26, HORIZONTAL_ALIGNMENT_CENTER).text = lines
	return box

func _close() -> void:
	get_tree().paused = false
	overlay.queue_free()
	overlay = null

func _pause() -> void:
	if overlay != null:
		return
	var box := _dialog("Paused", score.text + "\n" + info.text)
	_button(box, "Resume", _close, Vector2(360, 64))
	_button(box, "Scorecard", func():
		_close()
		_scorecard(), Vector2(360, 64))
	if m.state.practice and (m.phase == m.S.WAIT or m.phase == m.S.RESULT):
		_button(box, "Switch to %s" % ("bowling" if m.user_batting() else "batting"), func():
			_close()
			m.swap_sides(), Vector2(360, 64))
	_button(box, "Sound: off" if m.sfx.muted else "Sound: on", func():
		m.sfx.muted = not m.sfx.muted
		_close(), Vector2(360, 72))
	_button(box, "Quit to menu", func():
		_close()
		quit_requested.emit(), Vector2(360, 72))
	get_tree().paused = not m.is_lan

func _card(pair: Array, first: int, innings: int) -> String:
	var st: RefCounted = m.state
	var team: int = first if innings == 0 else 1 - first
	var s: Dictionary = pair[innings]
	var text := "%s  %d/%d (%s)\n" % [st.names[team], s.runs, s.wickets, MatchState.overs_text(s.balls)]
	for i in 11:
		var bat: Dictionary = s.bats[i]
		if bat.b > 0 or bat.out != "":
			text += "%s  %d (%d)  %s\n" % [m.player_name(team, i), bat.r, bat.b, bat.out if bat.out != "" else "not out"]
	text += "Extras %d (w %d, nb %d, b %d, lb %d)\n\nBowling  O-M-R-W\n" % [s.extras, s.wides, s.noballs, s.byes, s.legbyes]
	for i in s.bowlers:
		var f: Dictionary = s.bowlers[i]
		text += "%s  %s-%d-%d-%d\n" % [m.player_name(1 - team, i), MatchState.overs_text(f.balls), f.maidens, f.runs, f.wickets]
	return text

## main_match shows the game that finished level before the super overs.
func _scorecard(main_match := false) -> void:
	var st: RefCounted = m.state
	var pair: Array = st.history[0].scores if main_match else st.scores
	var first: int = st.history[0].batting_first if main_match else st.batting_first
	var box := _dialog("Main match" if main_match else "Scorecard", "")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 60)
	box.add_child(row)
	for i in (2 if main_match else st.innings + 1):
		_label(row, 17).text = _card(pair, first, i)
	if not st.history.is_empty() and not main_match:
		_button(box, "Main match scorecard", func():
			overlay.queue_free()
			overlay = null
			_scorecard(true), Vector2(360, 52))
	var close := _button(box, "Close", _close, Vector2(360, 52))
	close.name = "Close"
	get_tree().paused = not m.is_lan

func _show_result(result: String) -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null
	var st: RefCounted = m.state
	var lines := ""
	for i in 2:
		var s: Dictionary = st.scores[i]
		var team: int = st.batting_first if i == 0 else 1 - st.batting_first
		lines += "%s  %d/%d (%s)   4s: %d   6s: %d   Extras: %d\n" % [st.names[team], s.runs, s.wickets,
			MatchState.overs_text(s.balls), s.fours, s.sixes, s.extras]
	if not st.history.is_empty():
		var main: Dictionary = st.history[0]
		lines = "Main match tied on %d\nLast Super Over:\n%s" % [main.scores[0].runs, lines]
	var box := _dialog(result, lines)
	_button(box, "Scorecard", func():
		overlay.queue_free()
		overlay = null
		_scorecard_then_result(result), Vector2(360, 72))
	if (not m.is_lan or m.hosting) and not m.cfg.get("tournament", false):
		_button(box, "Play again", func(): restart_requested.emit(), Vector2(360, 72))
	_button(box, m.cfg.get("done_label", "Main menu"), func(): quit_requested.emit(), Vector2(360, 72))

func _scorecard_then_result(result: String) -> void:
	_scorecard()
	var close: Button = overlay.find_child("Close", true, false)
	close.pressed.connect(func(): _show_result.call_deferred(result))
