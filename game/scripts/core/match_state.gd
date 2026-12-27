extends RefCounted
## Innings and match scoring. No graphics, so it is unit tested and can be sent over a network.
var overs := 2
var practice := false
var names := ["Home", "Away"]
var batting_first := 0
var innings := 0
var scores := [_blank(), _blank()]
var complete := false

static func _blank() -> Dictionary:
	return {"runs": 0, "wickets": 0, "balls": 0, "extras": 0, "fours": 0, "sixes": 0, "over": []}

func batting_team() -> int:
	return batting_first if innings == 0 else 1 - batting_first

func current() -> Dictionary:
	return scores[innings]

func target() -> int:
	return 0 if innings == 0 else scores[0].runs + 1

static func overs_text(balls: int) -> String:
	return "%d.%d" % [balls / 6, balls % 6]

func apply(o: Dictionary) -> void:
	if complete:
		return
	var s := current()
	if s.balls % 6 == 0 and o.legal and s.over.filter(func(x): return x != "Wd").size() >= 6:
		s.over = []
	s.runs += o.runs + o.extras
	s.extras += o.extras
	if o.legal:
		s.balls += 1
	if o.wicket != "":
		s.wickets += 1
	if o.boundary == 4:
		s.fours += 1
	elif o.boundary == 6:
		s.sixes += 1
	s.over.append("W" if o.wicket != "" else ("Wd" if not o.legal else str(o.runs)))
	if not practice:
		_check_end()

func _check_end() -> void:
	var s := current()
	var done: bool = s.wickets >= 10 or s.balls >= overs * 6
	if innings == 1 and s.runs >= target():
		complete = true
	elif done:
		if innings == 0:
			innings = 1
		else:
			complete = true

func result() -> String:
	if not complete:
		return ""
	var chase: Dictionary = scores[1]
	var first: Dictionary = scores[0]
	var chaser: String = names[1 - batting_first]
	if chase.runs > first.runs:
		var left: int = 10 - chase.wickets
		return "%s won by %d wicket%s" % [chaser, left, "" if left == 1 else "s"]
	if chase.runs == first.runs:
		return "Match tied"
	var margin: int = first.runs - chase.runs
	return "%s won by %d run%s" % [names[batting_first], margin, "" if margin == 1 else "s"]
