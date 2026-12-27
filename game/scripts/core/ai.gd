extends RefCounted
const Delivery = preload("res://scripts/core/delivery.gd")
const Batting = preload("res://scripts/core/batting.gd")

const LEVELS := ["Easy", "Medium", "Hard"]

static func bowl(bowler: int, difficulty: int, rng: RandomNumberGenerator) -> Dictionary:
	var vars: Array = Delivery.VARIATIONS[bowler]
	var v: String = vars[0] if rng.randf() < 0.45 else vars[rng.randi() % vars.size()]
	var aim := Delivery.default_aim(v) + Vector2(rng.randf_range(-0.2, 0.25), rng.randf_range(-0.8, 0.8))
	var error: float = [0.45, 0.28, 0.15][difficulty] * rng.randf()
	return Delivery.create(bowler, v, aim, error, rng)

static func bat(delivery: Dictionary, difficulty: int, chasing_hard: bool, rng: RandomNumberGenerator) -> Dictionary:
	var c: Vector3 = delivery.contact
	var threatening: bool = absf(delivery.stumps.x) < 0.25 and delivery.stumps.y < 0.9
	if not threatening and absf(c.x) > 0.7 and rng.randf() < 0.55:
		return {"style": "", "aim": 0.0, "press": -1.0}
	var style := "drive"
	var roll := rng.randf()
	if roll < (0.35 if chasing_hard else 0.14):
		style = "loft"
	elif roll > (0.95 if chasing_hard else 0.75):
		style = "defend"
	elif delivery.bowler >= 2 and delivery.length < 6.0 and roll > 0.6:
		style = "sweep"
	var aim := clampf(-c.x * 70.0 + rng.randf_range(-70.0, 70.0), -150.0, 150.0)
	if style == "sweep":
		aim = -rng.randf_range(60.0, 110.0)
	var spread: float = [0.11, 0.075, 0.05][difficulty]
	return {"style": style, "aim": aim, "press": delivery.arrive - Batting.SWING_LEAD + rng.randfn(0.0, spread)}
