extends RefCounted
## The Mossling, companion C1: trust maths (favourite doubles, spoiled meat refused), befriending and
## one companion per world, follow and stay, stepping aside or swapping places in a 1-wide gap, burrowing
## up beside you, your own hits never hurting a befriended one (a wild one burrows away), never
## despawning, the spawn rules (own cap, dawn and dusk), and save/load of every field. C2: it bites a monster
## that hit you (never an animal or a boss), monsters strike back, and downed-not-dead (back by your bed next morning).
## C3: bond levels, the pouch, fetching (never fresh drops, arrows or in a fight), the toss arc, finds, trap growls.
## Same raised stone platform as test_mobs.gd, driven through MobManager.tick() at 60 Hz.

const DT := 1.0 / 60.0
const R := 10

class Holder extends RefCounted:
	var id := 0
	func held_id() -> int:
		return id

class FakeDrops extends RefCounted:
	var drops: Array = []

class PetFake extends RefCounted:
	var pet_name := "Pip"

var tree: SceneTree
var world: VoxelWorld
var mm: MobManager
var player: Player
var spawn := Vector3.ZERO
var c := Vector3i.ZERO
var damage: Array = []
var drops: Array = []
var toasts: Array = []
var holder := Holder.new()
var _saved_info := {}

func _on_toast(d: Dictionary) -> void:
	toasts.append(String(d.get("text", "")))

func setup(t: SceneTree) -> void:
	tree = t
	_saved_info = Game.world_info
	Game.world_info = {"rules": {"difficulty": "normal", "keep_inventory": false}, "mode": "survival"}
	world = VoxelWorld.new(4242)
	world.render_distance = 3
	tree.root.add_child(world)
	spawn = world.gen.find_spawn()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		world.update(spawn, 50.0)
		await tree.process_frame
		if _ready_around(spawn, 3):
			break
	# the platform, 24 blocks east of the spawn
	var cx := floori(spawn.x) + 24
	var cz := floori(spawn.z)
	var top := 0
	for z in range(cz - R - 2, cz + R + 3):
		for x in range(cx - R - 2, cx + R + 3):
			top = maxi(top, Spawner.ground_y(world, x, z))
	var h := mini(top + 7, Blocks.CH - 12)
	c = Vector3i(cx, h, cz)
	for z in range(cz - R - 2, cz + R + 3):
		for x in range(cx - R - 2, cx + R + 3):
			for y in range(h - 6, h + 8):
				var inside := absi(x - cx) <= R and absi(z - cz) <= R
				world.set_block(x, y, z, Blocks.STONE if inside and y == h else Blocks.AIR)
	player = Player.new()           # not in the tree: a stationary target
	player.position = _at(0, 0)
	mm = MobManager.new()
	tree.root.add_child(mm)
	mm.setup(world, player)
	mm.spawning = false
	mm.held_source = holder
	Events.on("toast", _on_toast)

func _ready_around(p: Vector3, r: int) -> bool:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if not world.is_ready_at(floori(p.x) + dx * 16, floori(p.z) + dz * 16):
				return false
	return true

## a spot on the platform (feet position), offset from its centre
func _at(dx: float, dz: float) -> Vector3:
	return Vector3(c.x + 0.5 + dx, c.y + 1, c.z + 0.5 + dz)

func _reset(day := 1.0, difficulty := "normal") -> void:
	mm.clear()
	mm.spawning = false
	damage.clear()
	drops.clear()
	toasts.clear()
	holder.id = 0
	player.sneaking = false
	player.vel = Vector3.ZERO
	mm.last_attacker = null
	mm.last_struck = null
	mm.home_source = null
	mm.drop_source = null
	Game.daylight = day
	Game.world_info.rules.difficulty = difficulty
	player.creative = false
	player.position = _at(0, 0)

func _run(seconds: float, until := Callable()) -> bool:
	for i in int(seconds / DT):
		mm.tick(DT)
		if until.is_valid() and until.call():
			return true
	return false


const APPLE := 133
const BREAD := 109
const FLESH := 132
const COOKED_PORK := 131

func _food(id: int, n := 8) -> Dictionary:
	return {"id": id, "count": n}

func _moss(dx: float, dz: float) -> Mossling:
	return mm.spawn("mossling", _at(dx, dz)) as Mossling

func _befriended(dx: float, dz: float) -> Mossling:
	var m := _moss(dx, dz)
	m.fav = "APPLE"
	for i in 3:
		mm.companion_use(m, _food(APPLE), player.position)
	return m

func test_rules() -> String:
	var a := Mossling.trust_gain(APPLE, "APPLE")
	var b := Mossling.trust_gain(BREAD, "APPLE")
	if a != 2 * Mossling.trust_gain(APPLE, "SKYFRUIT"): return "the favourite should give double (%d)" % a
	if b < 20 or b > 35: return "bread gives %d, outside 20-35" % b
	if Mossling.trust_gain(COOKED_PORK, "APPLE") > 35: return "a non-favourite gave more than 35"
	if Mossling.trust_gain(FLESH, "FLESH") != 0: return "spoiled meat should be refused"
	if Mossling.trust_gain(Blocks.DIRT, "APPLE") != 0: return "dirt counted as food"
	if Mossling.heal_of(APPLE, "APPLE") != 2.0 * Mossling.heal_of(APPLE, "BREAD"): return "favourite heal isn't double"
	if Mossling.name_for(12345) != Mossling.name_for(12345) or Mossling.name_for(-7) == "": return "names aren't stable"
	if not Spawner.is_twilight(0.25) or not Spawner.is_twilight(0.75) or Spawner.is_twilight(0.5) or Spawner.is_twilight(0.0):
		return "dawn and dusk windows are off"
	return ""

func test_befriend_and_one_per_world() -> String:
	_reset()
	var m := _moss(2, 0)
	if m == null: return "no Mossling spawned"
	m.fav = "APPLE"
	var r := mm.companion_use(m, _food(FLESH), player.position)
	if not r.handled or r.eat or m.trust != 0: return "spoiled meat: %s, trust %d" % [r, m.trust]
	r = mm.companion_use(m, null, player.position)
	if r.handled: return "an empty hand did something to a wild one"
	for i in 2:
		r = mm.companion_use(m, _food(APPLE), player.position)
		if not r.eat: return "it didn't take the apple"
	if m.owned: return "befriended before 100 trust (%d)" % m.trust
	mm.companion_use(m, _food(APPLE), player.position)
	if not m.owned or m.trust != 100: return "three favourites didn't befriend it (trust %d)" % m.trust
	if m.pet_name == "" or not toasts.any(func(t): return t.find(m.pet_name) >= 0): return "no name or no toast"
	var second := _moss(-2, 0)
	second.fav = "APPLE"
	for i in 4:
		mm.companion_use(second, _food(APPLE), player.position)
	if second.owned: return "a second companion in one world"
	if second.trust != 99: return "the second should stay friendly at 99, not %d" % second.trust
	return ""

func test_feeding_heals_only_when_hurt() -> String:
	_reset()
	var m := _befriended(2, 0)
	var r := mm.companion_use(m, _food(BREAD), player.position)
	if r.eat: return "it ate at full health"
	m.hp = 10.0
	r = mm.companion_use(m, _food(BREAD), player.position)
	if not r.eat or m.hp <= 10.0: return "it didn't heal from bread"
	return ""

func test_follow_and_stay() -> String:
	_reset()
	var m := _befriended(-7, 0)
	player.position = _at(7, 0)
	_run(8.0)
	var d := Vector2(m.body.pos.x - player.position.x, m.body.pos.z - player.position.z).length()
	if d > 4.6: return "following, it's still %.1f blocks away" % d
	var r := mm.companion_use(m, null, player.position)
	if not r.handled or m.following: return "an empty hand didn't tell it to stay"
	var spot: Vector3 = m.stay_at
	player.position = _at(-7, -7)
	_run(6.0)
	if Vector2(m.body.pos.x - spot.x, m.body.pos.z - spot.z).length() > 1.2: return "it wandered off its spot"
	mm.companion_use(m, null, player.position)
	if not m.following: return "a second click didn't make it follow again"
	return ""

func test_swaps_in_a_narrow_gap() -> String:
	_reset()
	# a 1-wide corridor along x
	for x in range(c.x - 6, c.x + 7):
		for y in [c.y + 1, c.y + 2]:
			world.set_block(x, y, c.z - 1, Blocks.STONE)
			world.set_block(x, y, c.z + 1, Blocks.STONE)
	var m := _befriended(0, 0)
	player.position = _at(-1.0, 0)
	player.vel = Vector3(4.0, 0, 0)
	_run(0.1)
	var ok: bool = m.body.pos.x < player.position.x - 0.5
	for x in range(c.x - 6, c.x + 7):
		for y in [c.y + 1, c.y + 2]:
			world.set_block(x, y, c.z - 1, Blocks.AIR)
			world.set_block(x, y, c.z + 1, Blocks.AIR)
	if not ok: return "it stayed in the way at x %.2f (player %.2f)" % [m.body.pos.x, player.position.x]
	return ""

func test_burrows_up_beside_you() -> String:
	_reset()
	var m := _befriended(-8, -8)
	player.position = _at(8, 8)
	mm.tick(DT)
	if not m.catch_up(mm.ctx): return "found no spot beside the player"
	var d := m.body.pos.distance_to(player.position)
	if d > 3.5: return "came up %.1f blocks away" % d
	if m.body.blocked_at(m.body.pos): return "came up inside a block"
	return ""

func test_your_hits_never_count() -> String:
	_reset()
	var m := _befriended(2, 0)
	var hp: float = m.hp
	if mm.hit(m, 50.0, player.position, true): return "a befriended one died from your blow"
	if m.hp != hp or not m.alive() or m.trust != 100: return "your blow hurt it or cost trust"
	var a := mm.launch_arrow(player.eye_position(), Vector3(0, 0, 1), "player", 9.0)
	a.pos = m.body.pos + Vector3(0, 0.3, 0)
	mm.arrow_hits_mob(a)
	if m.hp != hp: return "your arrow hurt it"
	var wild := _moss(-3, 0)
	mm.hit(wild, 1.0, player.position, false)
	if mm.mobs.has(wild): return "a wild one you hit didn't burrow away"
	return ""

func test_never_despawns() -> String:
	_reset()
	var m := _befriended(2, 0)
	var wild := _moss(-2, 0)
	player.position = _at(0, 0) + Vector3(400, 0, 0)
	mm.spawner.despawn(mm)
	player.position = _at(0, 0)
	if not mm.mobs.has(m): return "the companion despawned"
	if mm.mobs.has(wild): return "a wild one 400 blocks away stayed"
	if mm.count(false) != 0: return "the companion counts toward the animal cap"
	return ""

func test_save_and_load() -> String:
	_reset()
	var m := _befriended(2, 1)
	m.pet_name = "Bramble"
	mm.companion_use(m, null, player.position)
	m.hp = 17.0
	var d: Dictionary = JSON.parse_string(JSON.stringify(m.save()))
	var n := mm.spawn("mossling", _at(-3, -3)) as Mossling
	n.restore(d)
	if not n.owned or n.pet_name != "Bramble" or n.following or n.fav != "APPLE" or n.trust != 100 or n.hp != 17.0:
		return "fields lost: %s" % d
	if n.stay_at.distance_to(m.stay_at) > 0.01: return "the stay spot was lost"
	var wd: Dictionary = JSON.parse_string(JSON.stringify(_moss(1, -2).save()))
	var w2 := mm.spawn("mossling", _at(-4, 3)) as Mossling
	w2.restore(wd)
	if w2.owned or w2.fav != String(wd.fav): return "a wild one came back wrong"
	return ""

func test_spawn_group_rules() -> String:
	var g := {}
	for gr in Data.tables.spawns.groups:
		if String(gr.name) == "mosslings":
			g = gr
	if g.is_empty(): return "no mosslings spawn group"
	if not bool(g.get("twilight", false)) or not Array(g.biomes).has("Forest"): return "rules missing: %s" % g
	_reset()
	_befriended(2, 0)
	_moss(-2, 0)
	if Spawner._count_own(g, mm) != 1: return "own cap counts %d, the companion shouldn't count" % Spawner._count_own(g, mm)
	return ""

func test_model() -> String:
	if not MobModel.has_model("mossling"): return "no mossling model in characters.json"
	return ""

## the name box: starts with its name, Enter keeps what you typed (tidied), blank keeps the old one;
## befriending opens it and sneak + empty hand on yours opens it again
func test_name_box() -> String:
	var PN: Script = load("res://ui/pet_name_screen.gd")
	if PN.clean("  Moss\nBud  ") != "MossBud": return "clean() kept a line break or edge spaces: '%s'" % PN.clean("  Moss\nBud  ")
	if PN.clean("abcdefghijklmnopqrstuvwxyz").length() != 20: return "names aren't capped at 20"
	var box: Control = PN.new()
	var pet := PetFake.new()
	var closed := [0]
	box.close_requested.connect(func() -> void: closed[0] += 1)
	box.open(pet)
	var starts: String = box.field.text
	box.field.text = "  Sprout "
	box.confirm()
	var named := pet.pet_name
	box.open(pet)
	box.field.text = "   "
	box.confirm()
	var kept := pet.pet_name
	box.free()
	if starts != "Pip": return "the box didn't start with its name (%s)" % starts
	if named != "Sprout": return "Enter didn't name it Sprout (%s)" % named
	if kept != "Sprout": return "a blank name replaced it (%s)" % kept
	if closed[0] != 2: return "the box didn't close after OK (%d)" % closed[0]
	if not toasts.any(func(t): return t.contains("Sprout it is")): return "no toast for the new name"
	var ui := FileAccess.get_file_as_string("res://ui/ui_root.gd")
	if ui.find("_listen(\"mossling_befriended\", open_pet_name)") < 0 or ui.find("_listen(\"pet_rename\"") < 0:
		return "UIRoot doesn't open the box on befriend / rename"
	if FileAccess.get_file_as_string("res://entities/mossling.gd").find("\"mob\": self") < 0: return "befriending doesn't say which Mossling"
	if FileAccess.get_file_as_string("res://player/interaction.gd").find("\"pet_rename\"") < 0: return "sneak + empty hand doesn't rename"
	if ui.find("pouch_requested.connect(_open_pouch)") < 0: return "UIRoot doesn't open the pouch from the card"
	return ""

## sneak + empty hand opens the card: bond 1 shows how the bond stands and no Pouch; bond 2 has the Pouch button
func test_companion_card() -> String:
	_reset()
	var m := _befriended(2, 0)
	var box: Control = load("res://ui/pet_name_screen.gd").new()
	var inv := Inventory.new()
	box.open(m, true, inv)
	var b1_pouch: bool = box.pouch.visible
	var b1_text: String = box.bond_line.text
	var b1_title: String = box.title.text
	m.bond_xp = Mossling.BOND_2 + (Mossling.BOND_3 - Mossling.BOND_2) * 0.4
	box.open(m, true, inv)
	var b2_pouch: bool = box.pouch.visible
	var b2_text: String = box.bond_line.text
	box.open(m)
	var plain_pouch: bool = box.pouch.visible
	var asked := [0]
	box.pouch_requested.connect(func() -> void: asked[0] += 1)
	box.open(m, true, inv)
	box.open_pouch()
	box.free()
	var win: Dictionary = m.pouch_window()
	if b1_pouch: return "the Pouch button shows at bond 1"
	if not b1_text.begins_with("Bond 1 of 3") or b1_text.find("pouch") < 0: return "bond 1 line: %s" % b1_text
	if b1_title != m.pet_name: return "the card's title isn't its name (%s)" % b1_title
	if not b2_pouch: return "no Pouch button at bond 2"
	if not b2_text.begins_with("Bond 2 of 3, 40% to 3"): return "bond 2 line: %s" % b2_text
	if plain_pouch: return "the befriend box shows a Pouch button"
	if asked[0] != 1: return "the Pouch button didn't ask for the window"
	if (win.slots as Array).size() != 9 or String(win.title).find("pouch") < 0: return "pouch window: %s" % win
	return ""

func test_bites_a_monster_that_hit_you() -> String:
	_reset()
	var m := _befriended(-2, 3)
	var z := mm.spawn("zombie", _at(1, 3))
	if z == null: return "no zombie"
	mm.last_attacker = z
	mm.last_attacker_ms = Time.get_ticks_msec()
	_run(4.0, func(): return not z.alive() or z.hp < 20.0)
	if z.alive() and z.hp >= 20.0: return "it never bit the zombie (at %s, zombie at %s)" % [m.body.pos, z.body.pos]
	if m.downed: return "a single zombie downed it in 4 s"
	return ""

func test_never_an_animal_or_a_boss() -> String:
	_reset()
	var m := _befriended(-2, 3)
	var pig := mm.spawn("pig", _at(0, 3))
	mm.last_struck = pig
	mm.last_struck_ms = Time.get_ticks_msec()
	mm.tick(DT)
	if m.pick_foe(mm.ctx) != null: return "it picked a pig"
	var z := mm.spawn("zombie", _at(1, 4))
	z.def = z.def.duplicate()
	z.def.boss = true
	mm.last_struck = z
	if m.pick_foe(mm.ctx) != null: return "it went for a boss"
	if m._bark_cd <= 0.0: return "no warning bark at the boss"
	return ""

func test_downed_then_back_by_your_bed() -> String:
	_reset()
	var tod := Game.time_of_day
	var m := _befriended(3, 3)
	Game.time_of_day = 0.7
	m.take_hit(100.0, _at(4, 3))
	var bad := ""
	if not m.downed or m.visible or not m.hit_boxes().is_empty(): bad = "not downed and hidden"
	elif not toasts.any(func(t): return t.find("resting at home") >= 0): bad = "no resting toast"
	elif not m.alive() or not mm.mobs.has(m): bad = "a downed one was removed or killed"
	if bad == "":
		var d: Dictionary = JSON.parse_string(JSON.stringify(m.save()))
		var n := mm.spawn("mossling", _at(-3, -3)) as Mossling
		n.restore(d)
		if not n.downed: bad = "downed wasn't saved"
		mm.remove(n)
	if bad == "":
		mm.tick(DT)
		Game.time_of_day = 0.9
		mm.tick(DT)
		if not m.downed: bad = "back before morning"
	if bad == "":
		Game.time_of_day = 0.05
		mm.tick(DT)
		Game.time_of_day = 0.3
		mm.tick(DT)
		if m.downed or not m.visible: bad = "not back the next morning"
		elif m.hp != m.max_hp * 0.5: bad = "back with %.1f HP, not half" % m.hp
		elif m.body.pos.distance_to(player.position) > 2.5: bad = "not back by the bed (player spot)"
	Game.time_of_day = tod
	return bad

func _drop(id: int, at: Vector3, age := 5.0) -> Dictionary:
	var b := VoxelBody.new(world, 0.125, 0.25)
	b.pos = at
	return {"stack": {"id": id, "count": 1}, "body": b, "age": age, "delay": 0.0}

func test_bond_levels_and_pouch() -> String:
	if Mossling.bond_for(0.0) != 1 or Mossling.bond_for(Mossling.BOND_2) != 2 or Mossling.bond_for(Mossling.BOND_3 + 1.0) != 3:
		return "bond thresholds are off"
	_reset()
	var m := _befriended(2, 0)
	player.sneaking = true
	var r := mm.companion_use(m, null, player.position)
	if r.has("open"): return "the pouch opened at bond 1"
	m.add_bond(Mossling.BOND_2)
	if not toasts.any(func(t): return t.find("bond grew") >= 0): return "no toast when the bond grew"
	r = mm.companion_use(m, null, player.position)
	player.sneaking = false
	if String(r.get("open", "")) != "chest" or (r.data.slots as Array).size() != 9: return "no 9-slot pouch at bond 2: %s" % r
	if String(r.data.title).find("pouch") < 0: return "pouch title: %s" % r.data.title
	if not m.following: return "opening the pouch toggled follow/stay"
	(r.data.slots as Array)[0] = {"id": 101, "count": 7}
	var d: Dictionary = JSON.parse_string(JSON.stringify(m.save()))
	var n := mm.spawn("mossling", _at(-3, -3)) as Mossling
	n.restore(d)
	if n.bond() != 2 or n.pouch.size() < 1 or n.pouch[0] == null or int(n.pouch[0].count) != 7: return "bond or pouch lost on save: %s" % d
	return ""

func test_fetches_and_tosses() -> String:
	_reset()
	var src := FakeDrops.new()
	mm.drop_source = src
	var m := _befriended(0, 3)
	m.bond_xp = Mossling.BOND_2
	player.position = _at(-5, -5)
	var fresh := _drop(101, _at(3, 3), 1.0)
	var arrow := _drop(int(Data.item_ids.ARROW), _at(3, 4))
	src.drops = [fresh, arrow]
	mm.tick(DT)
	if m.find_fetch(mm.ctx) != null: return "it went for a fresh drop or an arrow"
	var coal := _drop(101, _at(3, 2))
	src.drops.append(coal)
	var z := mm.spawn("zombie", _at(1, 6))
	if m.find_fetch(mm.ctx) != null: return "it fetched with a monster close by"
	mm.remove(z)
	m._scan_t = 0.0
	var got := _run(6.0, func(): return coal.body.vel.y > 1.0)
	if not got: return "it never flicked the coal (at %s, coal at %s)" % [m.body.pos, coal.body.pos]
	# the arc lands at your feet: drops fall at 18 blocks/s² for 0.6 s
	var t := 0.6
	var land: Vector3 = coal.body.pos + coal.body.vel * t + Vector3(0, -9.0 * t * t, 0)
	if Vector2(land.x - player.position.x, land.z - player.position.z).length() > 0.3: return "the toss lands %s, not at %s" % [land, player.position]
	return ""

func test_finds() -> String:
	var sum := 0.0
	for f in Mossling.FINDS:
		sum += float(f[3])
		if int(Data.item_ids.get(String(f[0]), -1)) <= 0: return "unknown find %s" % f[0]
	if absf(sum - 1.0) > 0.001: return "find weights add up to %.3f" % sum
	if String(Mossling.pick_find(0.0)[0]) != "SEEDS" or String(Mossling.pick_find(0.999)[0]) != "AMBER": return "find picks are off"
	return ""

## told to stay it sits down; following, it's up and walking after you
func test_sits_when_it_stays() -> String:
	_reset()
	var m := _befriended(-1, 1)
	m.following = false
	m.stay_at = m.body.pos
	for i in 90: mm.tick(DT)
	if m.pose_sit < 1.0: return "told to stay, it doesn't sit"
	if m.pose_happy < 1.0: return "you're beside it and it isn't glad"
	m.following = true
	player.position += Vector3(6, 0, 0)
	for i in 60: mm.tick(DT)
	var up: bool = m.pose_sit == 0.0
	player.position -= Vector3(6, 0, 0)
	if not up: return "it follows you sitting down"
	return ""

## the daily find: it digs first (DIG_TIME), and only then does the find come up
func test_digs_before_a_find() -> String:
	_reset()
	var m := _befriended(-1, 1)
	m.bond_xp = Mossling.BOND_3
	world.set_block(floori(m.body.pos.x), floori(m.body.pos.y) - 1, floori(m.body.pos.z), Blocks.GRASS)
	for i in 30: mm.tick(DT)
	m._find_ready = true
	toasts.clear()
	var found := func() -> bool: return toasts.any(func(x): return String(x).find("dug up") >= 0)
	var dug := false
	for i in int(Mossling.DIG_TIME / DT * 0.6):
		mm.tick(DT)
		dug = dug or m.pose_dig > 0.0
	if not dug: return "it doesn't dig for its find"
	if found.call(): return "the find came up before it had dug"
	for i in int(Mossling.DIG_TIME / DT): mm.tick(DT)
	if not found.call(): return "it dug, and nothing came up"
	return ""

func test_growls_at_a_trap() -> String:
	_reset()
	var plate := int(Data.block_ids.PRESSURE_PLATE)
	world.set_block(c.x + 3, c.y + 1, c.z, plate)
	var m := _befriended(-1, 1)
	m.bond_xp = Mossling.BOND_3
	m._scan_t = 0.0
	mm.tick(DT)
	var ok: bool = m._growl_t > 0.0
	var toast := toasts.any(func(t): return t.find("growls") >= 0)
	world.set_block(c.x + 3, c.y + 1, c.z, Blocks.AIR)
	if not ok: return "no growl at a pressure plate 3 blocks away"
	if not toast: return "no toast the first time"
	return ""

func test_goes_through_portals_with_you() -> String:
	_reset()
	var m := _befriended(2, 0)
	m.pet_name = "Fern"
	var far := _moss(9, 9)         # a wild one farther off
	var staying := _moss(-2, 0)
	var list := mm.take_travelers(player.position)
	if list.size() != 1 or mm.mobs.has(m): return "the following companion wasn't taken along (%d)" % list.size()
	if not mm.mobs.has(staying) or not mm.mobs.has(far): return "a wild one was taken along"
	mm.bring_travelers(list, _at(-5, 5))
	var back: Mossling = null
	for x in mm.mobs:
		if x.get("pet_name") == "Fern":
			back = x as Mossling
	if back == null: return "it didn't arrive"
	if not back.owned or back.trust != 100 or back.body.pos.distance_to(_at(-5, 5)) > 0.6: return "it arrived wrong: %s" % back.save()
	back.following = false
	if not mm.take_travelers(player.position).is_empty(): return "a staying companion came along"
	return ""

func test_zz_cleanup() -> String:
	mm.clear()
	mm.queue_free()
	world.shutdown()
	world.queue_free()
	player.free()
	Events.off("toast", _on_toast)
	Game.world_info = _saved_info
	Game.daylight = 1.0
	return ""
