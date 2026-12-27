extends RefCounted
## Turns a delivery plus swing into a scoring outcome.
const Physics = preload("res://scripts/core/physics.gd")
const Batting = preload("res://scripts/core/batting.gd")
const Fielding = preload("res://scripts/core/fielding.gd")

const WIDE_OFF := -0.95
const WIDE_LEG := 0.65

static func play(delivery: Dictionary, style: String, aim: float, press: float, skill: float, catch_skill: float, field: Array[Vector2], rng: RandomNumberGenerator) -> Dictionary:
	var shot := Batting.resolve(delivery, style, aim, press, skill, rng)
	var out := {"runs": 0, "extras": 0, "wicket": "", "legal": true, "boundary": 0,
		"text": "", "shot": shot, "field": {}}
	if shot.hit:
		var f := Fielding.resolve(shot.from, shot.vel, field, catch_skill, rng)
		out.field = f
		if f.kind == "caught":
			out.wicket = "Caught"
			out.text = "CAUGHT!"
		elif f.kind == "four" or f.kind == "six":
			out.runs = f.runs
			out.boundary = f.runs
			out.text = "FOUR!" if f.runs == 4 else "SIX!"
		return out   # a fielded ball is scored once the running is over, see finish()
	var s: Vector3 = delivery.stumps
	if absf(s.x) <= 0.15 and s.y <= 0.75:
		out.wicket = "Bowled"
		out.text = "BOWLED!"
		return out
	var c: Vector3 = delivery.contact
	var x: float = c.x * delivery.get("hand", 1)
	if x < WIDE_OFF or x > WIDE_LEG or c.y > 2.0:
		out.legal = false
		out.extras = 1
		out.text = "Wide"
		return out
	out.text = "Dot ball"
	return out

## Completes the outcome of a fielded ball after the batters have run.
static func finish(out: Dictionary, running: RefCounted) -> void:
	out.runs = running.done
	out.text = "Dot ball" if out.runs == 0 else "%d run%s" % [out.runs, "" if out.runs == 1 else "s"]
	if out.field.dropped:
		out.text = "Dropped! " + out.text
	if running.out_who != "":
		out.wicket = "Run out"
		out.out_who = running.out_who
		out.out_end = running.out_end
		out.text = "RUN OUT!" if out.runs == 0 else "RUN OUT! +%d" % out.runs
