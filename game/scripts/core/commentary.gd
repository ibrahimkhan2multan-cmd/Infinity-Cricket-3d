extends RefCounted
## Original text commentary.
const LINES := {
	"Bowled": ["Through the gate, and the stumps are everywhere!", "Timber! That one was too good.", "Beaten all ends up, the bails fly."],
	"Caught": ["Up it goes... and safely taken!", "Straight down the fielder's throat.", "A catch well judged, and the batter has to go."],
	"LBW": ["Plumb in front! No doubt about that.", "Hit on the pads, and the finger goes up."],
	"Stumped": ["Down the pitch, missed it, and the keeper does the rest.", "Lured out and left stranded."],
	"Run out": ["Never a run! Caught well short.", "Direct to the stumps, and that is the end of that."],
	"six": ["That is enormous! Into the crowd.", "Clean as you like, all the way for six.", "Picked up the length early and launched it."],
	"four": ["Races away to the rope.", "Found the gap beautifully.", "No need to run for that one."],
	"noball": ["Overstepped. A free hit is coming.", "The bowler will not be pleased with that."],
	"wide": ["Well wide of the mark.", "That is straying, and the umpire stretches both arms."],
	"dropped": ["Put down! That could be costly.", "Should have been taken."],
	"runs": ["Good running between the wickets.", "Worked away to keep things moving.", "They scamper through."],
	"beaten": ["Past the edge! Lovely delivery.", "No bat on that."],
	"dot": ["Solid, no run.", "Straight to the fielder.", "Nothing doing off that one."],
}

static func line(o: Dictionary, pick: int) -> String:
	var key := "dot"
	if o.wicket != "":
		key = o.wicket
	elif o.boundary == 6:
		key = "six"
	elif o.boundary == 4:
		key = "four"
	elif o.get("noball", false):
		key = "noball"
	elif o.get("wide", false):
		key = "wide"
	elif not o.field.is_empty() and o.field.get("dropped", false):
		key = "dropped"
	elif o.runs > 0 or o.get("ran", 0) > 0:
		key = "runs"
	elif not o.shot.hit and o.shot.timing != "":
		key = "beaten"
	var list: Array = LINES[key]
	return list[absi(pick) % list.size()]
