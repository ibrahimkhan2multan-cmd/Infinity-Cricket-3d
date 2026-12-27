extends RefCounted
## Decides what happens to a struck ball: boundary, catch, or fielded with runs.
## The whole result is computed up front, so a LAN host can send it to the other phone.
const Physics = preload("res://scripts/core/physics.gd")

const SPEED := 6.0
const REACT := 0.35
const REACH := 1.4
const RUN_TIME := 3.0

## Positions are (x, z). Index 0 is the keeper, index 1 the bowler.
static func default_field(spin: bool) -> Array[Vector2]:
	var keeper_z := -11.4 if spin else -18.0
	return [Vector2(0.0, keeper_z), Vector2(0.6, 8.0),
		Vector2(-3.5, keeper_z - 0.5), Vector2(-21, -9), Vector2(-25, 9),
		Vector2(-19, 27), Vector2(19, 29), Vector2(27, 2),
		Vector2(22, -24), Vector2(-48, 30), Vector2(40, 42)]

static func resolve(from: Vector3, vel: Vector3, field: Array[Vector2], catch_skill: float, rng: RandomNumberGenerator) -> Dictionary:
	var sim := Physics.simulate(from, vel, 0.0, 0.0, 12.0, -INF, true)
	var pts: PackedVector3Array = sim.points
	var bounce: int = sim.bounce
	var last := pts[pts.size() - 1]
	var over_rope := Vector2(last.x, last.z).length() >= Physics.BOUNDARY
	var best := -1
	var best_i := pts.size() - 1
	for i in range(0, pts.size(), 3):
		if pts[i].y > 2.5:
			continue
		var t := i * Physics.STEP
		for f in field.size():
			# The bowler is still in the follow-through and needs longer to react.
			var react := REACT + (0.35 if f == 1 else 0.0)
			var reach := SPEED * maxf(t - react, 0.0) + REACH
			if field[f].distance_to(Vector2(pts[i].x, pts[i].z)) <= reach:
				best = f
				best_i = i
				break
		if best >= 0:
			break
	var res := {"points": pts, "fielder": best, "time": best_i * Physics.STEP, "runs": 0,
		"kind": "field", "dropped": false, "throw_time": 0.0}
	if best < 0 and over_rope:
		res.kind = "six" if bounce < 0 else "four"
		res.runs = 6 if bounce < 0 else 4
		return res
	if best < 0:
		# Ball came to rest: the closest fielder has to go and collect it.
		var spot := Vector2(last.x, last.z)
		var near := INF
		for f in field.size():
			if field[f].distance_to(spot) < near:
				near = field[f].distance_to(spot)
				res.fielder = f
		res.time = maxf(res.time, REACT + near / SPEED)
	var pick := Physics.at(pts, res.time)
	var airborne: bool = best >= 0 and (bounce < 0 or best_i < bounce) and pick.y > 0.25
	if airborne:
		var stretch := field[best].distance_to(Vector2(pick.x, pick.z)) / maxf(SPEED * (res.time - REACT) + REACH, 0.1)
		var chance := catch_skill * (1.0 if stretch < 0.7 else 0.7)
		if res.time < 0.6:
			chance *= 0.75
		if rng.randf() < chance:
			res.kind = "caught"
			return res
		res.dropped = true
		res.time += 0.8
	var dist := Vector2(pick.x, pick.z).distance_to(Vector2(0, -Physics.HALF_PITCH))
	res.throw_time = dist / 27.0 + 0.6
	# Batters only take runs they can finish before the throw arrives (no run-outs yet).
	var total: float = res.time + res.throw_time
	res.runs = clampi(int((total - 0.4) / RUN_TIME), 0, 3)
	return res
