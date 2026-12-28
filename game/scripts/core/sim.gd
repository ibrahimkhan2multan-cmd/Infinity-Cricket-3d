extends RefCounted
## Plays balls and whole matches without graphics, using the same rules as the 3D game.
const AI = preload("res://scripts/core/ai.gd")
const Rules = preload("res://scripts/core/rules.gd")
const Running = preload("res://scripts/core/running.gd")
const Fielding = preload("res://scripts/core/fielding.gd")
const MatchState = preload("res://scripts/core/match_state.gd")

static func play_ball(state: RefCounted, difficulty: int, rng: RandomNumberGenerator) -> void:
	state.ensure_bowler(rng)
	var s: Dictionary = state.current()
	var hand: int = state.striker().hand
	var type: int = MatchState.BOWLERS[s.bowler]
	var delivery := AI.bowl(type, difficulty, rng, hand)
	delivery.noball = Rules.is_no_ball(delivery, 0.2, rng)
	var chasing: bool = state.innings == 1 and state.target() - s.runs > (state.overs * 6 - s.balls) * 1.2
	var plan := AI.bat(delivery, difficulty, chasing or s.free_hit, rng)
	var out := Rules.play(delivery, plan.style, plan.aim, plan.press, 1.0, 0.85,
		Fielding.make_field(type >= 2, "Balanced", hand), rng, s.free_hit)
	if not out.field.is_empty() and out.field.kind == "field":
		var end := Fielding.nearest_end(out.field)
		var at := Fielding.throw_arrival(out.field, end)
		var run := Running.new()
		var margin := AI.run_margin(difficulty, rng)
		var t := 0.0
		while t < at:
			run.think(t, at, margin)
			run.step(1.0 / 30.0)
			t += 1.0 / 30.0
		run.arrive(end)
		Rules.finish(out, run)
	state.apply(out)

## Returns the finished MatchState. names[0] bats first if first == 0.
static func play_match(names: Array, overs: int, first: int, difficulty: int, rng: RandomNumberGenerator) -> RefCounted:
	var state := MatchState.new()
	state.names = names
	state.overs = overs
	state.batting_first = first
	var guard := 0
	while not state.complete and guard < 2000:
		guard += 1
		play_ball(state, difficulty, rng)
	return state
