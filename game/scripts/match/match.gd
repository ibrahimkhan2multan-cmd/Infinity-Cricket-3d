extends Node3D
## Runs one match: ball by ball, players, cameras. The HUD only calls the public functions.
const Physics = preload("res://scripts/core/physics.gd")
const Delivery = preload("res://scripts/core/delivery.gd")
const Batting = preload("res://scripts/core/batting.gd")
const Fielding = preload("res://scripts/core/fielding.gd")
const Rules = preload("res://scripts/core/rules.gd")
const MatchState = preload("res://scripts/core/match_state.gd")
const AI = preload("res://scripts/core/ai.gd")
const Stadium = preload("res://scripts/match/stadium.gd")
const Player = preload("res://scripts/match/player.gd")
const Mat = preload("res://scripts/match/mat.gd")

signal changed
signal message(text: String, sub: String)
signal finished(result: String)

enum S { WAIT, RUNUP, FLIGHT, PLAY, RESULT, DONE }
const CAMERAS := ["Auto", "Behind bowler", "Batting", "Broadcast", "Side"]
const BOWL_X := 0.35

var cfg: Dictionary
var state := MatchState.new()
var sfx: Node
var phase := S.WAIT
var clock := 0.0
var rng := RandomNumberGenerator.new()
var cam_mode := 0
var auto_play := false   # used by tests and the screenshot tool

var stadium: Node3D
var cam: Camera3D
var ball: MeshInstance3D
var trail: Array[MeshInstance3D] = []
var marker: MeshInstance3D
var batter: Node3D
var runner: Node3D
var bowler: Node3D
var umpire: Node3D
var fielders: Array[Node3D] = []   # same order as the field array; 1 is the bowler
var field: Array[Vector2] = []

var bowler_type := 0
var variation := "Stock"
var aim := Vector2.ZERO
var stamina := 1.0
var error := 0.2
var delivery := {}
var shot_input := {}
var outcome := {}
var bounced := false
var replaying := false
var decided_at := 0.0
var shown_innings := 0
var last_ball := {}

func setup(config: Dictionary) -> void:
	cfg = config
	state.overs = cfg.overs
	state.practice = cfg.practice
	state.names = [cfg.teams[0].name, cfg.teams[1].name]
	state.batting_first = 0 if cfg.bat_first else 1
	rng.randomize()

func _ready() -> void:
	stadium = Stadium.new()
	add_child(stadium)
	stadium.build(cfg.night, cfg.quality)
	cam = Camera3D.new()
	cam.far = 400.0
	add_child(cam)
	ball = Mat.node(self, Mat.ball(0.075), Color("d4202a"))
	for i in 8:
		var dot := Mat.node(self, Mat.ball(0.045 - i * 0.004), Color("ffb0a0"), Vector3.ZERO, false)
		dot.visible = false
		trail.append(dot)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.16
	ring.outer_radius = 0.26
	marker = Mat.node(self, ring, Color("ffe040"), Vector3.ZERO, false)
	_new_innings()

func user_batting() -> bool:
	return state.batting_team() == 0

func _person(team: int, role: String, number: int) -> Node3D:
	var t: Dictionary = cfg.teams[team]
	var p := Player.new()
	p.build(t.shirt, t.trousers, role, number)
	add_child(p)
	return p

func _new_innings() -> void:
	for n in [batter, runner, umpire] + fielders:
		if n:
			n.queue_free()
	fielders.clear()
	var bat_team := state.batting_team()
	batter = _person(bat_team, "batter", 7)
	runner = _person(bat_team, "batter", 18)
	for i in 11:
		var role: String = "keeper" if i == 0 else ("bowler" if i == 1 else "fielder")
		fielders.append(_person(1 - bat_team, role, i + 1))
	bowler = fielders[1]
	umpire = Player.new()
	umpire.build(Color("f0f0f0"), Color("20242c"), "umpire", 1)
	add_child(umpire)
	choose_bowler(0 if user_batting() else bowler_type, "")
	stamina = 1.0
	_ready_ball()
	changed.emit()

## Also resets the variation and aim marker to sensible defaults.
func choose_bowler(type: int, v: String) -> void:
	if phase != S.WAIT and phase != S.RESULT:
		return
	bowler_type = type
	variation = v if v != "" else Delivery.VARIATIONS[type][0]
	aim = Delivery.default_aim(variation)

## Screen drag while bowling: move the pitching marker.
func aim_at(screen: Vector2) -> void:
	if phase != S.WAIT or user_batting():
		return
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	if d.y >= -0.001:
		return
	var p := o + d * (-o.y / d.y)
	aim = Vector2(clampf(p.x, -1.6, 1.4), clampf(p.z, -11.5, -0.5))

func _ready_ball() -> void:
	phase = S.WAIT
	clock = 0.0
	replaying = false
	shot_input = {}
	field = Fielding.default_field(bowler_type >= 2)
	for i in fielders.size():
		var f := fielders[i]
		f.position = Vector3(field[i].x, 0, field[i].y)
		f.move = 0.0
		f.look_at_from_position(f.position, Vector3(0, 0, -Physics.HALF_PITCH), Vector3.UP, true)
		f.play("crouch" if i == 0 or i == 2 else "")
	bowler.position = Vector3(BOWL_X + 0.35, 0, _runup_start())
	bowler.rotation = Vector3(0, PI, 0)
	batter.position = Vector3(0.36, 0, -8.75)
	batter.rotation = Vector3(0, -PI / 2, 0)   # side-on, chest to the off side
	batter.move = 0.0
	batter.play("stance")
	runner.position = Vector3(-2.0, 0, 8.9)
	runner.rotation = Vector3(0, PI, 0)
	runner.move = 0.0
	runner.play("")
	umpire.position = Vector3(-1.5, 0, 12.4)
	umpire.rotation = Vector3(0, PI, 0)
	umpire.play("")
	ball.visible = false
	stadium.break_stumps(false)
	changed.emit()

func _runup_start() -> float:
	return [22.0, 18.0, 13.0, 13.0][bowler_type]

## Starts the run-up. accuracy is 0 (perfect) to 1, from the HUD meter.
func start_ball(accuracy := -1.0) -> void:
	if phase != S.WAIT:
		return
	if user_batting():
		bowler_type = rng.randi() % 4 if state.current().balls % 6 == 0 else bowler_type
		field = Fielding.default_field(bowler_type >= 2)
		fielders[0].position.z = field[0].y
		fielders[2].position.z = field[2].y
	var fatigue := (1.0 - stamina) * 0.35
	error = (accuracy if accuracy >= 0.0 else 0.25) + fatigue
	bowler.position.z = _runup_start()
	bowler.play("")
	phase = S.RUNUP
	clock = 0.0
	changed.emit()

## The batter's touch. Only the first one per ball counts.
func swing(style: String, direction: float) -> void:
	if not user_batting() or phase != S.FLIGHT or not shot_input.is_empty():
		return
	shot_input = {"style": style, "aim": direction, "press": clock}
	batter.shot_style = style
	batter.play("shot")

func _release() -> void:
	if user_batting():
		delivery = AI.bowl(bowler_type, cfg.difficulty, rng)
	else:
		delivery = Delivery.create(bowler_type, variation, aim, clampf(error, 0.0, 1.0), rng)
		var chasing: bool = state.innings == 1 and state.target() - state.current().runs > (cfg.overs * 6 - state.current().balls) * 1.2
		var plan := AI.bat(delivery, cfg.difficulty, chasing, rng)
		shot_input = plan if plan.style != "" else {"style": "", "aim": 0.0, "press": -1.0}
	stamina = maxf(stamina - [0.05, 0.035, 0.015, 0.015][bowler_type], 0.3)
	bounced = false
	phase = S.FLIGHT
	clock = 0.0
	ball.visible = true

func _decide() -> void:
	var has := not shot_input.is_empty()
	var skill: float = [1.45, 1.1, 0.85][cfg.difficulty] if user_batting() else 1.0
	var catching: float = [0.7, 0.82, 0.92][cfg.difficulty] if user_batting() else 0.85
	outcome = Rules.play(delivery, shot_input.get("style", "") if has else "", shot_input.get("aim", 0.0),
		shot_input.get("press", -1.0), skill, catching, field, rng)
	last_ball = {"delivery": delivery, "outcome": outcome, "shot": shot_input.duplicate()}
	_start_play()

func _start_play() -> void:
	decided_at = clock
	phase = S.PLAY
	clock = 0.0
	bounced = false
	if outcome.shot.hit:
		sfx.play("bat")
		if outcome.field.fielder >= 0:
			fielders[outcome.field.fielder].play("")

func _process(delta: float) -> void:
	clock += delta
	match phase:
		S.WAIT:
			stamina = minf(stamina + delta * 0.01, 1.0)
			if auto_play and clock > 0.4:
				start_ball(0.15)
		S.RUNUP: _runup()
		S.FLIGHT: _flight()
		S.PLAY: _play_out(delta)
		S.RESULT:
			if clock > (1.2 if auto_play else 2.2):
				_next_ball()
	ball.scale = Vector3.ONE * (2.4 if phase == S.PLAY and outcome.shot.hit else 1.0)
	marker.visible = phase == S.WAIT and not user_batting()
	marker.position = Vector3(aim.x, 0.03, aim.y)
	_camera(delta)

func _runup() -> void:
	var dur := 1.5
	var t := clampf(clock / dur, 0.0, 1.0)
	bowler.position.z = lerpf(_runup_start(), 9.0, t)
	bowler.position.x = lerpf(BOWL_X + 0.9, BOWL_X + 0.22, t)
	bowler.move = 6.5 if bowler_type == 0 else (5.0 if bowler_type == 1 else 3.0)
	if clock > dur - 0.25 and bowler.action != "bowl":
		bowler.move = 0.0
		bowler.play("bowl")
	if clock >= dur:
		_release()

func _flight() -> void:
	var pts: PackedVector3Array = delivery.points
	ball.position = Physics.at(pts, clock)
	_trail()
	if not bounced and delivery.bounce >= 0 and clock >= delivery.bounce * Physics.STEP:
		bounced = true
		sfx.play("bounce")
	if not user_batting() and shot_input.press >= 0.0 and clock >= shot_input.press and batter.action != "shot":
		batter.shot_style = shot_input.style
		batter.play("shot")
	var arrive: float = delivery.arrive
	if replaying:
		if shot_input.press >= 0.0 and clock >= shot_input.press and batter.action != "shot":
			batter.play("shot")
		if clock >= (maxf(arrive, shot_input.press) if shot_input.press >= 0.0 else arrive + Batting.LATE_LIMIT):
			_start_play()
		return
	var swung: bool = not shot_input.is_empty() and shot_input.press >= 0.0
	if swung and clock >= maxf(arrive, shot_input.press):
		_decide()
	elif clock >= arrive + Batting.LATE_LIMIT:
		_decide()

func _play_out(delta: float) -> void:
	var hit: bool = outcome.shot.hit
	var end := 0.0
	if not hit:
		var pts: PackedVector3Array = delivery.points
		var t: float = decided_at + clock
		ball.position = Physics.at(pts, t)
		var keeper := fielders[0]
		if outcome.wicket == "Bowled":
			if ball.position.z <= Delivery.STUMPS_Z and not bounced:
				bounced = true
				stadium.break_stumps(true)
				sfx.play("wicket")
			if bounced:
				ball.position = Vector3(0, 0.2, Delivery.STUMPS_Z - 0.3)
		elif ball.position.z <= keeper.position.z + 0.3:
			ball.position = keeper.position + Vector3(0, 0.8, 0.35)
			keeper.play("catch")
		end = 0.9
	else:
		var f: Dictionary = outcome.field
		var pts: PackedVector3Array = f.points
		var who: int = f.fielder
		var reached: bool = who >= 0 and clock >= f.time
		if not reached:
			ball.position = Physics.at(pts, clock)
		if who >= 0:
			var man := fielders[who]
			var goal := Physics.at(pts, f.time)
			goal.y = 0.0
			var left: float = f.time - clock
			if left > 0.02 and man.position.distance_to(goal) > 0.9:
				var step: float = minf(man.position.distance_to(goal) / maxf(left - 0.1, delta), 8.0)
				man.look_at_from_position(man.position, goal, Vector3.UP, true)
				man.position = man.position.move_toward(goal, step * delta)
				man.move = step
			else:
				man.move = 0.0
			if reached:
				var since: float = clock - f.time
				if f.kind == "caught":
					if man.action != "celebrate":
						man.play("catch" if since < 0.5 else "celebrate")
					ball.position = man.position + Vector3(0, 2.0, 0)
				else:
					var to := Vector3(0, 0.8, Delivery.STUMPS_Z)
					if since < 0.6:
						ball.position = man.position + Vector3(0, 1.0, 0)
						man.look_at_from_position(man.position, Vector3(to.x, 0, to.z), Vector3.UP, true)
						if man.action != "throw" and since > 0.3:
							man.play("throw")
					else:
						var k := clampf((since - 0.6) / maxf(f.throw_time - 0.6, 0.2), 0.0, 1.0)
						var from: Vector3 = man.position + Vector3(0, 1.8, 0)
						ball.position = from.lerp(to, k) + Vector3(0, sin(PI * k) * from.distance_to(to) * 0.08, 0)
		_run_between(outcome.runs)
		match f.kind:
			"caught": end = f.time + 1.0
			"field": end = maxf(f.time + f.throw_time, outcome.runs * Fielding.RUN_TIME) + 0.2
			_: end = pts.size() * Physics.STEP + 0.5
	_trail()
	if clock >= end:
		_finish_ball()

## Both batters swap ends once per run.
func _run_between(runs: int) -> void:
	if runs == 0 or runs > 3:
		return
	var done := clock / Fielding.RUN_TIME
	var pos := pingpong(minf(done, float(runs)), 1.0)
	var moving := done < runs
	var forward := int(done) % 2 == 0
	batter.position = Vector3(0.9, 0, lerpf(-8.75, 8.9, pos))
	runner.position = Vector3(-1.0, 0, lerpf(8.9, -8.75, pos))
	for p in [batter, runner]:
		if p == batter and clock < 0.35:
			continue
		p.move = 6.0 if moving else 0.0
		p.action = ""
	batter.rotation.y = 0.0 if forward else PI
	runner.rotation.y = PI if forward else 0.0

func _finish_ball() -> void:
	phase = S.RESULT
	clock = 0.0
	batter.move = 0.0
	runner.move = 0.0
	if replaying:
		return
	var s: String = outcome.shot.name
	var sub := "%s %s  %d km/h" % [Delivery.BOWLERS[delivery.bowler], delivery.variation, delivery.kmh]
	if outcome.shot.timing != "":
		sub += "  |  %s, %s" % [s, outcome.shot.timing]
	state.apply(outcome)
	message.emit(outcome.text, sub)
	if outcome.wicket != "":
		umpire.play("umpire_out")
		sfx.play("crowd")
		if outcome.wicket == "Bowled":
			bowler.play("celebrate")
	elif outcome.boundary > 0:
		umpire.play("umpire_four" if outcome.boundary == 4 else "umpire_six")
		sfx.play("crowd")
	elif not outcome.legal:
		umpire.play("umpire_wide")
	changed.emit()

## Plays the last delivery again from the side camera without changing the score.
func replay() -> void:
	if phase != S.WAIT or last_ball.is_empty():
		return
	replaying = true
	delivery = last_ball.delivery
	outcome = last_ball.outcome
	shot_input = {"style": "", "aim": 0.0, "press": -1.0}
	var played: Dictionary = last_ball.shot
	if played.get("press", -1.0) >= 0.0:
		shot_input = played.duplicate()
	bowler.position = Vector3(BOWL_X + 0.22, 0, 9.0)
	bowler.play("bowl")
	batter.shot_style = shot_input.style
	phase = S.FLIGHT
	clock = 0.0
	bounced = false
	ball.visible = true

func _next_ball() -> void:
	if state.complete:
		phase = S.DONE
		finished.emit(state.result())
		return
	if state.innings != shown_innings:
		shown_innings = state.innings
		_new_innings()
		message.emit("INNINGS BREAK", "%s need %d to win" % [state.names[state.batting_team()], state.target()])
		return
	_ready_ball()

func cycle_camera() -> void:
	cam_mode = (cam_mode + 1) % CAMERAS.size()
	changed.emit()

func _trail() -> void:
	for i in range(trail.size() - 1, 0, -1):
		trail[i].position = trail[i - 1].position
		trail[i].visible = ball.visible and trail[i - 1].visible
	trail[0].position = ball.position
	trail[0].visible = ball.visible

func _camera(delta: float) -> void:
	var mode := cam_mode
	var live := phase == S.PLAY or (phase == S.RESULT and not outcome.is_empty())
	if mode == 0:
		mode = 2 if user_batting() else 1
		if replaying:
			mode = 4
	var pos := Vector3(1.0, 4.2, 17.0)
	var look := Vector3(0, 0.4, -5.0)
	var fov := 34.0
	match mode:
		1:
			pos = Vector3(0.9, 4.8, 17.0)
			look = Vector3(0, 0.0, -4.0)
		2:
			pos = Vector3(-1.0, 3.1, -14.6)
			look = Vector3(0, 0.7, 2.0)
			fov = 46.0
		3:
			pos = Vector3(2.0, 14.0, 44.0)
			look = Vector3(0, 0, -4.0)
			fov = 26.0
		4:
			pos = Vector3(-17.0, 3.0, -4.0)
			look = Vector3(0, 0.8, -4.0)
			fov = 45.0
	var cut := false
	if live and outcome.shot.hit:
		# Follow the ball from high up behind the striker's line of hit.
		var b := ball.position
		var away := Vector3(b.x, 0, b.z + 9.0)
		var dir := away.normalized() if away.length() > 1.0 else Vector3(0, 0, 1)
		pos = Vector3(0, 14.0, -9.0) - dir * 16.0
		look = b.lerp(Vector3(b.x, 0, b.z), 0.5)
		fov = 45.0
	elif phase == S.WAIT and clock < delta * 1.5:
		cut = true
	cam.position = pos if cut else cam.position.lerp(pos, 1.0 - exp(-delta * 4.0))
	cam.fov = lerpf(cam.fov, fov, 1.0 - exp(-delta * 4.0))
	cam.look_at(look)
