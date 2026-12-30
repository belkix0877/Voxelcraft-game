class_name BlockEntities
extends Node
## Blocks that hold things: furnaces (keep smelting while you're away, light up while burning) and chests.
## Keyed by block position. Breaking the block spills what it held as dropped items.

const CHEST_SIZE := 27

var world: VoxelWorld
var furnaces := {}     # Vector3i -> Crafting.new_furnace() dictionary
var chests := {}       # Vector3i -> {"slots": Array[27]}
var _tick_t := 0.0
var lent := {}         # a friend looks into it (net/goods.gd): meanwhile their game keeps it burning

func setup(w: VoxelWorld) -> void:
	world = w
	Events.on("block_changed", _on_block_changed)

func _exit_tree() -> void:
	Events.off("block_changed", _on_block_changed)

func furnace_at(p: Vector3i) -> Dictionary:
	if not furnaces.has(p):
		furnaces[p] = Crafting.new_furnace()
	return furnaces[p]

## the chest at p (made on first use). A structure chest carries a loot table in its meta (bits 2-5) until
## it is first opened: then it fills from that table and the bits are cleared.
func chest_at(p: Vector3i) -> Dictionary:
	if not chests.has(p):
		var c := _new_chest(p)
		StructureLoot.fill_from_meta(world, p, c.slots)
	return chests[p]

func _new_chest(p: Vector3i) -> Dictionary:
	var slots := []
	slots.resize(CHEST_SIZE)
	slots.fill(null)
	chests[p] = {"slots": slots}
	return chests[p]

static func is_furnace(id: int) -> bool:
	return id == Blocks.FURNACE or id == Blocks.FURNACE_LIT

func _on_block_changed(d: Dictionary) -> void:
	var p: Vector3i = d.pos
	var old := int(d.old)
	var id := int(d.id)
	if is_furnace(old) and not is_furnace(id) and furnaces.has(p):
		var f: Dictionary = furnaces[p]
		_spill(p, [f.input, f.fuel, f.output])
		furnaces.erase(p)
	if old == Blocks.CHEST and id != Blocks.CHEST and chests.has(p):
		_spill(p, chests[p].slots)
		chests.erase(p)

func _spill(p: Vector3i, stacks: Array) -> void:
	for s in stacks:
		if s == null: continue
		# the whole stack travels, so a gun keeps its magazine and attachments and a tool its wear
		var d := {"id": int(s.id), "count": int(s.count), "pos": Vector3(p) + Vector3(0.5, 0.5, 0.5), "stack": (s as Dictionary).duplicate(true)}
		if s.has("dur"): d.dur = int(s.dur)
		Events.emit_event("spawn_drop", d)

const AWAY_MAX := 1200.0

## furnaces tick 10 times a second; the block swaps between lit and unlit as the fire starts and stops
func _physics_process(dt: float) -> void:
	if world == null or not Game.simulating():
		return
	_tick_t += dt
	if _tick_t < 0.1:
		return
	var step := _tick_t
	_tick_t = 0.0
	for p: Vector3i in furnaces.keys():
		var f: Dictionary = furnaces[p]
		if not world.is_ready_at(p.x, p.z):
			# its chunk is unloaded: the time away is made up when you come back (up to 20 minutes)
			f["away"] = 0.0 if lent.has(p) else minf(float(f.get("away", 0.0)) + step, AWAY_MAX)
			continue
		var id := world.get_block(p.x, p.y, p.z)
		if not is_furnace(id):
			furnaces.erase(p)   # the block was replaced while its chunk was away
			continue
		if lent.has(p): continue
		var away := float(f.get("away", 0.0))
		if away > 0.0:
			f.erase("away")
			while away > 0.0:
				Crafting.tick_furnace(f, minf(0.5, away))
				away -= 0.5
		# an idle, empty furnace has nothing to do. Its entry stays: an open furnace screen holds this
		# same dictionary, and items put in it must reach the furnace that ticks.
		if f.input == null and f.fuel == null and f.burn <= 0.0 and id == Blocks.FURNACE:
			continue
		var burning := Crafting.tick_furnace(f, step)
		var want := Blocks.FURNACE_LIT if burning else Blocks.FURNACE
		if want != id:
			world.set_block(p.x, p.y, p.z, want, world.get_meta_at(p.x, p.y, p.z))

func clear() -> void:
	furnaces.clear()
	chests.clear()

# ── saving ──
static func _key(p: Vector3i) -> String:
	return "%d,%d,%d" % [p.x, p.y, p.z]

static func _pos(k: String) -> Vector3i:
	var a := k.split(",")
	return Vector3i(int(a[0]), int(a[1]), int(a[2]))

func save_data() -> Dictionary:
	var fs := {}
	for p in furnaces:
		var f: Dictionary = furnaces[p]
		fs[_key(p)] = {"input": f.input, "fuel": f.fuel, "output": f.output, "burn": f.burn, "burn_max": f.burn_max, "cook": f.cook}
	var cs := {}
	for p in chests:
		cs[_key(p)] = chests[p].slots
	return {"furnaces": fs, "chests": cs}

func load_data(d: Dictionary) -> void:
	clear()
	var fs: Dictionary = d.get("furnaces", {})
	for k in fs:
		var e: Dictionary = fs[k]
		var f := Crafting.new_furnace()
		f.input = Inventory._clean(e.get("input"))
		f.fuel = Inventory._clean(e.get("fuel"))
		f.output = Inventory._clean(e.get("output"))
		f.burn = float(e.get("burn", 0.0))
		f.burn_max = float(e.get("burn_max", 0.0))
		f.cook = float(e.get("cook", 0.0))
		furnaces[_pos(k)] = f
	var cs: Dictionary = d.get("chests", {})
	for k in cs:
		var src: Array = cs[k]
		var c := _new_chest(_pos(k))
		for i in min(src.size(), CHEST_SIZE):
			c.slots[i] = Inventory._clean(src[i])
