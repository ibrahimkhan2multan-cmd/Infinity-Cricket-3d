extends Node3D
## Runs one match: ball by ball, players, cameras. The HUD only calls the public functions.
const Physics = preload("res://scripts/core/physics.gd")
const Delivery = preload("res://scripts/core/delivery.gd")
const Batting = preload("res://scripts/core/batting.gd")
const Fielding = preload("res://scripts/core/fielding.gd")
const Rules = preload("res://scripts/core/rules.gd")
const MatchState = preload("res://scripts/core/match_state.gd")
const AI = preload("res://scripts/core/ai.gd")
const Running = preload("res://scripts/core/running.gd")
const Stadium = preload("res://scripts/match/stadium.gd")
const Player = preload("res://scripts/match/player.gd")
const Mat = preload("res://scripts/match/mat.gd")
const Commentary = preload("res://scripts/core/commentary.gd")

signal changed
signal message(text: String, sub: String)
signal finished(result: String)

enum S { WAIT, RUNUP, FLIGHT, PLAY, RESULT, DONE }
const CAMERAS := ["Auto", "Behind bowler", "Batting", "Broadcast", "Side"]
const THROW_CHOICES := ["Auto", "Keeper end", "Bowler end"]

var cfg: Dictionary
var state := MatchState.new()
var sfx: Node
var phase := S.WAIT
var clock := 0.0
var rng := RandomNumberGenerator.new()
var cam_mode := 0
var auto_play := false   # used by tests and the screenshot tool
var my_team := 0         # which of cfg.teams the player on this phone controls
var is_lan := false
var armed := -1.0         # two players: the bowler's accuracy, held until the batter is ready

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
var error := 0.2
var delivery := {}
var shot_input := {}
var outcome := {}
var bounced := false
var replaying := false
var decided_at := 0.0
var shown_innings := 0
var shown_super := 0
var last_ball := {}
var around := false        # bowl round the wicket
var throw_choice := 0      # where your fielders throw
var field_preset := "Balanced"
var custom_field: Array = []
var ai_field := "Balanced"
var running: RefCounted
var run_margin := 0.3
var throw_end := 1
var throw_at := 0.0
var run_events: Array = []  # [time, "run"/"back"] still to be replayed

func setup(config: Dictionary) -> void:
	cfg = config
	state.overs = cfg.overs
	state.practice = cfg.practice
	state.super_over_rule = cfg.get("super_over", true)
	state.names = [cfg.teams[0].name, cfg.teams[1].name]
	my_team = cfg.get("my_team", 0)
	state.batting_first = my_team if cfg.bat_first else 1 - my_team
	rng.randomize()

func _ready() -> void:
	stadium = Stadium.new()
	add_child(stadium)
	stadium.build(cfg.night, cfg.quality, cfg.get("weather", 0))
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
	return state.batting_team() == my_team

## Two people on one phone control both sides.
func shared() -> bool:
	return cfg.get("local2", false)

func human_bats() -> bool:
	return shared() or user_batting()

func human_bowls() -> bool:
	return shared() or not user_batting()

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
	last_ball = {}
	_ready_ball()
	changed.emit()

## Also resets the variation and aim marker to sensible defaults.
func choose_bowler(type: int, v: String) -> void:
	if phase != S.WAIT and phase != S.RESULT:
		return
	bowler_type = type
	variation = v if v != "" else Delivery.VARIATIONS[type][0]
	aim = Delivery.default_aim(variation, hand())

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
	_sync_bowler()
	_set_field()
	_label_fielders()
	for i in fielders.size():
		var f := fielders[i]
		f.move = 0.0
		f.look_at_from_position(f.position, Vector3(0, 0, -Physics.HALF_PITCH), Vector3.UP, true)
		f.play("crouch" if i == 0 or i == 2 else "")
	bowler.position = Vector3(_bowler_x() * 1.6, 0, _runup_start())
	bowler.rotation = Vector3(0, PI, 0)
	_place_batters()
	umpire.position = Vector3(-1.5, 0, 12.4)
	umpire.rotation = Vector3(0, PI, 0)
	umpire.play("")
	ball.visible = false
	stadium.break_stumps(false)
	stadium.break_stumps(false, 1)
	running = null
	changed.emit()

## A new over needs a bowler; the computer also picks its side and field.
func _sync_bowler() -> void:
	var fresh: bool = state.current().bowler < 0
	state.ensure_bowler(rng)
	var type: int = MatchState.BOWLERS[state.current().bowler]
	if type != bowler_type or not variation in Delivery.VARIATIONS[type] or aim == Vector2.ZERO:
		choose_bowler(type, "")
	if fresh and not human_bowls() and not is_lan:
		around = rng.randf() < 0.3
		ai_field = Fielding.PRESETS[rng.randi() % 3]

## Change bowler. Only possible before the over starts (any time in practice).
func next_bowler() -> void:
	if phase != S.WAIT or not human_bowls() or armed >= 0.0:
		return
	var list := state.eligible()
	var at: int = list.find(state.current().bowler)
	if state.set_bowler(list[(at + 1) % list.size()]):
		_ready_ball()

## Squad number of the player at a fielding position: keeper, bowler, then the rest.
func squad_of(position_index: int) -> int:
	var bowling: int = state.current().bowler
	if position_index == 0:
		return MatchState.KEEPER
	if position_index == 1:
		return bowling
	var others := range(11).filter(func(i): return i != MatchState.KEEPER and i != bowling)
	return others[position_index - 2]

func player_name(team: int, index: int) -> String:
	return cfg.teams[team].players[index]

func _label_fielders() -> void:
	for i in fielders.size():
		fielders[i].number_label.text = str(squad_of(i) + 1)

## Scorecard wording for how the batter got out.
func _dismissal() -> String:
	var team := 1 - state.batting_team()
	var by := player_name(team, state.current().bowler)
	var who := ""
	if not outcome.field.is_empty() and outcome.field.fielder >= 0:
		who = player_name(team, squad_of(outcome.field.fielder))
	match outcome.wicket:
		"Bowled": return "b " + by
		"LBW": return "lbw b " + by
		"Stumped": return "st %s b %s" % [player_name(team, MatchState.KEEPER), by]
		"Caught": return ("c & b " + by) if outcome.field.fielder == 1 else "c %s b %s" % [who, by]
		"Run out": return "run out (%s)" % who
	return ""

func hand() -> int:
	return state.striker().hand

func _release_x() -> float:
	return Delivery.ROUND_X if around else Delivery.OVER_X

## Body position: the right arm sits 0.25 to the +X side when running in.
func _bowler_x() -> float:
	return _release_x() - 0.25

func _place_fielder(i: int) -> void:
	var f := fielders[i]
	f.position = Vector3(field[i].x, 0, field[i].y)
	f.look_at_from_position(f.position, Vector3(0, 0, -Physics.HALF_PITCH), Vector3.UP, true)

func _set_field() -> void:
	var spin := bowler_type >= 2
	if not human_bowls():
		field = Fielding.make_field(spin, ai_field, hand())
	else:
		field = Fielding.make_field(spin, field_preset if field_preset != "Custom" else "Balanced", hand(),
			custom_field if field_preset == "Custom" else [])
	for i in fielders.size():
		_place_fielder(i)

func _place_batters() -> void:
	var s: Dictionary = state.current()
	var h := hand()
	batter.position = Vector3(0.36 * h, 0, -8.75)
	batter.rotation = Vector3(0, -PI / 2 * h, 0)   # side-on, chest to the off side
	batter.move = 0.0
	batter.number_label.text = str(s.striker + 1)
	batter.play("stance")
	# The non-striker waits on the side away from the bowler.
	runner.position = Vector3(1.9 if _release_x() < 0.0 else -1.9, 0, 8.9)
	runner.rotation = Vector3(0, PI, 0)
	runner.move = 0.0
	runner.number_label.text = str(s.non_striker + 1)
	runner.play("")

## Change-sides controls. All only act between balls.
func toggle_stance() -> void:
	if phase != S.WAIT or not human_bats():
		return
	state.striker().hand = -hand()
	_set_field()
	_place_batters()
	changed.emit()

func toggle_around() -> void:
	if phase != S.WAIT or not human_bowls() or armed >= 0.0:
		return
	around = not around
	_ready_ball()

func cycle_throw() -> void:
	throw_choice = (throw_choice + 1) % THROW_CHOICES.size()
	_update_throw()
	changed.emit()

func set_field(preset: String, custom: Array) -> void:
	field_preset = preset
	custom_field = custom
	if phase == S.WAIT:
		_ready_ball()

## Practice only: swap between batting and bowling.
func swap_sides() -> void:
	if not state.practice or (phase != S.WAIT and phase != S.RESULT):
		return
	state.batting_first = 1 - state.batting_first
	for i in state.scores.size():
		state.scores[i] = MatchState._blank()
	last_ball = {}
	_new_innings()

## Continue a saved match, or one being rejoined over the network.
func restore_state(data: Dictionary) -> void:
	state.load_dict(data)
	shown_innings = state.innings
	shown_super = state.super_over
	_new_innings()

func _runup_start() -> float:
	return [22.0, 18.0, 13.0, 13.0][bowler_type]

## Starts the run-up. accuracy is 0 (perfect) to 1, from the HUD meter.
func start_ball(accuracy := -1.0) -> void:
	if phase != S.WAIT:
		return
	# Tiring bowlers lose a little accuracy.
	var bowled: int = MatchState.figures(state.current(), state.current().bowler).balls
	var fatigue := minf(bowled * 0.004, 0.2)
	error = (accuracy if accuracy >= 0.0 else 0.25) + fatigue
	armed = -1.0
	bowler.position.z = _runup_start()
	bowler.play("")
	phase = S.RUNUP
	clock = 0.0
	changed.emit()

## The batter's touch. Only the first one per ball counts.
func swing(style: String, direction: float) -> void:
	if not human_bats() or phase != S.FLIGHT or not shot_input.is_empty():
		return
	shot_input = {"style": style, "aim": direction, "press": clock}
	batter.shot_style = style
	batter.play("shot")

func _release() -> void:
	if not human_bowls():
		delivery = AI.bowl(bowler_type, cfg.difficulty, rng, hand(), around)
	else:
		delivery = Delivery.create(bowler_type, variation, aim, clampf(error, 0.0, 1.0), rng, hand(), around)
	if not human_bats():
		var chasing: bool = state.current().free_hit or (state.innings == 1
			and state.target() - state.current().runs > (state.overs * 6 - state.current().balls) * 1.2)
		var plan := AI.bat(delivery, cfg.difficulty, chasing, rng)
		shot_input = plan if plan.style != "" else {"style": "", "aim": 0.0, "press": -1.0}
	var looseness: float = [0.3, 0.2, 0.12][cfg.difficulty] if not human_bowls() else clampf(error, 0.0, 1.0)
	delivery.noball = Rules.is_no_ball(delivery, looseness, rng)
	if delivery.noball:
		message.emit("NO BALL", "Free hit next ball")
	bounced = false
	phase = S.FLIGHT
	clock = 0.0
	ball.visible = true

func _decide() -> void:
	var has := not shot_input.is_empty()
	var skill: float = [1.45, 1.1, 0.85][cfg.difficulty] if human_bats() else 1.0
	var catching: float = [0.7, 0.82, 0.92][cfg.difficulty] if human_bats() else 0.85
	outcome = Rules.play(delivery, shot_input.get("style", "") if has else "", shot_input.get("aim", 0.0),
		shot_input.get("press", -1.0), skill, catching, field, rng, state.current().free_hit)
	last_ball = {"delivery": delivery, "outcome": outcome, "shot": shot_input.duplicate(),
		"field": field.duplicate(), "stance": [batter.position, batter.rotation], "events": [], "choice": throw_choice}
	_start_play()

func _start_play() -> void:
	decided_at = clock
	phase = S.PLAY
	clock = 0.0
	bounced = false
	if outcome.shot.hit:
		sfx.play("bat")
	elif outcome.get("pad", false) or outcome.wicket == "LBW":
		sfx.play("bounce")
	# Byes and leg byes are fielded exactly like a hit.
	if not outcome.field.is_empty():
		if outcome.field.fielder >= 0:
			fielders[outcome.field.fielder].play("")
		if outcome.field.kind == "field":
			running = Running.new()
			run_margin = AI.run_margin(cfg.difficulty, rng)
			_update_throw()

## Which end the ball is going to, and when it gets there. Fixed once it leaves the hand.
func _update_throw() -> void:
	if phase != S.PLAY or running == null or running.dead:
		return
	var f: Dictionary = outcome.field
	if clock > f.time + 0.35:
		return
	var choice: int = throw_choice if human_bowls() else 0
	if replaying:
		choice = last_ball.choice
	throw_end = [Fielding.nearest_end(f), -1, 1][choice]
	throw_at = Fielding.throw_arrival(f, throw_end)
	if not replaying:
		last_ball.choice = choice

## The batting side's RUN and BACK buttons.
func call_run() -> void:
	_record("run")

func turn_back() -> void:
	_record("back")

func can_run() -> bool:
	return phase == S.PLAY and not replaying and running != null and not running.dead

func _record(what: String) -> void:
	if not can_run() or not human_bats():
		return
	# A tap takes effect from the next frame, so it is stamped just after this one.
	last_ball.events.append([clock + 0.001, what])
	running.call_run() if what == "run" else running.turn_back()

func _step_running(delta: float) -> void:
	if running.dead:
		return
	if replaying:
		while not run_events.is_empty() and run_events[0][0] <= clock:
			var event: Array = run_events.pop_front()
			running.call_run() if event[1] == "run" else running.turn_back()
	elif not human_bats() or auto_play:
		var before: bool = running.active
		running.think(clock, throw_at, run_margin)
		if running.active and not before:
			run_margin = AI.run_margin(cfg.difficulty, rng)
			last_ball.events.append([clock, "run"])
	running.step(delta)
	if clock >= throw_at:
		running.arrive(throw_end)
		if running.out_who != "":
			stadium.break_stumps(true, 0 if running.out_end < 0 else 1)
			sfx.play("wicket")
		if not replaying:
			Rules.finish(outcome, running)

func _process(delta: float) -> void:
	clock += delta
	match phase:
		S.WAIT:
			if auto_play and clock > 0.4:
				start_ball(0.15)
		S.RUNUP: _runup()
		S.FLIGHT: _flight()
		S.PLAY: _play_out(delta)
		S.RESULT:
			if clock > (1.2 if auto_play else 2.2):
				_next_ball()
	ball.scale = Vector3.ONE * (2.4 if phase == S.PLAY and not outcome.field.is_empty() else 1.0)
	marker.visible = phase == S.WAIT and human_bowls() and armed < 0.0
	marker.position = Vector3(aim.x, 0.03, aim.y)
	_camera(delta)

func _runup() -> void:
	var dur := 1.5
	var t := clampf(clock / dur, 0.0, 1.0)
	bowler.position.z = lerpf(_runup_start(), 9.0, t)
	bowler.position.x = lerpf(_bowler_x() * 1.6, _bowler_x(), t)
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
	if not human_bats() and shot_input.press >= 0.0 and clock >= shot_input.press and batter.action != "shot":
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
	var end := 0.0
	if outcome.field.is_empty():
		var pts: PackedVector3Array = delivery.points
		var t: float = decided_at + clock
		ball.position = Physics.at(pts, t)
		var keeper := fielders[0]
		end = 0.9
		if outcome.get("pad", false) or outcome.wicket == "LBW":
			# Stopped by the pads: drop at the batter's feet.
			var c: Vector3 = delivery.contact
			ball.position = Vector3(c.x, maxf(c.y - 3.0 * clock * clock, 0.05), c.z + minf(clock, 0.4))
			end = 1.1
		elif outcome.broken and outcome.wicket != "Stumped":
			if ball.position.z <= Delivery.STUMPS_Z and not bounced:
				bounced = true
				stadium.break_stumps(true)
				sfx.play("wicket")
			if bounced:
				ball.position = Vector3(0, 0.2, Delivery.STUMPS_Z - 0.3)
		elif ball.position.z <= keeper.position.z + 0.3 or (outcome.wicket == "Stumped" and clock > 0.3):
			ball.position = keeper.position + Vector3(0, 0.8, 0.35)
			keeper.play("catch")
			if outcome.wicket == "Stumped":
				end = 1.6
				if clock > 0.55 and not bounced:
					bounced = true
					stadium.break_stumps(true)
					sfx.play("wicket")
				if clock > 0.55:
					ball.position = Vector3(0, 0.6, Delivery.STUMPS_Z)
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
					var to := Vector3(0, 0.7, throw_end * Physics.HALF_PITCH)
					if since < 0.6:
						ball.position = man.position + Vector3(0, 1.0, 0)
						man.look_at_from_position(man.position, Vector3(to.x, 0, to.z), Vector3.UP, true)
						if man.action != "throw" and since > 0.3:
							man.play("throw")
					else:
						var k := clampf((since - 0.6) / maxf(throw_at - f.time - 0.6, 0.2), 0.0, 1.0)
						var from: Vector3 = man.position + Vector3(0, 1.8, 0)
						ball.position = from.lerp(to, k) + Vector3(0, sin(PI * k) * from.distance_to(to) * 0.08, 0)
		if running != null:
			_step_running(delta)
			_show_running()
		match f.kind:
			"caught": end = f.time + 1.0
			"field": end = maxf(throw_at, clock + 1.0 if running.active and not running.dead else 0.0) + 0.7
			_: end = pts.size() * Physics.STEP + 0.5
	_trail()
	if clock >= end:
		_finish_ball()

## Moves both batters according to how far the current run has got.
func _show_running() -> void:
	if running.done == 0 and not running.active and running.progress == 0.0:
		return
	var home := -8.75 if running.done % 2 == 0 else 8.9
	var other := 8.9 if running.done % 2 == 0 else -8.75
	batter.position = Vector3(0.9, 0, lerpf(home, other, running.progress))
	runner.position = Vector3(-1.1, 0, lerpf(other, home, running.progress))
	for pair in [[batter, home, other], [runner, other, home]]:
		var p: Node3D = pair[0]
		p.move = 6.0 if running.active and not running.dead else 0.0
		p.action = ""
		var toward: float = pair[1] if running.back else pair[2]
		p.rotation.y = 0.0 if toward > p.position.z else PI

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
	if outcome.wicket != "":
		outcome.how = _dismissal()
		sub = "%s  |  %s" % [player_name(state.batting_team(), state.current().striker if outcome.get("out_who", "striker") == "striker" else state.current().non_striker), outcome.how]
	var had_over: bool = outcome.legal and (state.current().balls + 1) % 6 == 0
	var innings_before := [state.innings, state.super_over]
	state.apply(outcome)
	if [state.innings, state.super_over] == innings_before and not state.complete:
		if had_over:
			sub += "  |  Over. Batters change strike"
		if state.current().free_hit:
			sub += "  |  FREE HIT next"
	_announce(sub)

func _announce(sub: String) -> void:
	if cfg.get("commentary", true):
		var s: Dictionary = state.current()
		sub += "\n" + Commentary.line(outcome, s.balls + s.runs)
	message.emit(outcome.text, sub)
	if outcome.wicket != "":
		umpire.play("umpire_out")
		sfx.play("crowd")
		if outcome.wicket in ["Bowled", "LBW"]:
			bowler.play("celebrate")
	elif outcome.boundary > 0:
		umpire.play("umpire_four" if outcome.boundary == 4 else "umpire_six")
		sfx.play("crowd")
	elif outcome.noball:
		umpire.play("umpire_noball")
	elif outcome.wide:
		umpire.play("umpire_wide")
	changed.emit()

## Plays the last delivery again from the side camera without changing the score.
func replay() -> void:
	if phase != S.WAIT or last_ball.is_empty() or state.complete:
		return
	replaying = true
	delivery = last_ball.delivery
	outcome = last_ball.outcome
	shot_input = {"style": "", "aim": 0.0, "press": -1.0}
	var played: Dictionary = last_ball.shot
	if played.get("press", -1.0) >= 0.0:
		shot_input = played.duplicate()
	bowler.position = Vector3(delivery.release.x - 0.25, 0, 9.0)
	field.assign(last_ball.field)
	for i in fielders.size():
		_place_fielder(i)
	batter.position = last_ball.stance[0]
	batter.rotation = last_ball.stance[1]
	batter.play("stance")
	runner.position = Vector3(1.9 if delivery.release.x < 0.0 else -1.9, 0, 8.9)
	run_events = last_ball.events.duplicate()
	stadium.break_stumps(false)
	stadium.break_stumps(false, 1)
	running = null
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
	if state.super_over != shown_super:
		shown_super = state.super_over
		shown_innings = 0
		_new_innings()
		message.emit("SUPER OVER", "Scores level. %s bat first" % state.names[state.batting_team()])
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
		mode = 2 if (user_batting() if not shared() else phase != S.WAIT or armed >= 0.0) else 1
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
	if live and not outcome.field.is_empty():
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
