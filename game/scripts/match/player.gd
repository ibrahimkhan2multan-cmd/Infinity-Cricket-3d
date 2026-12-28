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
	var white := Color("e8e8e0")
	hips = _joint(self, Vector3(0, 0.95, 0))
	torso = _joint(hips, Vector3.ZERO)
	Mat.node(torso, Mat.cyl(0.16, 0.56, 0.22), shirt, Vector3(0, 0.3, 0))
	Mat.node(torso, Mat.box(Vector3(0.34, 0.06, 0.04)), trousers, Vector3(0, 0.42, 0.19))
	head = _joint(torso, Vector3(0, 0.7, 0))
	Mat.node(head, Mat.ball(0.12), skin)
	var helmet := role == "batter" or role == "keeper"
	Mat.node(head, Mat.ball(0.135 if helmet else 0.125), trousers, Vector3(0, 0.045, -0.015))
	Mat.node(head, Mat.box(Vector3(0.14, 0.02, 0.1)), trousers, Vector3(0, 0.06, 0.13))
	var label := Label3D.new()
	label.text = str(number)
	label.font_size = 48
	label.pixel_size = 0.004
	label.position = Vector3(0, 0.34, -0.215)
	label.rotation.y = PI
	torso.add_child(label)
	number_label = label
	for side in [-1.0, 1.0]:
		var shoulder := _joint(torso, Vector3(0.25 * side, 0.54, 0))
		Mat.node(shoulder, Mat.cyl(0.06, 0.3), shirt, Vector3(0, -0.14, 0))
		var elbow := _joint(shoulder, Vector3(0, -0.29, 0))
		Mat.node(elbow, Mat.cyl(0.045, 0.28), skin, Vector3(0, -0.13, 0))
		var glove := 0.075 if helmet else 0.045
		Mat.node(elbow, Mat.ball(glove), white if helmet else skin, Vector3(0, -0.29, 0))
		arms.append(shoulder)
		elbows.append(elbow)
		var thigh := _joint(hips, Vector3(0.11 * side, 0, 0))
		Mat.node(thigh, Mat.cyl(0.075, 0.46, 0.095), trousers, Vector3(0, -0.23, 0))
		var knee := _joint(thigh, Vector3(0, -0.46, 0))
		Mat.node(knee, Mat.cyl(0.055, 0.46, 0.07), trousers, Vector3(0, -0.23, 0))
		Mat.node(knee, Mat.box(Vector3(0.12, 0.08, 0.26)), white, Vector3(0, -0.45, 0.05))
		if helmet:
			Mat.node(knee, Mat.box(Vector3(0.16, 0.52, 0.07)), white, Vector3(0, -0.18, 0.08))
		legs.append(thigh)
		knees.append(knee)
	if role == "batter":
		bat = _joint(torso, Vector3(0, 0.12, 0.3))
		Mat.node(bat, Mat.cyl(0.022, 0.3), Color("30343c"), Vector3(0, -0.14, 0))
		Mat.node(bat, Mat.box(Vector3(0.108, 0.56, 0.045)), Color("d9b97c"), Vector3(0, -0.56, 0))

func play(what: String) -> void:
	action = what
	action_t = 0.0

func _process(delta: float) -> void:
	action_t += delta
	phase += delta * move * 2.2
	var swing := sin(phase) * clampf(move / 6.0, 0.0, 1.0)
	hips.position.y = 0.95 + absf(cos(phase)) * 0.05 * clampf(move / 6.0, 0.0, 1.0)
	torso.rotation = Vector3(0.18 if move > 1.0 else 0.0, 0, 0)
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
