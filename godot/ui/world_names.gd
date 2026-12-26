extends RefCounted
## Names for new worlds: two old words that make a place, as on a map. You can always type your own.

const FIRST := ["Alder", "Amber", "Ash", "Bramble", "Briar", "Clover", "Copper", "Dusk", "Elder", "Fern", "Flint", "Fox", "Frost", "Hazel",
	"Heather", "Heron", "Juniper", "Linden", "Marsh", "Mist", "Otter", "Raven", "Reed", "Rowan", "Sorrel", "Stone", "Swallow", "Thistle", "Willow", "Winter"]
const LAST := ["bank", "bend", "brook", "combe", "dale", "den", "fen", "field", "ford", "gate", "glen", "ham", "haven", "hill", "hollow", "holt",
	"lea", "march", "rest", "ridge", "shore", "stead", "stow", "vale", "water", "wick"]

## one that isn't taken yet
static func pick(taken: Array) -> String:
	var made := ""
	for i in 200:
		made = String(FIRST.pick_random()) + String(LAST.pick_random())
		if not taken.has(made): return made
	return "%s %d" % [made, taken.size() + 1]
