extends Node3D
## Jointed cricketer built from primitives, posed by code. Faces +Z at rotation 0.
const Mat = preload("res://scripts/match/mat.gd")

var hips: Node3D
var torso: Node3D
var head: Node3D
var arms: Array[Node3D] = []
var elbows: Array[Node3D] = []
var legs: Array[Node3D] = []
var knees: Array[Node3D] = []
var bat: Node3D
var move := 0.0      # running speed, drives the leg cycle
var phase := 0.0
var action := ""
var action_t := 0.0
var shot_style := "drive"
var number_label: Label3D

static func _joint(parent: Node3D, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.position = pos
	parent.add_child(j)
	return j

func build(shirt: Color, trousers: Color, role: String, number: int) -> void:
	var skin: Color = [Color("8d5a3b"), Color("c68a62"), Color("6b4229"), Color("e0ac85")][number % 4]
	var hair: Color = [Color("17120f"), Color("241710"), Color("0f0d0c"), Color("3b2616")][(number / 2) % 4]
	var white := Color("e8e8e0")
	var dark := Color("1c2026")
	var trim := white if shirt.get_luminance() < 0.6 else dark
	var umpire := role == "umpire"
	var padded := role == "batter" or role == "keeper"
	var p := Mat.part
	hips = _joint(self, Vector3(0, 0.95, 0))
	torso = _joint(hips, Vector3.ZERO)
	Mat.merged(hips, [
		p.call(Mat.cyl(0.165, 0.18, 0.16), trousers, Vector3(0, -0.02, 0), Vector3.ZERO, Vector3(1, 1, 0.8)),
		p.call(Mat.cyl(0.163, 0.045), dark, Vector3(0, 0.07, 0), Vector3.ZERO, Vector3(1, 1, 0.8))])
	var chest: Array = [
		p.call(Mat.cyl(0.155, 0.44, 0.215), shirt, Vector3(0, 0.29, 0), Vector3.ZERO, Vector3(1, 1, 0.72)),
		p.call(Mat.ball(0.215), shirt, Vector3(0, 0.5, 0), Vector3.ZERO, Vector3(1, 0.5, 0.72)),
		p.call(Mat.cyl(0.055, 0.1), skin, Vector3(0, 0.62, 0)),
		p.call(Mat.cyl(0.075, 0.035), trim, Vector3(0, 0.595, 0))]
	for side in [-1.0, 1.0]:
		chest.append(p.call(Mat.box(Vector3(0.012, 0.42, 0.07)), trim, Vector3(0.178 * side, 0.29, 0), Vector3(0, 0, -0.135 * side)))
	if umpire:
		chest.append(p.call(Mat.box(Vector3(0.09, 0.11, 0.02)), dark, Vector3(0.08, 0.36, 0.14)))
	else:
		chest.append(p.call(Mat.box(Vector3(0.2, 0.05, 0.02)), trim, Vector3(0, 0.4, 0.146)))
	Mat.merged(torso, chest)

	head = _joint(torso, Vector3(0, 0.71, 0))
	var face: Array = [p.call(Mat.ball(0.108), skin, Vector3.ZERO, Vector3.ZERO, Vector3(0.95, 1.1, 1))]
	for side in [-1.0, 1.0]:
		face.append(p.call(Mat.ball(0.013), dark, Vector3(0.037 * side, 0.015, 0.1)))
		face.append(p.call(Mat.ball(0.022), skin, Vector3(0.102 * side, -0.005, 0)))
	face.append(p.call(Mat.box(Vector3(0.022, 0.035, 0.03)), skin, Vector3(0, -0.015, 0.108)))
	if padded:
		# Helmet with a peak, ear guards and a face grille.
		face.append(p.call(Mat.ball(0.137), trousers, Vector3(0, 0.05, -0.012), Vector3.ZERO, Vector3(1, 0.86, 1.04)))
		face.append(p.call(Mat.box(Vector3(0.17, 0.018, 0.09)), trousers, Vector3(0, 0.072, 0.14), Vector3(0.12, 0, 0)))
		for side in [-1.0, 1.0]:
			face.append(p.call(Mat.box(Vector3(0.03, 0.12, 0.09)), trousers, Vector3(0.117 * side, -0.02, 0)))
			face.append(p.call(Mat.box(Vector3(0.012, 0.012, 0.09)), Color("b9bec6"), Vector3(0.1 * side, -0.03, 0.085), Vector3(0, -0.45 * side, 0)))
		for y in [-0.025, -0.062]:
			face.append(p.call(Mat.box(Vector3(0.18, 0.011, 0.011)), Color("b9bec6"), Vector3(0, y, 0.133)))
	else:
		var hat: Color = white if umpire else trousers
		face.append(p.call(Mat.ball(0.112), hair, Vector3(0, 0.025, -0.02), Vector3.ZERO, Vector3(1, 0.92, 1)))
		face.append(p.call(Mat.ball(0.116), hat, Vector3(0, 0.07, -0.005), Vector3.ZERO, Vector3(1, 0.6, 1.02)))
		if umpire:
			face.append(p.call(Mat.cyl(0.19, 0.014, -1.0, 16), hat, Vector3(0, 0.075, 0)))
		else:
			face.append(p.call(Mat.box(Vector3(0.12, 0.014, 0.09)), hat, Vector3(0, 0.082, 0.125), Vector3(0.1, 0, 0)))
	Mat.merged(head, face)

	var label := Label3D.new()
	label.text = str(number)
	label.font_size = 48
	label.pixel_size = 0.004
	label.position = Vector3(0, 0.3, -0.175)
	label.rotation.y = PI
	torso.add_child(label)
	number_label = label

	for side in [-1.0, 1.0]:
		var shoulder := _joint(torso, Vector3(0.25 * side, 0.52, 0))
		Mat.merged(shoulder, [
			p.call(Mat.ball(0.072), shirt),
			p.call(Mat.cyl(0.052, 0.2, 0.067), shirt, Vector3(0, -0.09, 0)),
			p.call(Mat.cyl(0.055, 0.03), trim, Vector3(0, -0.185, 0)),
			p.call(Mat.cyl(0.043, 0.11, 0.048), skin, Vector3(0, -0.24, 0))])
		var elbow := _joint(shoulder, Vector3(0, -0.29, 0))
		var arm: Array = [
			p.call(Mat.ball(0.045), skin),
			p.call(Mat.cyl(0.031, 0.26, 0.044), skin, Vector3(0, -0.13, 0))]
		if padded:
			var big := 1.35 if role == "keeper" else 1.0
			var glove: Color = Color("d9a521") if role == "keeper" else white
			arm.append(p.call(Mat.cyl(0.045, 0.07), trim, Vector3(0, -0.23, 0)))
			arm.append(p.call(Mat.ball(0.064), glove, Vector3(0, -0.3, 0), Vector3.ZERO, Vector3(1, 1.15, 0.9) * big))
		else:
			arm.append(p.call(Mat.ball(0.042), skin, Vector3(0, -0.29, 0), Vector3.ZERO, Vector3(0.9, 1.3, 0.65)))
		Mat.merged(elbow, arm)
		arms.append(shoulder)
		elbows.append(elbow)

		var thigh := _joint(hips, Vector3(0.1 * side, -0.02, 0))
		Mat.merged(thigh, [
			p.call(Mat.cyl(0.066, 0.44, 0.095), trousers, Vector3(0, -0.22, 0)),
			p.call(Mat.box(Vector3(0.01, 0.4, 0.04)), trim, Vector3(0.079 * side, -0.22, 0), Vector3(0, 0, -0.066 * side))])
		var knee := _joint(thigh, Vector3(0, -0.45, 0))
		var shin: Array = [
			p.call(Mat.ball(0.067), trousers),
			p.call(Mat.cyl(0.048, 0.42, 0.064), trousers, Vector3(0, -0.21, 0)),
			p.call(Mat.box(Vector3(0.115, 0.075, 0.24)), dark if umpire else white, Vector3(0, -0.445, 0.045)),
			p.call(Mat.box(Vector3(0.12, 0.022, 0.25)), dark, Vector3(0, -0.485, 0.045))]
		if padded:
			shin.append(p.call(Mat.box(Vector3(0.155, 0.46, 0.055)), white, Vector3(0, -0.2, 0.082)))
			for x in [-0.048, 0.0, 0.048]:
				shin.append(p.call(Mat.cyl(0.022, 0.44), white, Vector3(x, -0.2, 0.11)))
			for y in [0.0, 0.055, 0.11]:
				shin.append(p.call(Mat.cyl(0.033, 0.17), white, Vector3(0, y - 0.01, 0.085), Vector3(0, 0, PI / 2)))
			for y in [-0.15, -0.3]:
				shin.append(p.call(Mat.box(Vector3(0.15, 0.025, 0.14)), trim, Vector3(0, y, 0.01)))
		Mat.merged(knee, shin)
		legs.append(thigh)
		knees.append(knee)

	if role == "batter":
		bat = _joint(torso, Vector3(0, 0.12, 0.3))
		var willow := Color("d9b97c")
		Mat.merged(bat, [
			p.call(Mat.cyl(0.02, 0.3), dark, Vector3(0, -0.14, 0)),
			p.call(Mat.cyl(0.024, 0.02), trim, Vector3(0, 0.015, 0)),
			p.call(Mat.cyl(0.054, 0.07, 0.022), willow, Vector3(0, -0.305, 0), Vector3.ZERO, Vector3(1, 1, 0.45)),
			p.call(Mat.box(Vector3(0.108, 0.5, 0.036)), willow, Vector3(0, -0.585, 0)),
			p.call(Mat.box(Vector3(0.05, 0.44, 0.026)), willow.darkened(0.08), Vector3(0, -0.58, -0.026)),
			p.call(Mat.box(Vector3(0.11, 0.09, 0.038)), shirt, Vector3(0, -0.45, 0))])

func play(what: String) -> void:
	action = what
	action_t = 0.0

func _process(delta: float) -> void:
	action_t += delta
	phase += delta * move * 2.2
	var swing := sin(phase) * clampf(move / 6.0, 0.0, 1.0)
	hips.position.y = 0.95 + absf(cos(phase)) * 0.05 * clampf(move / 6.0, 0.0, 1.0)
	torso.rotation = Vector3(0.18 if move > 1.0 else 0.0, swing * 0.12, 0)
	head.rotation = Vector3.ZERO
	# A standing player breathes and shifts a little, so nobody looks frozen.
	torso.scale = Vector3.ONE * (1.0 + sin(action_t * 2.1 + position.x) * 0.006)
	for i in 2:
		var s := 1.0 if i == 0 else -1.0
		legs[i].rotation = Vector3(-swing * s * 0.9, 0, 0)
		knees[i].rotation = Vector3(maxf(swing * s, 0.0) * 1.3 + (0.1 if move > 1.0 else 0.0), 0, 0)
		arms[i].rotation = Vector3(swing * s * 0.9, 0, -0.1 * s)
		elbows[i].rotation = Vector3(-0.3 - 0.9 * clampf(move / 6.0, 0.0, 1.0), 0, 0)
	match action:
		"stance": _stance()
		"shot": _shot()
		"bowl": _bowl()
		"crouch": _crouch()
		"catch": _arms_to(-2.7, -0.3)
		"throw":
			arms[1].rotation = Vector3(lerpf(-3.6, -0.6, clampf(action_t / 0.3, 0, 1)), 0, 0)
			arms[0].rotation = Vector3(-1.4, 0, 0)
		"celebrate":
			_arms_to(-2.9, 0.0)
			hips.position.y = 0.95 + absf(sin(action_t * 7.0)) * 0.18
		"umpire_four":
			arms[1].rotation = Vector3(-1.5, sin(action_t * 8.0) * 0.8, 0)
		"umpire_six": _arms_to(-3.1, 0.0)
		"umpire_out":
			arms[1].rotation = Vector3(-3.1, 0, 0)
		"umpire_noball":
			arms[0].rotation = Vector3(0, 0, -1.55)
		"umpire_wide":
			arms[0].rotation = Vector3(0, 0, -1.55)
			arms[1].rotation = Vector3(0, 0, 1.55)

func _arms_to(angle: float, bend: float) -> void:
	for i in 2:
		arms[i].rotation = Vector3(angle, 0, 0)
		elbows[i].rotation = Vector3(bend, 0, 0)

func _crouch() -> void:
	hips.position.y = 0.62
	torso.rotation.x = 0.35
	for i in 2:
		legs[i].rotation.x = -1.2
		knees[i].rotation.x = 1.9
	_arms_to(-1.0, -0.2)

func _stance() -> void:
	hips.position.y = 0.89
	torso.rotation.x = 0.28
	head.rotation = Vector3(-0.2, -1.1 * signf(rotation.y), 0)   # eyes on the bowler
	for i in 2:
		legs[i].rotation = Vector3(-0.25, 0, (-0.12 if i == 0 else 0.12))
		knees[i].rotation.x = 0.4
	_arms_to(-0.55, -0.5)
	if bat:
		bat.rotation = Vector3(0.45 + sin(action_t * 5.0) * 0.06, 0, 0)
		bat.position = Vector3(0, 0.22, 0.34)

func _shot() -> void:
	# action_t = 0.12 is the moment of contact.
	var t := clampf(action_t / 0.3, 0.0, 1.0)
	var back := 1.7
	var through := -2.5
	if shot_style == "defend":
		back = 0.7
		through = -0.35
	var angle := lerpf(back, through, ease(t, -1.6))
	_arms_to(clampf(-0.5 - (back - angle) * 0.45, -2.4, 0.0), -0.3)
	if shot_style == "sweep":
		hips.position.y = 0.58
		legs[0].rotation.x = -1.4
		knees[0].rotation.x = 1.5
		legs[1].rotation.x = 0.5
		knees[1].rotation.x = 1.8
		if bat:
			bat.position = Vector3(lerpf(-0.45, 0.45, t), 0.05, 0.4)
			bat.rotation = Vector3(-1.45, 0, lerpf(-1.4, 1.4, t))
	elif bat:
		bat.position = Vector3(0, 0.2 + t * 0.3, 0.36)
		bat.rotation = Vector3(angle, 0, 0)

func _bowl() -> void:
	# Right arm goes over the shoulder (arm 0 is on the model's right); release is at action_t = 0.25.
	var t := clampf(action_t / 0.5, 0.0, 1.0)
	torso.rotation.x = lerpf(-0.25, 0.65, t)
	arms[0].rotation = Vector3(lerpf(0.4, -5.6, t), 0, 0)
	arms[1].rotation = Vector3(lerpf(-2.8, 0.4, t), 0, 0)
	elbows[0].rotation = Vector3.ZERO
	legs[0].rotation.x = -0.7
	legs[1].rotation.x = 0.5
