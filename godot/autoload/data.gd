extends Node
## Loads every content table from assets/data/*.json (blocks, items, recipes, mobs...).

const DIR := "res://assets/data/"
var blocks: Array = []          # index = block id
var items := {}                 # item id (int) -> dictionary
var block_ids := {}             # "STONE" -> 3
var item_ids := {}              # "STICK" -> 100
var item_tiles := {}            # item id (int) -> atlas tile
var recipes: Array = []
var smelting := {}
var tiles := {}
var tables := {}                # any other table by file name: mobs, guns, loot, trades, spawns, audio...

func _ready() -> void:
	blocks = load_json("blocks.json")
	block_ids = load_json("block_ids.json")
	item_ids = load_json("item_ids.json")
	var raw_items: Dictionary = load_json("items.json")
	for k in raw_items:
		items[int(k)] = raw_items[k]
	var raw_tiles: Dictionary = load_json("item_tiles.json")
	for k in raw_tiles:
		item_tiles[int(k)] = int(raw_tiles[k])
	recipes = load_json("recipes.json")
	var raw_smelt: Dictionary = load_json("smelting.json")
	for k in raw_smelt:
		smelting[int(k)] = raw_smelt[k]
	tiles = load_json("tiles.json")
	for t in ["mobs", "guns", "loot", "trades", "spawns", "audio", "player", "worldgen", "quests"]:
		tables[t] = load_json(t + ".json")
	Blocks.init(blocks)

func load_json(file: String):
	var f := FileAccess.open(DIR + file, FileAccess.READ)
	if f == null:
		push_error("Data: missing " + file)
		return {}
	var d = JSON.parse_string(f.get_as_text())
	return d if d != null else {}

func is_block(id: int) -> bool:
	return id > 0 and id < blocks.size()

func name_of(id: int) -> String:
	if is_block(id):
		return blocks[id].name
	return items[id].name if items.has(id) else "?"

func stack_size(id: int) -> int:
	if is_block(id):
		return 64
	return int(items[id].get("stack", 64)) if items.has(id) else 64

## atlas tile used to draw an item or block icon
func icon_tile(id: int) -> int:
	if item_tiles.has(id):
		return item_tiles[id]
	if is_block(id):
		return int(blocks[id].tex[1])
	return 0
