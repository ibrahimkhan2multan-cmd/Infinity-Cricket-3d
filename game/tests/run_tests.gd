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
func full_ball(dl: Dictionary, s: Dictionary, rng: RandomNumberGenerator, free_hit := false) -> Dictionary:
	dl.noball = Rules.is_no_ball(dl, 0.2, rng)
	var o := Rules.play(dl, s.style, s.aim, s.press, 1.0, 0.85, Fielding.make_field(dl.bowler >= 2), rng, free_hit)
	if not o.field.is_empty() and o.field.kind == "field":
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

## A delivery built by hand so each law can be tested on its own.
func made(contact: Vector3, stumps: Vector3, bowler := 0, noball := false) -> Dictionary:
	var pts := PackedVector3Array()
	for i in 240:
		pts.append(Vector3(contact.x, contact.y, 8.6 - i * 0.25))
	pts[60] = Vector3(contact.x, 0.036, -5.0)
	return {"points": pts, "bounce": 60, "arrive": 0.6, "contact": contact, "stumps": stumps,
		"bowler": bowler, "hand": 1, "noball": noball, "length": 5.0}

## Plays one law many times and counts what happened.
func count(dl: Dictionary, style: String, press: float, free_hit := false) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var tally := {}
	var field := Fielding.make_field(dl.bowler >= 2)
	for i in 400:
		var o := Rules.play(dl, style, 0.0, press, 1.0, 0.9, field, rng, free_hit)
		for key in [o.wicket if o.wicket != "" else "not out", o.get("extra_kind", "")]:
			if key != "":
				tally[key] = tally.get(key, 0) + 1
		if o.wide:
			tally.wide = tally.get("wide", 0) + 1
	return tally

func stage_three(rng: RandomNumberGenerator) -> void:
	var straight := made(Vector3(0, 0.4, -8.6), Vector3(0, 0.4, -10.06))
	var t := count(straight, "", -1.0)
	check(t.get("LBW", 0) > 50 and t.get("Bowled", 0) > 150, "straight low ball left alone: LBW or bowled %s" % t)
	for free in [true, false]:
		var protected := straight.duplicate()
		protected.noball = not free
		t = count(protected, "", -1.0, free)
		check(t.get("not out", 0) == 400, "no-ball/free hit cannot bowl or LBW %s" % t)
	var leg := made(Vector3(0, 0.4, -8.6), Vector3(0, 0.4, -10.06))
	leg.points[60] = Vector3(0.4, 0.036, -5.0)
	check(count(leg, "", -1.0).get("LBW", 0) == 0, "pitched outside leg is never LBW")
	var outside := made(Vector3(-0.25, 0.4, -8.6), Vector3(-0.05, 0.4, -10.06))
	check(count(outside, "", -1.0).get("LBW", 0) > 0, "no shot outside off can be LBW")
	check(count(outside, "defend", 0.0).get("LBW", 0) == 0, "shot offered outside off is not LBW")
	var high := made(Vector3(0, 1.2, -8.6), Vector3(0, 1.3, -10.06))
	t = count(high, "", -1.0)
	check(t.get("LBW", 0) == 0 and t.get("Bowled", 0) == 0, "over the stumps")
	var spin := made(Vector3(-0.4, 0.5, -8.6), Vector3(-0.45, 0.5, -10.06), 2)
	check(count(spin, "loft", 0.0).get("Stumped", 0) > 100, "charging a spinner can be stumped")
	spin.noball = true
	check(count(spin, "loft", 0.0).get("Stumped", 0) == 0, "no stumping off a no-ball")
	var wide := made(Vector3(0.9, 0.6, -8.6), Vector3(1.0, 0.6, -10.06))
	check(count(wide, "", -1.0).get("wide", 0) == 400, "down leg is wide")
	var down := made(Vector3(0.6, 0.9, -8.6), Vector3(0.7, 0.9, -10.06))
	check(count(down, "", -1.0).get("bye", 0) > 20, "keeper sometimes lets byes through")
	check(count(made(Vector3(0.1, 0.4, -8.6), Vector3(0.4, 0.4, -10.06)), "drive", 0.0).get("legbye", 0) > 30, "leg byes off the pad")
	# A catch cannot happen on a free hit.
	var lofted := Delivery.create(0, "Stock", Delivery.default_aim("Stock"), 0.0, rng)
	var caught := 0
	for i in 200:
		if Rules.play(lofted, "loft", 0.0, lofted.arrive - 0.12, 1.0, 1.0, Fielding.make_field(false), rng, true).wicket != "":
			caught += 1
	check(caught == 0, "no catches on a free hit")
	# Free hit lasts through a wide and is used by a fair ball.
	var m := MatchState.new()
	m.ensure_bowler(rng)
	var nb := ball(2, "", false, 1)
	nb.noball = true
	m.apply(nb)
	check(m.current().free_hit and m.current().runs == 3 and m.current().balls == 0, "no-ball: one extra plus runs, free hit")
	check(m.current().bats[0].b == 1 and m.current().bats[0].r == 2, "no-ball counts as faced")
	m.apply(ball(0, "", false, 1))
	check(m.current().free_hit and m.current().bats[0].b == 1, "wide keeps free hit")
	m.apply(ball(0))
	check(not m.current().free_hit, "fair ball ends free hit")
	var lb := ball(0, "", true, 1)
	lb.legbyes = 1
	lb.ran = 1
	var before: int = m.current().striker
	var conceded: int = m.current().over_runs
	m.apply(lb)
	check(m.current().striker != before and m.current().over_runs == conceded and m.current().legbyes == 1, "leg bye rotates strike, not the bowler's run")
	# Maiden.
	m = MatchState.new()
	m.overs = 5
	m.ensure_bowler(rng)
	var who: int = m.current().bowler
	for i in 6:
		m.apply(ball(0))
	check(m.current().bowlers[who].maidens == 1 and m.current().bowler == -1, "maiden over")
	# Super over results, including a repeat when tied again.
	m = MatchState.new()
	m.overs = 1
	m.names = ["A", "B"]
	for i in 12:
		m.apply(ball(1))
	check(m.super_over == 1 and m.batting_first == 1, "side batting second starts the super over")
	for i in 12:
		m.apply(ball(1))
	check(m.super_over == 2 and not m.complete, "tied super over repeats")
	for i in 6:
		m.apply(ball(1))
	m.apply(ball(6, "", true, 0, 6))
	m.apply(ball(4, "", true, 0, 4))
	check(m.complete and m.result().ends_with("won the Super Over"), m.result())
	m = MatchState.new()
	m.overs = 1
	m.super_over_rule = false
	for i in 12:
		m.apply(ball(0))
	check(m.complete and m.result() == "Match tied", "ties stand when the rule is off")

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
	check(not m.complete and m.super_over == 1 and m.overs == 1 and m.max_wickets == 2, "tie goes to a super over")
	check(MatchState.overs_text(13) == "2.1", "overs text")
	# Complete AI matches: bowler limits, batting totals and results must all agree.
	for n in 40:
		var g := MatchState.new()
		g.overs = [2, 5, 10, 20][n % 4]
		var guard := 0
		var bowled: Array[int] = []
		var super_seen := 0
		while not g.complete and guard < 800:
			guard += 1
			g.ensure_bowler(rng)
			var st := g.current()
			var dl := AI.bowl(MatchState.BOWLERS[st.bowler], n % 3, rng)
			var s := AI.bat(dl, n % 3, false, rng)
			g.apply(full_ball(dl, s, rng, st.free_hit))
		check(g.complete, "match %d finishes" % n)
		var innings_list := g.scores.duplicate()
		for h in g.history:
			innings_list.append_array(h.scores)
		for inn in innings_list:
			var total := 0
			for b in inn.bats:
				total += b.r
			check(total + inn.extras == inn.runs, "batters' runs add up %d+%d=%d" % [total, inn.extras, inn.runs])
			var balls := 0
			var conceded := 0
			for i in inn.bowlers:
				balls += inn.bowlers[i].balls
				conceded += inn.bowlers[i].runs
			check(balls == inn.balls, "bowlers' balls add up")
			check(conceded == inn.runs - inn.byes - inn.legbyes, "bowlers' runs add up")
	# Bowler selection never runs out of legal choices, whatever the user picks.
	for overs in range(1, 51):
		for trial in 20:
			var g := MatchState.new()
			g.overs = overs
			var last := -1
			var ok := true
			for over in overs:
				var list := g.eligible()
				if list.is_empty() or last in list:
					ok = false
					break
				g.set_bowler(list[rng.randi() % list.size()])
				last = g.current().bowler
				for i in 6:
					g.apply(ball(0))
				if g.complete or g.innings == 1:
					break
			for i in g.scores[0].bowlers:
				ok = ok and g.scores[0].bowlers[i].balls <= ceili(overs / 5.0) * 6
			check(ok, "bowler rotation for %d overs" % overs)
	stage_two(rng)
	stage_three(rng)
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
