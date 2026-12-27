extends Control
## Top-down field setting: drag the yellow fielders. Seen from behind the bowler.
const Fielding = preload("res://scripts/core/fielding.gd")
const Physics = preload("res://scripts/core/physics.gd")

signal done(preset: String, custom: Array)

var preset := "Balanced"
var spots: Array = []     # nine positions, right-hander frame
var hand := 1
var spin := false
var held := -1
var title: Label

func open(current: String, custom: Array, batter_hand: int, spinner: bool) -> void:
	preset = current
	hand = batter_hand
	spin = spinner
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spots = custom.duplicate()
	if preset != "Custom":
		_load(preset)
	title = Label.new()
	title.position = Vector2(30, 30)
	add_child(title)
	var list := VBoxContainer.new()
	list.position = Vector2(30, 180)
	list.add_theme_constant_override("separation", 14)
	add_child(list)
	for name in Fielding.PRESETS + ["Done"]:
		var b := Button.new()
		b.text = name
		b.custom_minimum_size = Vector2(230, 68)
		b.pressed.connect(func():
			if name == "Done":
				done.emit(preset, spots if preset == "Custom" else [])
			else:
				preset = name
				_load(name)
				_refresh())
		list.add_child(b)
	_refresh()

func _load(name: String) -> void:
	var field := Fielding.make_field(spin, name)
	spots = []
	for i in range(2, 11):
		spots.append(field[i])

func _refresh() -> void:
	title.text = "Field: %s\n%s-handed batter\nDrag a yellow dot" % [preset, "Right" if hand > 0 else "Left"]
	queue_redraw()

func _scale() -> float:
	return (size.y * 0.47) / Physics.BOUNDARY

## Screen right is +X, the top of the screen is the batter's end.
func to_screen(p: Vector2) -> Vector2:
	return size / 2 + p * _scale()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.05, 0.03, 0.96))
	var c := size / 2
	var k := _scale()
	draw_circle(c, Physics.BOUNDARY * k, Color(0.08, 0.3, 0.1))
	draw_arc(c, Physics.BOUNDARY * k, 0, TAU, 80, Color.WHITE, 3)
	draw_arc(c, 27.4 * k, 0, TAU, 60, Color(1, 1, 1, 0.35), 2)
	draw_rect(Rect2(c - Vector2(1.5, 10.06) * k, Vector2(3, 20.12) * k), Color(0.62, 0.5, 0.34))
	var field := Fielding.make_field(spin, "Balanced", hand, spots)
	for i in 11:
		var fixed := i < 2
		draw_circle(to_screen(field[i]), 9 if fixed else 13, Color(0.6, 0.65, 0.7) if fixed else Color(1, 0.8, 0.15))
	draw_circle(to_screen(Vector2(0.4 * hand, -9)), 9, Color(1, 0.3, 0.3))

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		held = -1
		if event.pressed:
			var best := 34.0
			for i in spots.size():
				var d: float = to_screen(Vector2(spots[i].x * hand, spots[i].y)).distance_to(event.position)
				if d < best:
					best = d
					held = i
	elif event is InputEventMouseMotion and held >= 0:
		var p: Vector2 = (event.position - size / 2) / _scale()
		p = p.limit_length(Physics.BOUNDARY - 1.0)
		# Nobody may stand on the pitch.
		if absf(p.x) < 2.0 and absf(p.y) < 11.0:
			p.x = 2.0 if p.x >= 0.0 else -2.0
		spots[held] = Vector2(p.x * hand, p.y)
		preset = "Custom"
		_refresh()
