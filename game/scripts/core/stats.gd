extends RefCounted
## Career record for one team: results and per-player figures, added up match by match.

static func blank_player() -> Dictionary:
	return {"inns": 0, "runs": 0, "balls": 0, "outs": 0, "best": 0, "bowled": 0, "conceded": 0, "wickets": 0}

## team is the player's side (0 or 1) in this match. Super Over figures are not counted.
static func add(career: Dictionary, state: RefCounted, team: int) -> void:
	var pair: Array = state.scores if state.history.is_empty() else state.history[0].scores
	var first: int = state.batting_first if state.history.is_empty() else state.history[0].batting_first
	career.played += 1
	# The last innings pair decides the winner, Super Over or not.
	var margin: int = state.scores[1].runs - state.scores[0].runs
	if margin == 0:
		career.tied += 1
	elif (1 - state.batting_first if margin > 0 else state.batting_first) == team:
		career.won += 1
	else:
		career.lost += 1
	for innings in 2:
		var s: Dictionary = pair[innings]
		if (first if innings == 0 else 1 - first) == team:
			for i in 11:
				var bat: Dictionary = s.bats[i]
				if bat.b == 0 and bat.out == "":
					continue
				var p := _player(career, i)
				p.inns += 1
				p.runs += bat.r
				p.balls += bat.b
				p.outs += 1 if bat.out != "" else 0
				p.best = maxi(p.best, bat.r)
		else:
			for i in s.bowlers:
				var p := _player(career, i)
				p.bowled += s.bowlers[i].balls
				p.conceded += s.bowlers[i].runs
				p.wickets += s.bowlers[i].wickets

static func _player(career: Dictionary, i: int) -> Dictionary:
	if not career.stats.has(i):
		career.stats[i] = blank_player()
	return career.stats[i]
