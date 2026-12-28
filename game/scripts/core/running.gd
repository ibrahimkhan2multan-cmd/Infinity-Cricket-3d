extends RefCounted
## Running between the wickets for one ball. Ends are -1 (keeper's) and +1 (bowler's).
const LEG := 3.0     # seconds for one run
const SAFE := 0.9    # a stretched bat is home from here

var done := 0        # completed runs
var progress := 0.0  # of the current run, 0..1
var active := false
var back := false
var queued := false
var dead := false    # the throw has arrived
var out_who := ""    # "striker" or "non_striker" (as they stood when the ball was bowled)
var out_end := 0

func call_run() -> void:
	if dead:
		return
	if not active:
		active = true
		back = false
		progress = 0.0
	elif back:
		back = false
	else:
		queued = true

func turn_back() -> void:
	if dead:
		return
	queued = false
	if active:
		back = true

func step(delta: float) -> void:
	if not active or dead:
		return
	progress += (-delta if back else delta) / LEG
	if progress >= 1.0:
		done += 1
		progress = 0.0
		active = queued
		queued = false
	elif back and progress <= 0.0:
		progress = 0.0
		active = false
		back = false

## The throw reaches the stumps at one end.
func arrive(end: int) -> void:
	if dead:
		return
	dead = true
	queued = false
	if not active:
		return
	var short := progress > 1.0 - SAFE if back else progress < SAFE
	if not short:
		if not back:
			done += 1
		active = false
		progress = 0.0
		return
	var striker_heading := (1 if done % 2 == 0 else -1) * (-1 if back else 1)
	out_who = "striker" if striker_heading == end else "non_striker"
	out_end = end

## Computer batters: start a run only if there looks to be time for it.
func think(now: float, throw_at: float, margin: float) -> void:
	if not active and not dead and now > 0.4 and throw_at - now > LEG * SAFE + margin:
		call_run()

## The running at a given moment, rebuilt from the calls alone. Both phones get the same answer
## from the same calls, however late a message arrived.
static func replayed(events: Array, until: float) -> RefCounted:
	var r: RefCounted = load("res://scripts/core/running.gd").new()
	var t := 0.0
	var next := 0
	while t < until:
		while next < events.size() and events[next][0] <= t:
			r.call_run() if events[next][1] == "run" else r.turn_back()
			next += 1
		var dt := minf(1.0 / 60.0, until - t)
		r.step(dt)
		t += dt
	return r
