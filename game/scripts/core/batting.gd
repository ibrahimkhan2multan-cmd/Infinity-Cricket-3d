extends RefCounted
## Resolves one swing. aim is degrees from straight down the ground; positive = off side.
const Physics = preload("res://scripts/core/physics.gd")

const SWING_LEAD := 0.12  # seconds between the tap and the bat meeting the ball
const LATE_LIMIT := 0.17

static func shot_name(style: String, aim: float, height: float, length: float) -> String:
	if style == "defend":
		return "Defensive shot"
	if style == "sweep":
		return "Reverse sweep" if aim > 0.0 else "Sweep"
	var prefix := "Lofted " if style == "loft" else ""
	var base := "straight drive"
	if absf(aim) > 135.0:
		base = "glance" if aim < 0.0 else "late cut"
	elif height > 1.35 and aim < -30.0:
		base = "hook"
	elif (height > 0.8 or length > 7.5) and aim < -30.0:
		base = "pull"
	elif (height > 0.8 or length > 7.5) and aim > 50.0:
		base = "cut"
	elif aim > 25.0:
		base = "cover drive"
	elif aim < -25.0:
		base = "on drive"
	return (prefix + base).capitalize() if prefix == "" else prefix + base

## hand is 1 for a right-hander, -1 for a left-hander (off side mirrors).
## press is seconds since release, or -1 for no shot. skill > 1 widens the timing window.
static func resolve(delivery: Dictionary, style: String, aim: float, press: float, skill: float, rng: RandomNumberGenerator) -> Dictionary:
	var contact: Vector3 = delivery.contact
	var out := {"hit": false, "edge": false, "name": "Left alone", "timing": "", "vel": Vector3.ZERO, "from": contact}
	if style == "" or press < 0.0:
		return out
	out.name = shot_name(style, aim, contact.y, delivery.length)
	var err: float = press + SWING_LEAD - delivery.arrive
	var e := absf(err) / skill
	out.timing = "Perfect" if e < 0.035 else ("Good" if e < 0.08 else ("Early" if err < 0.0 else "Late"))
	if absf(contact.x) > 1.25 or contact.y > 2.3 or e > LATE_LIMIT:
		out.timing = "Missed (%s)" % ("early" if err < 0.0 else "late")
		return out
	# Sweeping a fast or rising ball, and defending a wide one, are risky.
	var risk := 0.0
	if style == "sweep" and (contact.y > 0.8 or delivery.bowler < 2):
		risk += 0.35
	if style == "loft":
		risk += 0.06
	if absf(contact.x) > 0.75:
		risk += 0.15
	if e > 0.08:
		risk += (e - 0.08) * 6.0
	if rng.randf() < risk:
		if rng.randf() < 0.4:
			out.timing = "Beaten"
			return out
		out.edge = true
		out.timing = "Edged"
	var quality := clampf(1.0 - maxf(e - 0.02, 0.0) / LATE_LIMIT, 0.15, 1.0)
	var angle := aim + clampf(err * 260.0, -45.0, 45.0) + rng.randf_range(-6.0, 6.0)
	var speed := 0.0
	var lift := 0.0
	match style:
		"defend":
			speed = 4.0 + 3.0 * (1.0 - quality)
			lift = -8.0
		"drive":
			speed = lerpf(11.0, 33.0, quality)
			lift = rng.randf_range(0.0, 7.0)
		"loft":
			speed = lerpf(16.0, 33.5, quality)
			lift = rng.randf_range(30.0, 42.0) + (1.0 - quality) * 18.0
		"sweep":
			speed = lerpf(10.0, 27.0, quality)
			lift = rng.randf_range(2.0, 14.0)
	if out.edge:
		angle = rng.randf_range(140.0, 172.0) * (1.0 if rng.randf() < 0.75 else -1.0)
		speed = rng.randf_range(13.0, 22.0)
		lift = rng.randf_range(-4.0, 22.0)
	var a := deg_to_rad(angle)
	var l := deg_to_rad(lift)
	out.hit = true
	out.vel = Vector3(-sin(a) * cos(l) * delivery.get("hand", 1), sin(l), cos(a) * cos(l)) * speed
	return out
