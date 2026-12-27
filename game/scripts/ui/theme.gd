extends RefCounted
static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 26
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.06, 0.13, 0.22, 0.88)
		if state == "pressed":
			box.bg_color = Color(0.95, 0.62, 0.08, 0.95)
		box.border_color = Color(0.95, 0.72, 0.2, 0.8)
		box.set_border_width_all(2)
		box.set_corner_radius_all(14)
		box.content_margin_left = 20
		box.content_margin_right = 20
		box.content_margin_top = 10
		box.content_margin_bottom = 10
		if state == "focus":
			box.draw_center = false
			box.set_border_width_all(0)
		t.set_stylebox(state, "Button", box)
	return t
