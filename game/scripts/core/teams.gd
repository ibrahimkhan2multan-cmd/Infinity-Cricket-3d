extends RefCounted
## The fictional teams, plus whatever the player has renamed or recoloured.
const SAVE := "user://teams.cfg"
const KIT := ["0f7a48", "e0642a", "2a55c0", "e2b318", "0f8f9c", "b8661b", "6d2f8e", "a3262e",
	"e8e8e0", "1d3557", "16306e", "7a1f2b", "0a4a2c", "3d2a14", "1f1f24", "d6336c"]

const DEFAULTS := [
	{"name": "Indus Falcons", "shirt": Color("0f7a48"), "trousers": Color("0a4a2c"),
		"players": ["Zayan", "Rehan", "Faris", "Hamdan", "Ashar", "Taimur", "Noman", "Saqib", "Irfan", "Junaid", "Waleed"]},
	{"name": "Coral Sharks", "shirt": Color("e0642a"), "trousers": Color("1d3557"),
		"players": ["Marlow", "Keane", "Ruben", "Castell", "Dorsey", "Finch", "Orrin", "Pike", "Sellers", "Vance", "Yates"]},
	{"name": "Northern Wolves", "shirt": Color("2a55c0"), "trousers": Color("16306e"),
		"players": ["Anders", "Brandt", "Eskil", "Halvor", "Ivar", "Jorund", "Leif", "Magne", "Rurik", "Stellan", "Torben"]},
	{"name": "Desert Kings", "shirt": Color("e2b318"), "trousers": Color("7a1f2b"),
		"players": ["Arjun", "Devan", "Harith", "Kabir", "Lokesh", "Manav", "Nirav", "Ojas", "Pranav", "Rudra", "Tejas"]},
	{"name": "Island Marlins", "shirt": Color("0f8f9c"), "trousers": Color("084b52"),
		"players": ["Abel", "Bastien", "Corrin", "Delroy", "Emrys", "Fabian", "Gael", "Hollis", "Idris", "Jovan", "Kito"]},
	{"name": "Savanna Lions", "shirt": Color("b8661b"), "trousers": Color("3d2a14"),
		"players": ["Amari", "Baraka", "Chike", "Dayo", "Enzi", "Femi", "Jelani", "Kofi", "Lekan", "Nuru", "Tendai"]},
	{"name": "Highland Stags", "shirt": Color("6d2f8e"), "trousers": Color("2f1640"),
		"players": ["Alasdair", "Blair", "Callum", "Dougal", "Ewan", "Fergus", "Gregor", "Hamish", "Innes", "Lachlan", "Murdo"]},
	{"name": "River Cobras", "shirt": Color("a3262e"), "trousers": Color("1f1f24"),
		"players": ["Aung", "Bao", "Chaiya", "Dinh", "Hien", "Kiet", "Minh", "Niran", "Phong", "Sakda", "Thanh"]},
]

static func load_all(path := SAVE) -> Array:
	var teams: Array = DEFAULTS.duplicate(true)
	var f := ConfigFile.new()
	if f.load(path) != OK:
		return teams
	for i in teams.size():
		for key in ["name", "shirt", "trousers", "players"]:
			teams[i][key] = f.get_value(str(i), key, teams[i][key])
	return teams

static func save_all(teams: Array, path := SAVE) -> void:
	var f := ConfigFile.new()
	for i in teams.size():
		for key in ["name", "shirt", "trousers", "players"]:
			f.set_value(str(i), key, teams[i][key])
	f.save(path)
