extends RefCounted
## Names of our own: nothing a player reads says the names every block game has. (The ids in the data stay as they were,
## so worlds and chests do too; comments may say what they like.)
const OLD := "(?i)crafting table|bone ?meal|dead bush|bedrock|mossy cobblestone"

func test_blocks_and_items_have_the_new_names() -> String:
	for e in [["blocks", 18, "Workbench"], ["blocks", 10, "Rootstone"], ["blocks", 34, "Dry Scrub"]]:
		if Data.name_of(e[1]) != e[2]: return "block %d is called %s" % [e[1], Data.name_of(e[1])]
	if Data.name_of(int(Data.item_ids.BONE_MEAL)) != "Bone Dust": return "bone dust: " + Data.name_of(int(Data.item_ids.BONE_MEAL))
	return ""

func test_nothing_you_read_says_the_old_names() -> String:
	var old := RegEx.create_from_string(OLD)
	var said := RegEx.create_from_string("\"([^\"\\\\]|\\\\.)*\"")
	var files := ["res://assets/data/blocks.json", "res://assets/data/items.json", "res://assets/data/quests.json"]
	for dir in ["ui", "player", "items", "world", "entities", "autoload"]:
		for f in DirAccess.get_files_at("res://" + dir):
			if f.ends_with(".gd"): files.append("res://%s/%s" % [dir, f])
	if files.size() < 50: return "the scripts weren't found (%d)" % files.size()
	for path in files:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			if line.strip_edges().begins_with("#"): continue
			for m in said.search_all(line):
				if old.search(m.get_string()) != null: return "%s: %s" % [path, m.get_string().left(200)]
	return ""
