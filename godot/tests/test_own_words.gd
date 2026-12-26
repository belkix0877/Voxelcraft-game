extends RefCounted
## The game speaks in its own words (the player: "things have to be completely original"): no text a player sees repeats
## the stock phrases of another block game. Add to the list when you spot one; don't take one out to get a test green.

const WorldNames := preload("res://ui/world_names.gd")
const NOT_OURS := ["you died!", "respawn", "title screen", "back to game", "save and quit", "singleplayer", "select world", "create new world",
	"play selected world", "leave blank for a random", "new world 1", "a long time!", "building terrain", "generating terrain", "swim in lava",
	"hit the ground too hard", "burned to death", "starved to death", "fell out of the world", "was slain by", "sleep at night", "monsters nearby", "keep inventory",
	"stone age", "suit up", "suited up", "we need to go deeper", "getting an upgrade", "acquire hardware", "monster hunter"]
const PLACES := ["ui", "autoload", "entities", "player", "world", "assets/data"]

func test_no_borrowed_phrases() -> String:
	var said := RegEx.create_from_string("\"((?:[^\"\\\\]|\\\\.)*)\"")
	var inside := RegEx.create_from_string("^[a-z0-9_./:]*$")      # event names, ids and paths: nobody sees those
	var bad: Array[String] = []
	var files: Array[String] = ["res://main.gd"]
	for p: String in PLACES:
		for f in DirAccess.get_files_at("res://" + p):
			if f.ends_with(".gd") or f.ends_with(".json"): files.append("res://%s/%s" % [p, f])
	for f in files:
		var n := 0
		for line in FileAccess.get_file_as_string(f).split("\n"):
			n += 1
			if line.strip_edges().begins_with("#"): continue
			for m in said.search_all(line):
				if inside.search(m.get_string(1)) != null: continue
				var text := m.get_string(1).to_lower()
				for phrase: String in NOT_OURS:
					if text.contains(phrase): bad.append("%s:%d \"%s\"" % [f.get_file(), n, m.get_string(1).left(60)])
	if files.size() < 60: return "only %d files read" % files.size()
	return "" if bad.is_empty() else "not our words: " + ", ".join(bad.slice(0, 12))

func test_new_worlds_get_names_of_their_own() -> String:
	var taken := []
	for i in 300:
		var made := WorldNames.pick(taken)
		if taken.has(made): return "%s twice" % made
		if made.length() < 5 or made.length() > 24: return "'%s'" % made
		taken.append(made)
	return ""

## the game has a new name, but everybody's worlds and settings are in the folder with the old one
func test_the_new_name_finds_the_old_worlds() -> String:
	if ProjectSettings.get_setting("application/config/name") != "Highloam": return "the name"
	if not bool(ProjectSettings.get_setting("application/config/use_custom_user_dir")) or ProjectSettings.get_setting("application/config/custom_user_dir_name") != "Voxelcraft": return "worlds from 1.1 would be left behind"
	return ""
