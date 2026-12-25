class_name Dims
## The three dimensions — the Overworld, the Emberdeep and the Skyreach (ported from legacy-web/game/js/03_dims.js):
## names, portal frames and keys, which generator builds each, where each keeps its files, and how each
## one's sky looks and lights the land.
##
## Heights: the web version's world was 64 blocks tall; Godot's is 128, so the other dimensions keep the
## web shapes with every height scaled by VS (the Emberdeep's lava sea sits at 22 × 1.6 ≈ 35).

const OVER := "over"
const EMBER := "ember"
const SKY := "sky"
const ALL := [OVER, EMBER, SKY]

const VS := 1.6                       # web heights × VS = Godot heights
const LAVA_Y := 35                    # the Emberdeep's lava sea level (web 22)

# blocks (ids from assets/data/block_ids.json; constants so generators never touch an autoload)
const BASALT := 61
const ASHSTONE := 66
const CINDER := 67
const EMBER_ORE := 68
const GLOWCAP := 69
const CHARWOOD := 70
const EMBER_BRICKS := 71
const EMBER_PORTAL := 72
const VOIDSTONE := 73
const SKYMOSS := 74
const CRYSTAL := 75
const BLOOM_LEAVES := 76
const SKY_PORTAL := 77
const AETHER_ORE := 78

const BIOME_EMBER := 10
const BIOME_SKY := 11

const NAMES := {"over": "The Overworld", "ember": "The Emberdeep", "sky": "The Skyreach"}

## the Skyreach's boss circles its home island; it appears when you come near and it hasn't been beaten
## (spawns.json "bosses": at [42, 54, 0] in web heights)
const WYRM_HOME_RADIUS := 34.0

## per dimension: daylight (Game.daylight), sky colours, fog, the terrain's ambient light, and the one
## directional light (none in the Emberdeep: its glow comes from the smoky sky and the lava).
## Web values (17_game.js DIM_SKY), with the ambient and light scaled to Godot's terrain lighting.
static var LOOK := {
	"ember": {"daylight": 0.45, "top": Color(0.2, 0.05, 0.03), "horizon": Color(0.55, 0.17, 0.06), "fog": Color(0.42, 0.12, 0.05),
		"ambient": Color(0.78, 0.40, 0.24), "light_dir": Vector3(0, 1, 0), "light": Color(0, 0, 0), "light_energy": 0.0,
		"fog_near": 0.2, "fog_far": 0.8, "stars": false},
	"sky": {"daylight": 0.6, "top": Color(0.03, 0.01, 0.08), "horizon": Color(0.17, 0.1, 0.28), "fog": Color(0.17, 0.1, 0.28),
		"ambient": Color(0.34, 0.30, 0.50), "light_dir": Vector3(0.36, 0.86, 0.36), "light": Color(0.72, 0.67, 1.0), "light_energy": 0.36,
		"fog_near": 0.55, "fog_far": 0.95, "stars": true},
}

## the lava sea lights the Emberdeep from below (natural light): its colour, linear, and the height it shines from
const UNDER_LIGHT := Vector4(4.4, 1.20, 0.17, 35.0)
const NATURAL_EMBER_SHADE := Color(0.42, 0.26, 0.25)

static func is_portal(id: int) -> bool:
	return id == EMBER_PORTAL or id == SKY_PORTAL

## the frame block a portal stands in
static func frame_of(portal: int) -> int:
	return BASALT if portal == EMBER_PORTAL else EMBER_BRICKS

## which dimension a portal leads to from where you stand
static func portal_target(portal: int, here: String) -> String:
	if here != OVER:
		return OVER
	return EMBER if portal == EMBER_PORTAL else SKY

## the portal a key lights (0 if the item isn't a key)
static func portal_for_key(item_id: int) -> int:
	if item_id == int(Data.item_ids.get("EMBER_STRIKER", 168)):
		return EMBER_PORTAL
	if item_id == int(Data.item_ids.get("RIFT_KEY", 169)):
		return SKY_PORTAL
	return 0

static func display_name(dim: String) -> String:
	return NAMES.get(dim, dim)

## the terrain generator for a dimension (thread-safe, deterministic)
static func make_gen(dim: String, world_seed: int) -> WorldGen:
	match dim:
		EMBER: return EmberGen.new(world_seed)
		SKY: return SkyGen.new(world_seed)
	return WorldGen.new(world_seed)

## where a dimension keeps its chunks and entities: the Overworld at the top of the world folder (as
## before dimensions existed), the others under dims/<name>/
static func save_dir(world_dir: String, dim: String) -> String:
	return world_dir if dim == OVER else "%s/dims/%s" % [world_dir, dim]

## the ground block of a dimension (portal landings, emergency platforms)
static func floor_block(dim: String) -> int:
	match dim:
		EMBER: return ASHSTONE
		SKY: return VOIDSTONE
	return Blocks.COBBLE

## creature types with their own brains
static func register_mobs() -> void:
	MobManager.TYPE_SCRIPTS["imp"] = load("res://entities/imp.gd")
	MobManager.TYPE_SCRIPTS["stalker"] = load("res://entities/stalker.gd")
	MobManager.TYPE_SCRIPTS["tyrant"] = load("res://entities/boss_tyrant.gd")
	MobManager.TYPE_SCRIPTS["wyrm"] = load("res://entities/boss_wyrm.gd")
