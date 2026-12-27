extends RefCounted
## Deterministic ball flight. Metres and seconds. The pitch runs along Z:
## striker's stumps at -HALF_PITCH, bowler's at +HALF_PITCH. Off side (RHB) is -X.
const STEP := 1.0 / 120.0
const GRAVITY := 9.81
const DRAG := 0.0045
const BALL_R := 0.036
const HALF_PITCH := 10.06
const BOUNDARY := 65.0

## swing: sideways acceleration before the first bounce. turn: sideways speed added by that bounce.
## Returns {points: PackedVector3Array (one per STEP), bounce: int index or -1}.
static func simulate(pos: Vector3, vel: Vector3, swing := 0.0, turn := 0.0, max_time := 8.0, stop_z := -INF, stop_at_boundary := false) -> Dictionary:
	var pts := PackedVector3Array([pos])
	var bounce := -1
	for i in int(max_time / STEP):
		var acc := Vector3(0, -GRAVITY, 0) - vel * vel.length() * DRAG
		if bounce < 0:
			acc.x += swing
		vel += acc * STEP
		pos += vel * STEP
		if pos.y <= BALL_R:
			pos.y = BALL_R
			if vel.y < -1.2:
				vel.y = -vel.y * 0.55
				vel.x *= 0.86
				vel.z *= 0.86
				if bounce < 0:
					bounce = pts.size()
					vel.x += turn
			else:
				vel.y = 0.0
				if bounce < 0:
					bounce = pts.size()
				var flat := Vector2(vel.x, vel.z)
				var slower := maxf(flat.length() - 4.5 * STEP, 0.0)
				flat = flat.normalized() * slower
				vel.x = flat.x
				vel.z = flat.y
		pts.append(pos)
		if pos.z < stop_z:
			break
		if stop_at_boundary and Vector2(pos.x, pos.z).length() >= BOUNDARY:
			break
		if pos.y <= BALL_R and Vector2(vel.x, vel.z).length() < 0.05 and vel.y == 0.0:
			break
	return {"points": pts, "bounce": bounce}

static func at(points: PackedVector3Array, t: float) -> Vector3:
	var f := clampf(t / STEP, 0.0, points.size() - 1.0)
	var i := int(f)
	return points[i].lerp(points[mini(i + 1, points.size() - 1)], f - i)
