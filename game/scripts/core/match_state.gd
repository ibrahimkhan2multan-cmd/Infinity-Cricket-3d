extends RefCounted
## Innings and match scoring. No graphics, so it is unit tested and can be sent over a network.
var overs := 2
var practice := false
var names := ["Home", "Away"]
var batting_first := 0
var innings := 0
var scores := [_blank(), _blank()]
var complete := false

const LEFT_HANDERS := [2, 5, 8]

static func _blank() -> Dictionary:
	return {"runs": 0, "wickets": 0, "balls": 0, "extras": 0, "fours": 0, "sixes": 0, "over": [],
		"bats": _lineup(), "striker": 0, "non_striker": 1, "next": 2}

static func _lineup() -> Array:
	var list := []
	for i in 11:
		list.append({"r": 0, "b": 0, "out": "", "hand": -1 if i in LEFT_HANDERS else 1})
	return list

## The batter on strike.
func striker() -> Dictionary:
	return current().bats[current().striker]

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
	_batters(s, o)
	s.over.append("W" if o.wicket != "" else ("Wd" if not o.legal else str(o.runs)))
	if not practice:
		_check_end()

## Credits the striker, then works out who is at which end.
func _batters(s: Dictionary, o: Dictionary) -> void:
	var on_strike: Dictionary = s.bats[s.striker]
	if o.legal:
		on_strike.b += 1
		on_strike.r += o.runs
	if o.wicket == "Run out":
		var out_is_striker: bool = o.out_who == "striker"
		var survivor: int = s.non_striker if out_is_striker else s.striker
		s.bats[s.striker if out_is_striker else s.non_striker].out = o.wicket
		var incoming := _incoming(s)
		# The new batter takes the end where the wicket fell.
		s.striker = incoming if o.out_end < 0 else survivor
		s.non_striker = survivor if o.out_end < 0 else incoming
	elif o.wicket != "":
		on_strike.out = o.wicket
		s.striker = _incoming(s)
	elif o.runs % 2 == 1 and o.boundary == 0:
		_swap(s)
	if o.legal and s.balls % 6 == 0:
		_swap(s)

func _incoming(s: Dictionary) -> int:
	var i: int = s.next
	if practice:
		i = i % 11
		s.bats[i] = {"r": 0, "b": 0, "out": "", "hand": s.bats[i].hand}
	s.next += 1
	return mini(i, 10)

static func _swap(s: Dictionary) -> void:
	var t: int = s.striker
	s.striker = s.non_striker
	s.non_striker = t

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
