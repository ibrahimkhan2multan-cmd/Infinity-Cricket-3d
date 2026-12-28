extends RefCounted
## Innings, bowlers and match scoring. No graphics, so it is unit tested and can be sent over a network.
const LEFT_HANDERS := [2, 5, 8]
const KEEPER := 5
## Squad index of each bowler and the type they bowl (see Delivery.BOWLERS).
const BOWLERS := {6: 0, 7: 0, 8: 1, 9: 2, 10: 3}

var overs := 2
var practice := false
var super_over_rule := true
var names := ["Home", "Away"]
var batting_first := 0
var innings := 0
var scores := [_blank(), _blank()]
var complete := false
var max_wickets := 10
var super_over := 0        # how many super overs have started
var history: Array = []    # finished innings pairs before a super over

static func _blank() -> Dictionary:
	return {"runs": 0, "wickets": 0, "balls": 0, "extras": 0, "wides": 0, "noballs": 0, "byes": 0,
		"legbyes": 0, "fours": 0, "sixes": 0, "over": [], "over_done": false, "over_runs": 0,
		"bats": _lineup(), "striker": 0, "non_striker": 1, "next": 2,
		"bowlers": {}, "bowler": -1, "last_bowler": -1, "locked": false, "free_hit": false}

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

# ---- Bowlers ----

func max_overs_each() -> int:
	return ceili(overs / 5.0)

static func figures(s: Dictionary, i: int) -> Dictionary:
	return s.bowlers.get(i, {"balls": 0, "runs": 0, "wickets": 0, "maidens": 0})

func _overs_left(s: Dictionary, i: int) -> int:
	return max_overs_each() - ceili(figures(s, i).balls / 6.0)

## Who may bowl the next over: not the last bowler, within the limit, and the
## rest of the innings must still be possible without anyone bowling twice running.
func eligible() -> Array:
	var s := current()
	if practice:
		return BOWLERS.keys()
	var after: int = overs - s.balls / 6 - 1   # overs left once this one is bowled
	var list := []
	for i in BOWLERS:
		if i == s.last_bowler or _overs_left(s, i) <= 0:
			continue
		var room := 0
		for j in BOWLERS:
			var cap: int = _overs_left(s, j) - (1 if i == j else 0)
			room += mini(cap, after / 2 if i == j else (after + 1) / 2)
		if room >= after:
			list.append(i)
	return list

## Picks a bowler if the over has none, favouring those with the most overs left.
func ensure_bowler(rng: RandomNumberGenerator) -> void:
	var s := current()
	if s.bowler >= 0:
		return
	var best := []
	var most := -999
	for i in eligible():
		var left := _overs_left(s, i)
		if practice or left > most:
			best = [i] if not practice else best + [i]
			most = left
		elif left == most:
			best.append(i)
	s.bowler = best[rng.randi() % best.size()]

## Change bowler before the over's first ball (any time in practice).
func set_bowler(i: int) -> bool:
	var s := current()
	if (s.locked and not practice) or not i in eligible():
		return false
	s.bowler = i
	return true

# ---- Scoring ----

func apply(o: Dictionary) -> void:
	if complete:
		return
	var s := current()
	if s.over_done:
		s.over = []
		s.over_done = false
		s.over_runs = 0
	var noball: bool = o.get("noball", false)
	var wide: bool = o.get("wide", not o.legal and not noball)
	var byes: int = o.get("byes", 0)
	var legbyes: int = o.get("legbyes", 0)
	s.runs += o.runs + o.extras
	s.extras += o.extras
	s.byes += byes
	s.legbyes += legbyes
	if wide:
		s.wides += o.extras
	if noball:
		s.noballs += 1
	if o.legal:
		s.balls += 1
	if o.wicket != "":
		s.wickets += 1
	if o.boundary == 4:
		s.fours += 1
	elif o.boundary == 6:
		s.sixes += 1
	var conceded: int = o.runs + o.extras - byes - legbyes
	s.over_runs += conceded
	_bowler_figures(s, o, conceded)
	var mark := str(o.runs)
	if o.wicket != "":
		mark = "W"
	elif noball:
		mark = "Nb" + (str(o.runs) if o.runs > 0 else "")
	elif wide:
		mark = "Wd"
	elif byes > 0:
		mark = "%db" % byes
	elif legbyes > 0:
		mark = "%dlb" % legbyes
	s.over.append(mark)
	# A no-ball earns a free hit; a wide carries it over; a fair ball uses it up.
	if noball:
		s.free_hit = true
	elif o.legal:
		s.free_hit = false
	s.locked = true
	_batters(s, o, wide)
	if o.legal and s.balls % 6 == 0:
		_end_over(s)
	if not practice:
		_check_end()

func _bowler_figures(s: Dictionary, o: Dictionary, conceded: int) -> void:
	if s.bowler < 0:
		return
	var f := figures(s, s.bowler)
	f.runs += conceded
	if o.legal:
		f.balls += 1
	if o.wicket in ["Bowled", "Caught", "LBW", "Stumped"]:
		f.wickets += 1
	s.bowlers[s.bowler] = f

func _end_over(s: Dictionary) -> void:
	if s.over_runs == 0 and s.bowler >= 0:
		s.bowlers[s.bowler].maidens += 1
	s.over_done = true
	s.last_bowler = s.bowler
	s.bowler = -1
	s.locked = false
	_swap(s)

## Credits the striker, then works out who is at which end.
func _batters(s: Dictionary, o: Dictionary, wide: bool) -> void:
	var on_strike: Dictionary = s.bats[s.striker]
	if not wide:
		on_strike.b += 1
		on_strike.r += o.runs
	var ran: int = o.get("ran", 0 if o.boundary > 0 else o.runs)
	if o.wicket == "Run out":
		var out_is_striker: bool = o.out_who == "striker"
		var survivor: int = s.non_striker if out_is_striker else s.striker
		s.bats[s.striker if out_is_striker else s.non_striker].out = o.get("how", o.wicket)
		var incoming := _incoming(s)
		# The new batter takes the end where the wicket fell.
		s.striker = incoming if o.out_end < 0 else survivor
		s.non_striker = survivor if o.out_end < 0 else incoming
	elif o.wicket != "":
		on_strike.out = o.get("how", o.wicket)
		s.striker = _incoming(s)
	elif ran % 2 == 1:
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
	var done: bool = s.wickets >= max_wickets or s.balls >= overs * 6
	if innings == 1 and s.runs >= target():
		complete = true
	elif done:
		if innings == 0:
			innings = 1
		elif s.runs == scores[0].runs and super_over_rule:
			_start_super_over()
		else:
			complete = true

## One over each, two wickets. The side that batted second bats first. Repeats while tied.
func _start_super_over() -> void:
	history.append({"batting_first": batting_first, "scores": scores})
	batting_first = 1 - batting_first
	scores = [_blank(), _blank()]
	innings = 0
	overs = 1
	max_wickets = 2
	super_over += 1

func result() -> String:
	if not complete:
		return ""
	var chase: Dictionary = scores[1]
	var first: Dictionary = scores[0]
	var chaser: String = names[1 - batting_first]
	var suffix := " the Super Over" if super_over > 0 else ""
	if chase.runs > first.runs:
		var left: int = max_wickets - chase.wickets
		if super_over > 0:
			return chaser + " won" + suffix
		return "%s won by %d wicket%s" % [chaser, left, "" if left == 1 else "s"]
	if chase.runs == first.runs:
		return "Match tied"
	var margin: int = first.runs - chase.runs
	if super_over > 0:
		return names[batting_first] + " won" + suffix
	return "%s won by %d run%s" % [names[batting_first], margin, "" if margin == 1 else "s"]

# ---- Snapshots, for saving a match and for keeping two phones identical ----

const SAVED := ["overs", "practice", "super_over_rule", "names", "batting_first", "innings", "scores",
	"complete", "max_wickets", "super_over", "history"]

func to_dict() -> Dictionary:
	var d := {}
	for key in SAVED:
		var value = get(key)
		d[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	return d

func load_dict(d: Dictionary) -> void:
	for key in SAVED:
		var value = d[key]
		set(key, value.duplicate(true) if value is Array or value is Dictionary else value)
