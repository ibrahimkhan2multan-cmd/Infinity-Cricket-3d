extends RefCounted
## The laws: turns a delivery plus swing into a scoring outcome.
const Physics = preload("res://scripts/core/physics.gd")
const Batting = preload("res://scripts/core/batting.gd")
const Fielding = preload("res://scripts/core/fielding.gd")
const Delivery = preload("res://scripts/core/delivery.gd")

const WIDE_OFF := -0.95
const WIDE_LEG := 0.65
const WIDE_HEIGHT := 2.0
const STUMP_HALF := 0.15
const STUMP_HEIGHT := 0.75
const PITCHED_LEG := 0.14   # pitching further to leg than this cannot be LBW
const IMPACT_LINE := 0.16
const WAIST := 1.05         # a full toss above this is a no-ball

## Front-foot chance from the release, or a waist-high full toss.
static func is_no_ball(delivery: Dictionary, error: float, rng: RandomNumberGenerator) -> bool:
	var full_toss: bool = delivery.bounce < 0 or delivery.points[delivery.bounce].z < Delivery.CONTACT_Z
	if full_toss and delivery.contact.y > WAIST:
		return true
	return rng.randf() < 0.012 + maxf(error - 0.35, 0.0) * 0.3

static func play(delivery: Dictionary, style: String, aim: float, press: float, skill: float, catch_skill: float, field: Array[Vector2], rng: RandomNumberGenerator, free_hit := false) -> Dictionary:
	var shot := Batting.resolve(delivery, style, aim, press, skill, rng)
	var noball: bool = delivery.get("noball", false)
	var safe := noball or free_hit   # only a run-out can dismiss the batter
	var out := {"runs": 0, "extras": 1 if noball else 0, "wicket": "", "legal": not noball, "noball": noball,
		"wide": false, "byes": 0, "legbyes": 0, "ran": 0, "boundary": 0, "text": "", "shot": shot,
		"field": {}, "free_hit": free_hit, "broken": false}
	if shot.hit:
		var f := Fielding.resolve(shot.from, shot.vel, field, -1.0 if safe else catch_skill, rng)
		out.field = f
		if f.kind == "caught":
			out.wicket = "Caught"
			out.text = "CAUGHT!"
		elif f.kind == "four" or f.kind == "six":
			out.runs = f.runs
			out.boundary = f.runs
			out.text = "FOUR!" if f.runs == 4 else "SIX!"
		return out   # a fielded ball is scored once the running is over, see finish()

	var hand: int = delivery.get("hand", 1)
	var c: Vector3 = delivery.contact
	var x := c.x * hand          # positive is the leg side
	var s: Vector3 = delivery.stumps
	var on_stumps := absf(s.x) <= STUMP_HALF and s.y <= STUMP_HEIGHT
	var offered: bool = style != "" and press >= 0.0

	# Pads: the batter's legs can get in the way of a low ball.
	if x > -0.3 and x < 0.45 and c.y < 0.75 and rng.randf() < (0.45 if offered else 0.3):
		out.broken = false
		var pitched_leg := false
		if delivery.bounce >= 0:
			var pitch: Vector3 = delivery.points[delivery.bounce]
			pitched_leg = pitch.z > Delivery.CONTACT_Z and pitch.x * hand > PITCHED_LEG
		# Outside off stump only counts when no shot was offered.
		var in_line := absf(c.x) <= IMPACT_LINE or (not offered and x < 0.0)
		if not safe and on_stumps and not pitched_leg and in_line:
			out.wicket = "LBW"
			out.text = "LBW!"
			return out
		out.pad = true
		if offered and rng.randf() < 0.6:
			var angle := deg_to_rad(rng.randf_range(100.0, 165.0))
			var vel := Vector3(sin(angle) * hand, 0.05, cos(angle)) * rng.randf_range(5.0, 13.0)
			return _loose(out, "legbye", c, vel, field, rng)
		out.text = "Hit on the pad"
		return out

	if on_stumps:
		out.broken = true
		if safe:
			out.text = "Bowled, but it's a " + ("no-ball" if noball else "free hit")
		else:
			out.wicket = "Bowled"
			out.text = "BOWLED!"
		return out

	if not noball and (x < WIDE_OFF or x > WIDE_LEG or c.y > WIDE_HEIGHT):
		out.wide = true
		out.legal = false
		out.extras = 1
		out.text = "Wide"

	# Charging at a spinner and missing leaves the batter out of the crease.
	var early: bool = offered and press + Batting.SWING_LEAD < delivery.arrive
	if not safe and early and delivery.bowler >= 2 and (style == "drive" or style == "loft") and rng.randf() < 0.5:
		out.wicket = "Stumped"
		out.broken = true
		out.text = "STUMPED!"
		return out
	if out.wide:
		return out

	# The keeper can miss the ball, mostly down the sides or against spin.
	var fumble := 0.025 + (0.12 if absf(x) > 0.55 else 0.0) + (0.04 if delivery.bowler >= 2 else 0.0)
	if rng.randf() < fumble:
		var i: int = clampi(int(delivery.arrive / Physics.STEP), 1, delivery.points.size() - 2)
		var vel: Vector3 = (delivery.points[i + 1] - delivery.points[i - 1]) / (2.0 * Physics.STEP) * 0.55
		vel.x += rng.randf_range(-6.0, 6.0)
		return _loose(out, "bye", c, vel, field, rng)
	out.text = "No ball" if noball else "Dot ball"
	return out

## Byes and leg byes: a ball the bat never touched, with the keeper out of the chase.
static func _loose(out: Dictionary, kind: String, from: Vector3, vel: Vector3, field: Array[Vector2], rng: RandomNumberGenerator) -> Dictionary:
	var others := field.duplicate()
	others[0] = Vector2(900, 900)
	var f := Fielding.resolve(from, vel, others, -1.0, rng)
	out.field = f
	out.extra_kind = kind
	if f.kind == "four" or f.kind == "six":
		f.kind = "four"
		f.runs = 4
		out["byes" if kind == "bye" else "legbyes"] = 4
		out.extras += 4
		out.text = "4 byes" if kind == "bye" else "4 leg byes"
	return out

## Completes the outcome of a fielded ball after the batters have run.
static func finish(out: Dictionary, running: RefCounted) -> void:
	var n: int = running.done
	out.ran = n
	var kind: String = out.get("extra_kind", "")
	if kind == "":
		out.runs = n
		out.text = "Dot ball" if n == 0 else "%d run%s" % [n, "" if n == 1 else "s"]
		if out.field.dropped:
			out.text = "Dropped! " + out.text
	else:
		var word := "bye" if kind == "bye" else "leg bye"
		out["byes" if kind == "bye" else "legbyes"] = n
		out.extras += n
		out.text = "Dot ball" if n == 0 else "%d %s%s" % [n, word, "" if n == 1 else "s"]
	if running.out_who != "":
		out.wicket = "Run out"
		out.out_who = running.out_who
		out.out_end = running.out_end
		out.text = "RUN OUT!" if n == 0 else "RUN OUT! +%d" % n
	if out.noball:
		out.text = "No ball, " + out.text
