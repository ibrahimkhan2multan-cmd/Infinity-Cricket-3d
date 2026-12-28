extends RefCounted
## League and World Cup: fixtures, points table, net run rate and knockouts.
## Everything is plain data so it can be saved as it is.
const Sim = preload("res://scripts/core/sim.gd")

## kind is "league" (six teams, one group) or "worldcup" (eight teams, two groups).
static func create(kind: String, user_team: int, overs: int, difficulty: int, rng: RandomNumberGenerator) -> Dictionary:
	var size := 6 if kind == "league" else 8
	var pool := range(8).filter(func(i): return i != user_team)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: int = pool[i]
		pool[i] = pool[j]
		pool[j] = t
	var teams := [user_team] + pool.slice(0, size - 1)
	var groups := [teams] if kind == "league" else [teams.slice(0, 4), teams.slice(4, 8)]
	var t := {"kind": kind, "user": user_team, "overs": overs, "difficulty": difficulty, "stage": "group",
		"groups": groups, "fixtures": [], "table": {}, "champion": -1}
	for g in groups:
		for i in g.size():
			t.table[g[i]] = {"p": 0, "w": 0, "l": 0, "t": 0, "pts": 0, "for": 0, "for_balls": 0, "against": 0, "against_balls": 0}
			for j in range(i + 1, g.size()):
				t.fixtures.append({"a": g[i], "b": g[j], "stage": "group", "winner": -2, "text": ""})
	# Mix the order so the player is not handed all their games at once.
	for i in range(t.fixtures.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var f: Dictionary = t.fixtures[i]
		t.fixtures[i] = t.fixtures[j]
		t.fixtures[j] = f
	return t

## The player's next fixture, or -1 if they have none left.
static func next_user_fixture(t: Dictionary) -> int:
	for i in t.fixtures.size():
		var f: Dictionary = t.fixtures[i]
		if f.winner == -2 and (f.a == t.user or f.b == t.user):
			return i
	return -1

static func net_run_rate(row: Dictionary) -> float:
	var scored: float = row["for"] * 6.0 / maxi(row.for_balls, 1)
	var given: float = row.against * 6.0 / maxi(row.against_balls, 1)
	return scored - given

static func standings(t: Dictionary, group: int) -> Array:
	var list: Array = t.groups[group].duplicate()
	list.sort_custom(func(x, y):
		var a: Dictionary = t.table[x]
		var b: Dictionary = t.table[y]
		if a.pts != b.pts:
			return a.pts > b.pts
		if not is_equal_approx(net_run_rate(a), net_run_rate(b)):
			return net_run_rate(a) > net_run_rate(b)
		return x < y)
	return list

## Stores a finished match. state.names[0] must be team a of the fixture.
static func record(t: Dictionary, index: int, state: RefCounted) -> void:
	var f: Dictionary = t.fixtures[index]
	if f.winner != -2:
		return
	var pair: Array = state.scores if state.history.is_empty() else state.history[0].scores
	var first: int = state.batting_first if state.history.is_empty() else state.history[0].batting_first
	var winner := -1
	if state.scores[1].runs != state.scores[0].runs:
		var chaser: int = 1 - state.batting_first
		var side: int = chaser if state.scores[1].runs > state.scores[0].runs else state.batting_first
		winner = f.a if side == 0 else f.b
	f.winner = winner
	f.text = state.result()
	if f.stage != "group":
		return
	var ids := [f.a, f.b]
	for side in 2:
		var row: Dictionary = t.table[ids[side]]
		var mine: Dictionary = pair[0] if side == first else pair[1]
		var theirs: Dictionary = pair[1] if side == first else pair[0]
		row.p += 1
		if winner == -1:
			row.t += 1
			row.pts += 1
		elif winner == ids[side]:
			row.w += 1
			row.pts += 2
		else:
			row.l += 1
		# A side bowled out is counted as using all its overs.
		row["for"] += mine.runs
		row.for_balls += t.overs * 6 if mine.wickets >= 10 else mine.balls
		row.against += theirs.runs
		row.against_balls += t.overs * 6 if theirs.wickets >= 10 else theirs.balls

## Simulates every match not involving the player that is due before their next one,
## and builds the knockouts when a round is complete.
static func advance(t: Dictionary, names: Array, rng: RandomNumberGenerator) -> void:
	while t.champion < 0:
		var mine := next_user_fixture(t)
		var played := false
		for i in t.fixtures.size():
			var f: Dictionary = t.fixtures[i]
			if i == mine:
				break
			if f.winner == -2:
				_simulate(t, i, names, rng)
				played = true
		if mine >= 0:
			return
		for i in t.fixtures.size():
			if t.fixtures[i].winner == -2:
				_simulate(t, i, names, rng)
				played = true
		if t.stage == "group":
			var semis: Array
			if t.kind == "league":
				var s := standings(t, 0)
				semis = [[s[0], s[3]], [s[1], s[2]]]
			else:
				var x := standings(t, 0)
				var y := standings(t, 1)
				semis = [[x[0], y[1]], [y[0], x[1]]]
			for pair in semis:
				t.fixtures.append({"a": pair[0], "b": pair[1], "stage": "semi", "winner": -2, "text": ""})
			t.stage = "semi"
		elif t.stage == "semi":
			var winners: Array = t.fixtures.filter(func(f): return f.stage == "semi").map(func(f): return f.winner)
			t.fixtures.append({"a": winners[0], "b": winners[1], "stage": "final", "winner": -2, "text": ""})
			t.stage = "final"
		else:
			t.champion = t.fixtures[t.fixtures.size() - 1].winner
			t.stage = "done"

static func _simulate(t: Dictionary, index: int, names: Array, rng: RandomNumberGenerator) -> void:
	var f: Dictionary = t.fixtures[index]
	var state := Sim.play_match([names[f.a], names[f.b]], t.overs, rng.randi() % 2, t.difficulty, rng)
	record(t, index, state)
	# A knockout must have a winner even in the unlikely event a match cannot finish.
	if f.stage != "group" and f.winner < 0:
		f.winner = f.a
