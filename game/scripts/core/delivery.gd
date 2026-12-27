extends RefCounted
## Turns a bowling choice (bowler type, variation, aim point) into a ball path.
const Physics = preload("res://scripts/core/physics.gd")

const BOWLERS := ["Fast", "Medium", "Off Spin", "Leg Spin"]
const SPEED := [38.0, 32.0, 23.0, 22.0]
const VARIATIONS := [
	["Stock", "Outswing", "Inswing", "Yorker", "Bouncer", "Full Toss"],
	["Stock", "Outswing", "Inswing", "Cutter", "Yorker", "Bouncer"],
	["Off Break", "Arm Ball", "Flighted", "Quicker"],
	["Leg Break", "Googly", "Flighted", "Quicker"],
]
const RELEASE_Z := 8.6
const CONTACT_Z := -8.6
const STUMPS_Z := -Physics.HALF_PITCH
const OVER_X := -0.35    # release point for a right-arm bowler, over the wicket
const ROUND_X := 0.9

## Default pitching point (x, z) for a variation. Length is measured from the striker's stumps.
static func default_aim(variation: String, hand := 1) -> Vector2:
	var length := 6.0
	match variation:
		"Yorker": length = 1.6
		"Bouncer": length = 10.5
		"Full Toss": length = -1.5
		"Flighted": length = 4.5
		"Quicker": length = 5.0
	return Vector2(-0.1 * hand, STUMPS_Z + length)

## error is 0 (perfect release) to 1 (worst). rng makes it repeatable.
static func create(bowler: int, variation: String, aim: Vector2, error: float, rng: RandomNumberGenerator, hand := 1, around := false) -> Dictionary:
	var speed: float = SPEED[bowler]
	var swing := 0.0
	var turn := 0.0
	match variation:
		"Outswing": swing = -2.2 * hand
		"Inswing": swing = 2.2 * hand
		"Cutter": turn = -1.1
		"Off Break": turn = 1.9
		"Leg Break": turn = -2.2
		"Googly": turn = 1.8
		"Flighted":
			speed *= 0.85
			turn = 2.3 if bowler == 2 else -2.6
		"Quicker": speed *= 1.2
		"Stock": turn = rng.randf_range(-0.35, 0.35)
	var target := aim + Vector2(rng.randfn(0.0, 0.45), rng.randfn(0.0, 1.6)) * error
	target.y = clampf(target.y, STUMPS_Z - 2.5, 3.0)
	var release := Vector3(ROUND_X if around else OVER_X, 2.15, RELEASE_Z)
	var vel := _solve(release, target, speed, swing)
	var sim := Physics.simulate(release, vel, swing, turn, 3.0, STUMPS_Z - 9.0)
	var pts: PackedVector3Array = sim.points
	var arrive := -1
	var at_stumps := -1
	for i in pts.size():
		if arrive < 0 and pts[i].z <= CONTACT_Z:
			arrive = i
		if pts[i].z <= STUMPS_Z:
			at_stumps = i
			break
	if arrive < 0:
		arrive = pts.size() - 1
	if at_stumps < 0:
		at_stumps = pts.size() - 1
	return {
		"points": pts, "bounce": sim.bounce, "arrive": arrive * Physics.STEP,
		"contact": pts[arrive], "stumps": pts[at_stumps], "bowler": bowler,
		"variation": variation, "release": release, "hand": hand, "kmh": int(speed * 3.6),
		"length": (pts[sim.bounce].z - STUMPS_Z) if sim.bounce >= 0 else -2.0,
	}

## Finds the release velocity that lands the ball on target (Newton steps on the simulation).
static func _solve(release: Vector3, target: Vector2, speed: float, swing: float) -> Vector3:
	var dist := release.z - target.y
	var t := dist / (speed * 0.92)
	var vel := Vector3((target.x - release.x) / t, (-release.y + 4.9 * t * t) / t, -speed)
	for i in 8:
		var a := _landing(release, vel, swing)
		var b := _landing(release, vel + Vector3(0, 1.0, 0), swing)
		var slope := b.z - a.z
		if absf(slope) > 0.01:
			vel.y += clampf((target.y - a.z) / slope, -4.0, 4.0)
		vel.x += (target.x - a.x) / t
	return vel

static func _landing(release: Vector3, vel: Vector3, swing: float) -> Vector3:
	var sim := Physics.simulate(release, vel, swing, 0.0, 3.0, -40.0)
	var i: int = sim.bounce
	return sim.points[i if i >= 0 else sim.points.size() - 1]
