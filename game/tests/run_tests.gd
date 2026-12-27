extends SceneTree
const Physics = preload("res://scripts/core/physics.gd")
const Delivery = preload("res://scripts/core/delivery.gd")
const Batting = preload("res://scripts/core/batting.gd")
const Fielding = preload("res://scripts/core/fielding.gd")
const Rules = preload("res://scripts/core/rules.gd")
const MatchState = preload("res://scripts/core/match_state.gd")
const AI = preload("res://scripts/core/ai.gd")
const Running = preload("res://scripts/core/running.gd")

var fails := 0
var passes := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passes += 1
	else:
		fails += 1
		printerr("FAIL: " + what)

func ball(runs := 0, wicket := "", legal := true, extras := 0, boundary := 0) -> Dictionary:
	return {"runs": runs, "wicket": wicket, "legal": legal, "extras": extras, "boundary": boundary}

## A whole ball the way the match plays it, including the running.
func full_ball(dl: Dictionary, s: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var o := Rules.play(dl, s.style, s.aim, s.press, 1.0, 0.85, Fielding.make_field(dl.bowler >= 2), rng)
	if o.shot.hit and o.field.kind == "field":
		var run := Running.new()
		var end := Fielding.nearest_end(o.field)
		var at := Fielding.throw_arrival(o.field, end)
		var margin := AI.run_margin(1, rng)
		var t := 0.0
		while t < at:
			run.think(t, at, margin)
			run.step(1.0 / 60.0)
			t += 1.0 / 60.0
		run.arrive(end)
		Rules.finish(o, run)
	return o

func stage_two(rng: RandomNumberGenerator) -> void:
	# Running: safe run, run-out of each batter, turning back.
	var r := Running.new()
	r.call_run()
	r.step(3.0)
	r.arrive(1)
	check(r.done == 1 and r.out_who == "", "completed run is safe")
	r = Running.new()
	r.call_run()
	r.step(1.5)
	r.arrive(1)
	check(r.out_who == "striker" and r.done == 0, "striker run out at bowler's end")
	r = Running.new()
	r.call_run()
	r.step(1.5)
	r.arrive(-1)
	check(r.out_who == "non_striker", "non-striker run out at keeper's end")
	r = Running.new()
	r.call_run()
	r.call_run()
	r.step(3.0)
	r.step(1.0)
	r.arrive(-1)
	check(r.done == 1 and r.out_who == "striker", "second run: striker returns to keeper's end")
	r = Running.new()
	r.call_run()
	r.step(0.9)
	r.turn_back()
	r.step(1.0)
	r.arrive(1)
	check(r.done == 0 and r.out_who == "" and not r.active, "turning back in time is safe")
	# Strike rotation.
	var m := MatchState.new()
	m.overs = 5
	m.apply(ball(1))
	check(m.current().striker == 1 and m.current().bats[0].r == 1, "single rotates strike")
	m.apply(ball(4, "", true, 0, 4))
	check(m.current().striker == 1 and m.current().bats[1].r == 4, "boundary keeps strike")
	for i in 4:
		m.apply(ball(0))
	check(m.current().striker == 0, "strike swaps at end of over")
	var out := ball(1, "Run out")
	out.out_who = "non_striker"
	out.out_end = -1
	m.apply(out)
	check(m.current().striker == 2 and m.current().non_striker == 0 and m.current().bats[1].out == "Run out",
		"new batter takes the end of the run-out: %d %d" % [m.current().striker, m.current().non_striker])
	m.apply(ball(0, "Bowled"))
	check(m.current().striker == 3, "new batter takes strike")
	# Left-handers mirror the off side and the wide lines.
	var d := Delivery.create(0, "Stock", Delivery.default_aim("Stock", -1), 0.0, rng, -1)
	var left := Batting.resolve(d, "drive", 70.0, d.arrive - Batting.SWING_LEAD, 1.0, rng)
	check(left.vel.x > 10.0, "left-hander's off side is +X")
	var f := Fielding.make_field(false, "Balanced", -1)
	check(f[3].x > 0.0, "field mirrors for left-hander")
	# Over and round the wicket change the release point and still hit the target.
	for around in [false, true]:
		var aim := Delivery.default_aim("Stock")
		var dl := Delivery.create(1, "Stock", aim, 0.0, rng, 1, around)
		var p: Vector3 = dl.points[dl.bounce]
		check((dl.release.x > 0.0) == around and Vector2(p.x, p.z).distance_to(aim) < 0.45, "around=%s" % around)
	for name in Fielding.PRESETS:
		var spots := Fielding.make_field(false, name)
		check(spots.size() == 11, name + " has 11")
		for v in spots:
			check(v.length() < Physics.BOUNDARY, "%s inside the rope %s" % [name, v])

func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# Deliveries land where aimed (perfect release), for every bowler and variation.
	for b in 4:
		for v in Delivery.VARIATIONS[b]:
			var aim := Delivery.default_aim(v)
			var d := Delivery.create(b, v, aim, 0.0, rng)
			check(d.arrive > 0.3 and d.arrive < 1.4, "%s %s arrival %.2f" % [Delivery.BOWLERS[b], v, d.arrive])
			if v != "Full Toss":
				var p: Vector3 = d.points[d.bounce]
				check(Vector2(p.x, p.z).distance_to(aim) < 0.45, "%s %s landed %s wanted %s" % [Delivery.BOWLERS[b], v, p, aim])
			check(d.contact.y >= 0.0 and d.contact.y < 2.6, "%s %s height %.2f" % [Delivery.BOWLERS[b], v, d.contact.y])
	# Timing: a well-timed drive connects, a very early one misses.
	var d := Delivery.create(0, "Stock", Delivery.default_aim("Stock"), 0.0, rng)
	var good := Batting.resolve(d, "drive", 0.0, d.arrive - Batting.SWING_LEAD, 1.0, rng)
	check(good.hit and good.timing == "Perfect" and good.vel.z > 20.0, "perfect drive goes straight and hard")
	check(not Batting.resolve(d, "drive", 0.0, 0.0, 1.0, rng).hit, "very early swing misses")
	# Off side is -X.
	var off := Batting.resolve(d, "drive", 70.0, d.arrive - Batting.SWING_LEAD, 1.0, rng)
	check(off.vel.x < -10.0, "positive aim goes to the off side")
	# Boundaries.
	var none: Array[Vector2] = [Vector2(60, -20)]
	check(Fielding.resolve(Vector3(0, 1, -8), Vector3(0, 28, 33), none, 1.0, rng).kind == "six", "big hit is six")
	check(Fielding.resolve(Vector3(0, 0.6, -8), Vector3(8, 0, 34), none, 1.0, rng).kind == "four", "ground shot is four")
	# Catch straight to a fielder.
	var man: Array[Vector2] = [Vector2(0, 30)]
	check(Fielding.resolve(Vector3(0, 1, -8), Vector3(0, 16, 20), man, 1.0, rng).kind == "caught", "skied ball is caught")
	# Missed straight ball is bowled; wide ball scores an extra and is not legal.
	var field := Fielding.make_field(false)
	var straight := Delivery.create(0, "Yorker", Vector2(0, -8.6), 0.0, rng)
	straight.stumps = Vector3(0, 0.3, -10.06)
	check(Rules.play(straight, "", 0, -1, 1, 1, field, rng).wicket == "Bowled", "bowled")
	var wide := Delivery.create(0, "Stock", Vector2(-1.8, -4), 0.0, rng)
	var w := Rules.play(wide, "", 0, -1, 1, 1, field, rng)
	check(w.extras == 1 and not w.legal, "wide")
	# Scoring, overs, innings change, target and results.
	var m := MatchState.new()
	m.overs = 1
	m.names = ["A", "B"]
	m.apply(ball(0, "", false, 1))
	check(m.current().balls == 0 and m.current().runs == 1, "wide adds a run, not a ball")
	for i in 6:
		m.apply(ball(1))
	check(m.innings == 1 and m.target() == 8, "innings ends after the over")
	m.apply(ball(6, "", true, 0, 6))
	m.apply(ball(4, "", true, 0, 4))
	check(m.complete and m.result() == "B won by 10 wickets", "chase: " + m.result())
	m = MatchState.new()
	m.overs = 5
	m.names = ["A", "B"]
	for i in 10:
		m.apply(ball(0, "Bowled"))
	check(m.innings == 1, "all out ends innings")
	for i in 10:
		m.apply(ball(0, "Caught"))
	check(m.complete and m.result() == "Match tied", "tie")
	check(MatchState.overs_text(13) == "2.1", "overs text")
	# 40 complete AI matches must finish with consistent totals.
	for n in 40:
		var g := MatchState.new()
		g.overs = 2
		var guard := 0
		while not g.complete and guard < 200:
			guard += 1
			var dl := AI.bowl(rng.randi() % 4, n % 3, rng)
			var s := AI.bat(dl, n % 3, false, rng)
			g.apply(full_ball(dl, s, rng))
		check(g.complete, "match %d finishes" % n)
		for inn in g.scores:
			var total := 0
			for b in inn.bats:
				total += b.r
			check(total + inn.extras == inn.runs, "batters' runs add up")
		check(g.scores[0].balls <= 12 and g.scores[1].balls <= 12, "over limit")
	stage_two(rng)
	# Balance report over many balls.
	var tally := {}
	for i in 1200:
		var dl := AI.bowl(i % 4, 1, rng)
		var s := AI.bat(dl, 1, false, rng)
		var o := full_ball(dl, s, rng)
		var k: String = o.wicket if o.wicket != "" else o.text
		tally[k] = tally.get(k, 0) + 1
	print("Outcomes of 1200 AI balls: ", tally)
	print("%d passed, %d failed" % [passes, fails])
	quit(1 if fails else 0)
