extends Control
## In-match HUD. Batting uses raw touches so aiming and hitting work with two fingers.
const Delivery = preload("res://scripts/core/delivery.gd")
const MatchState = preload("res://scripts/core/match_state.gd")

signal quit_requested
signal restart_requested

var m: Node3D
var score: Label
var info: Label
var banner: Label
var sub: Label
var help: Label
var aim := 0.0          # degrees, positive = off side
var pad: Control
var shots: Array[Control] = []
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
	_place(sub, Control.PRESET_CENTER_TOP, Vector2(0, 205), Vector2(1100, 40))
	help = _label(self, 22, HORIZONTAL_ALIGNMENT_CENTER)
	_place(help, Control.PRESET_CENTER_TOP, Vector2(0, 150), Vector2(900, 34))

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

	bowl_ui = _full(self)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	bowl_ui.add_child(row)
	_place(row, Control.PRESET_CENTER_BOTTOM, Vector2(0, -20), Vector2(900, 80))
	type_button = _button(row, "", _next_type, Vector2(240, 76))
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
	refresh()

func refresh() -> void:
	var st: RefCounted = m.state
	var s: Dictionary = st.current()
	score.text = "%s  %d/%d" % [st.names[st.batting_team()], s.runs, s.wickets]
	var line := "Overs %s" % MatchState.overs_text(s.balls)
	if not st.practice:
		line += " / %d" % st.overs
	if st.innings == 1:
		line += "   Target %d (need %d off %d)" % [st.target(), maxi(st.target() - s.runs, 0), st.overs * 6 - s.balls]
	info.text = line + "\nThis over: " + " ".join(s.over)
	var waiting: bool = m.phase == m.S.WAIT
	bat_ui.visible = m.user_batting()
	bowl_ui.visible = not m.user_batting() and waiting
	meter.visible = meter_on
	type_button.text = Delivery.BOWLERS[m.bowler_type]
	var_button.text = m.variation
	camera_button.text = "Cam: " + m.CAMERAS[m.cam_mode]
	replay_button.visible = waiting and not m.last_ball.is_empty()
	if m.user_batting():
		help.text = "Set direction on the wheel, tap a shot as the ball arrives" if waiting else ""
		if waiting:
			help.text = "Tap the pitch to start the ball. Set the wheel, then tap a shot as it arrives"
	else:
		help.text = "Drag on the pitch to aim, BOWL, then stop the needle in the green" if waiting else ""
	if st.practice and waiting:
		info.text += "\nPractice: wickets do not end the session"

func _next_type() -> void:
	m.choose_bowler((m.bowler_type + 1) % 4, "")
	m._ready_ball()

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
		m.start_ball(absf(_needle() - 0.5) * 2.0)
	refresh()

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
	pad.draw_string(font, c + Vector2(62, 6), "OFF", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	pad.draw_string(font, c + Vector2(-100, 6), "LEG", HORIZONTAL_ALIGNMENT_LEFT, -1, 20)

func _input(event: InputEvent) -> void:
	if overlay != null or m == null:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		var p: Vector2 = event.position
		if m.user_batting():
			var rel := p - pad.get_global_rect().get_center()
			if rel.length() < 160:
				if rel.length() > 20:
					aim = rad_to_deg(atan2(rel.x, -rel.y))
					pad.queue_redraw()
				return
			if event is InputEventScreenTouch and event.pressed:
				for b in shots:
					if b.get_global_rect().has_point(p):
						b.modulate = Color(1.7, 1.7, 1.7)
						create_tween().tween_property(b, "modulate", Color.WHITE, 0.2)
						m.swing(b.get_meta("style"), aim)
						return

func _unhandled_input(event: InputEvent) -> void:
	if overlay != null or m == null:
		return
	if m.user_batting():
		if event is InputEventScreenTouch and event.pressed and m.phase == m.S.WAIT:
			m.start_ball()
	elif (event is InputEventScreenTouch and event.pressed) or event is InputEventScreenDrag:
		m.aim_at(event.position)

func _process(delta: float) -> void:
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
	_button(box, "Resume", _close, Vector2(360, 72))
	_button(box, "Sound: on" if m.sfx.volume > 0 else "Sound: off", func():
		m.sfx.volume = 0.0 if m.sfx.volume > 0 else 0.8
		_close(), Vector2(360, 72))
	_button(box, "Quit to menu", func():
		_close()
		quit_requested.emit(), Vector2(360, 72))
	get_tree().paused = true

func _show_result(result: String) -> void:
	var st: RefCounted = m.state
	var lines := ""
	for i in 2:
		var s: Dictionary = st.scores[i]
		var team: int = st.batting_first if i == 0 else 1 - st.batting_first
		lines += "%s  %d/%d (%s)   4s: %d   6s: %d   Extras: %d\n" % [st.names[team], s.runs, s.wickets,
			MatchState.overs_text(s.balls), s.fours, s.sixes, s.extras]
	var box := _dialog(result, lines)
	_button(box, "Play again", func(): restart_requested.emit(), Vector2(360, 72))
	_button(box, "Main menu", func(): quit_requested.emit(), Vector2(360, 72))
