extends "res://scripts/match/match.gd"
## Two phones, one match. The host decides every result and sends it to the guest.
## Each batter's timing is measured on their own screen, so network delay cannot spoil a shot.

signal link_changed(up: bool)

const SHOT_WAIT := 8000   # ms the host waits for the other phone before giving up on it

var net: Node
var hosting := true
var ball_no := 0           # both phones must agree which ball a message is about
var peer_ready := -1       # last ball number the other phone is ready for
var pending_bowl := {}
var sent_shot := false
var lan_choice := 0
var calls: Array = []      # this ball's run calls
var calls_final := false
var finalised := false
var result_message := {}
var waiting_since := 0
var throw_broken := false
var asked := false         # the guest bowler has sent this ball's request

func setup(config: Dictionary) -> void:
	super.setup(config)
	is_lan = true

func _ready() -> void:
	net.received.connect(_on_message)
	super._ready()

## Sent by the host to a guest who is joining, or joining again.
func snapshot() -> Dictionary:
	return {"state": state.to_dict(), "ball": ball_no, "hand": 0}

func restore(data: Dictionary) -> void:
	state.load_dict(data.state)
	ball_no = data.ball
	shown_innings = state.innings
	shown_super = state.super_over
	peer_ready = -1
	pending_bowl = {}
	_new_innings()

## The other phone vanished: hold everything. The unfinished ball is not scored.
func link_lost() -> void:
	set_process(false)
	link_changed.emit(false)

func link_restored() -> void:
	peer_ready = -1
	pending_bowl = {}
	set_process(true)
	if state.complete:
		phase = S.DONE
	else:
		_ready_ball()
	link_changed.emit(true)

func _ready_ball() -> void:
	sent_shot = false
	calls = []
	calls_final = false
	finalised = false
	result_message = {}
	waiting_since = 0
	throw_broken = false
	asked = false
	super._ready_ball()
	net.send({"t": "ready", "ball": ball_no})
	if hosting and not pending_bowl.is_empty():
		_host_bowl.call_deferred(pending_bowl)

func replay() -> void:
	pass   # replays would let the two phones drift apart

func swap_sides() -> void:
	pass

func toggle_stance() -> void:
	if phase != S.WAIT or not user_batting():
		return
	super.toggle_stance()
	net.send({"t": "stance", "ball": ball_no, "hand": hand()})

func cycle_throw() -> void:
	if phase == S.WAIT:
		super.cycle_throw()

## Only the bowler starts a ball.
func start_ball(accuracy := -1.0) -> void:
	if phase != S.WAIT or user_batting() or asked:
		return
	asked = true
	var cmd := {"t": "bowl", "ball": ball_no, "bowler": state.current().bowler, "variation": variation,
		"aim": aim, "accuracy": maxf(accuracy, 0.0), "around": around, "preset": field_preset,
		"custom": custom_field, "throw": throw_choice}
	if hosting:
		_host_bowl(cmd)
	else:
		net.send(cmd)

func _host_bowl(cmd: Dictionary) -> void:
	if cmd.ball != ball_no or state.complete:
		return
	if phase != S.WAIT or peer_ready < ball_no:
		pending_bowl = cmd   # the other phone is still watching the last ball
		return
	pending_bowl = {}
	state.set_bowler(int(cmd.bowler))
	around = bool(cmd.around)
	lan_choice = clampi(int(cmd.throw), 0, 2)
	field_preset = cmd.preset if cmd.preset == "Custom" or cmd.preset in Fielding.PRESETS else "Balanced"
	custom_field = cmd.custom
	_ready_ball_silently()
	variation = cmd.variation if cmd.variation in Delivery.VARIATIONS[bowler_type] else Delivery.VARIATIONS[bowler_type][0]
	var a: Vector2 = cmd.aim
	aim = Vector2(clampf(a.x, -1.6, 1.4), clampf(a.y, -11.5, -0.5))
	var tired := minf(MatchState.figures(state.current(), state.current().bowler).balls * 0.004, 0.2)
	error = clampf(float(cmd.accuracy), 0.0, 1.0) + tired
	_begin_runup()
	net.send({"t": "runup", "ball": ball_no, "bowler": state.current().bowler, "around": around})

## Re-places everyone for the chosen bowler and field without announcing readiness again.
func _ready_ball_silently() -> void:
	super._ready_ball()

func _begin_runup() -> void:
	bowler.position.z = _runup_start()
	bowler.play("")
	phase = S.RUNUP
	clock = 0.0
	changed.emit()

func _release() -> void:
	if not hosting:
		return   # the guest waits for the host's delivery
	delivery = Delivery.create(bowler_type, variation, aim, clampf(error, 0.0, 1.0), rng, hand(), around)
	delivery.noball = Rules.is_no_ball(delivery, clampf(error, 0.0, 1.0), rng)
	net.send({"t": "release", "ball": ball_no, "delivery": delivery, "field": field, "bowler": state.current().bowler,
		"around": around, "hand": hand(), "choice": lan_choice, "bowler_type": bowler_type})
	_launch()

func _launch() -> void:
	shot_input = {}
	sent_shot = false
	waiting_since = 0
	bounced = false
	phase = S.FLIGHT
	clock = 0.0
	ball.visible = true
	if delivery.noball:
		message.emit("NO BALL", "Free hit next ball")

func _runup() -> void:
	if not hosting and clock > 1.45:
		bowler.move = 0.0
		return
	super._runup()

func _flight() -> void:
	var pts: PackedVector3Array = delivery.points
	ball.position = Physics.at(pts, clock)
	_trail()
	if not bounced and delivery.bounce >= 0 and clock >= delivery.bounce * Physics.STEP:
		bounced = true
		sfx.play("bounce")
	var arrive: float = delivery.arrive
	if user_batting():
		if auto_play and shot_input.is_empty() and clock >= arrive - 0.14:
			swing(["drive", "loft", "defend"][ball_no % 3], float(ball_no * 37 % 120 - 60))
		var swung: bool = not shot_input.is_empty()
		if not sent_shot and ((swung and clock >= maxf(arrive, shot_input.press)) or clock >= arrive + Batting.LATE_LIMIT):
			sent_shot = true
			var shot: Dictionary = shot_input if swung else {"style": "", "aim": 0.0, "press": -1.0}
			if hosting:
				_host_decide(shot)
			else:
				net.send({"t": "shot", "ball": ball_no, "style": shot.style, "aim": shot.aim, "press": shot.press})
	elif hosting and clock >= arrive + Batting.LATE_LIMIT:
		if waiting_since == 0:
			waiting_since = Time.get_ticks_msec()
		elif Time.get_ticks_msec() - waiting_since > SHOT_WAIT:
			_host_decide({"style": "", "aim": 0.0, "press": -1.0})

func _host_decide(shot: Dictionary) -> void:
	shot_input = shot
	outcome = Rules.play(delivery, shot.style, shot.aim, shot.press, 1.1, 0.85, field, rng, state.current().free_hit)
	net.send({"t": "outcome", "ball": ball_no, "outcome": outcome, "shot": shot})
	_play_outcome()

func _play_outcome() -> void:
	waiting_since = 0
	last_ball = {"events": [], "choice": lan_choice}
	_start_play()
	decided_at = delivery.arrive + (Batting.LATE_LIMIT if shot_input.press < 0.0 else 0.0)

func _update_throw() -> void:
	if running == null:
		return
	var f: Dictionary = outcome.field
	throw_end = [Fielding.nearest_end(f), -1, 1][lan_choice]
	throw_at = Fielding.throw_arrival(f, throw_end)

func _record(what: String) -> void:
	if not can_run() or not user_batting() or clock >= throw_at:
		return
	calls.append([clock, what])
	net.send({"t": "call", "ball": ball_no, "at": clock, "what": what})

func can_run() -> bool:
	return phase == S.PLAY and running != null and not running.dead and clock < throw_at

func _step_running(_delta: float) -> void:
	if running.dead:
		return
	if auto_play and user_batting() and ball_no % 2 == 0 and calls.is_empty() and clock > 0.5 and throw_at - clock > 3.2:
		_record("run")
	running = Running.replayed(calls, minf(clock, throw_at))
	if clock < throw_at:
		return
	if user_batting() and not calls_final:
		calls_final = true
		if not hosting:
			net.send({"t": "calls", "ball": ball_no, "calls": calls})
	if hosting:
		if not calls_final:
			# Waiting for the guest batter's full list of calls.
			if waiting_since == 0:
				waiting_since = Time.get_ticks_msec()
			if Time.get_ticks_msec() - waiting_since < 2500:
				return
		running = Running.replayed(calls, throw_at)
	running.arrive(throw_end)
	if running.out_who != "":
		_break_at_end(running.out_end)
	if hosting:
		Rules.finish(outcome, running)

func _break_at_end(end: int) -> void:
	if not throw_broken:
		throw_broken = true
		stadium.break_stumps(true, 0 if end < 0 else 1)
		sfx.play("wicket")

## The host scores the ball when its animation ends; the guest shows the host's result.
func _finish_ball() -> void:
	if hosting:
		if running != null and not running.dead:
			return
		super._finish_ball()
	else:
		if result_message.is_empty():
			return
		var r := result_message
		phase = S.RESULT
		clock = 0.0
		batter.move = 0.0
		runner.move = 0.0
		outcome = r.outcome
		if outcome.wicket == "Run out":
			_break_at_end(outcome.out_end)
		state.load_dict(r.state)
		ball_no = r.ball
		_announce(r.sub)

func _announce(sub: String) -> void:
	if hosting and not finalised:
		finalised = true
		ball_no += 1
		net.send({"t": "result", "was": ball_no - 1, "ball": ball_no, "outcome": outcome, "sub": sub, "state": state.to_dict()})
	super._announce(sub)

## Everything arriving from the other phone is checked: right ball, right role.
func _on_message(msg: Dictionary) -> void:
	var kind: String = msg.get("t", "")
	if hosting:
		match kind:
			"ready":
				if msg.ball == ball_no:
					peer_ready = ball_no
					if not pending_bowl.is_empty():
						_host_bowl(pending_bowl)
			"bowl":
				if user_batting():    # the guest is the bowler only while we bat
					_host_bowl(msg)
			"stance":
				if msg.ball == ball_no and phase == S.WAIT and not user_batting():
					state.striker().hand = 1 if msg.hand > 0 else -1
					_place_batters()
					changed.emit()
			"shot":
				if msg.ball == ball_no and phase == S.FLIGHT and not user_batting():
					var press: float = msg.press
					if press >= 0.0:
						batter.shot_style = msg.style
						batter.play("shot")
					_host_decide({"style": str(msg.style), "aim": float(msg.aim), "press": press})
			"call":
				if msg.ball == ball_no and not user_batting() and not calls_final:
					calls.append([float(msg.at), str(msg.what)])
			"calls":
				if msg.ball == ball_no and not user_batting():
					calls = msg.calls
					calls_final = true
		return
	match kind:
		"stance":
			if msg.ball == ball_no and phase == S.WAIT and user_batting() == false:
				state.striker().hand = msg.hand
				_place_batters()
				changed.emit()
		"runup":
			if msg.ball == ball_no:
				state.current().bowler = msg.bowler
				around = msg.around
				_ready_ball_silently()
				_begin_runup()
		"release":
			if msg.ball == ball_no:
				state.current().bowler = msg.bowler
				state.striker().hand = msg.hand
				bowler_type = msg.bowler_type
				around = msg.around
				field.assign(msg.field)
				for i in fielders.size():
					_place_fielder(i)
				_label_fielders()
				lan_choice = msg.choice
				delivery = msg.delivery
				_place_batters()
				bowler.position = Vector3(delivery.release.x - 0.25, 0, 9.0)
				bowler.play("bowl")
				_launch()
		"outcome":
			if msg.ball == ball_no and phase == S.FLIGHT:
				if not user_batting():
					shot_input = msg.shot
					if shot_input.press >= 0.0:
						batter.shot_style = shot_input.style
						batter.play("shot")
				else:
					shot_input = msg.shot
				outcome = msg.outcome
				_play_outcome()
		"call":
			if msg.ball == ball_no and not user_batting():
				calls.append([float(msg.at), str(msg.what)])
		"result":
			if msg.was == ball_no:
				result_message = msg
				if phase == S.FLIGHT or phase == S.WAIT or phase == S.RUNUP:
					# We never got to play this ball out; just show the score.
					outcome = msg.outcome
					_finish_ball()
