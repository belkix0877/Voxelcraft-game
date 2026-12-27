class_name Crafting
extends RefCounted
## Recipe matching and furnace smelting, ported from the web version (08_items.js).
## Recipes come from assets/data/recipes.json: shaped ({rows, key}) or shapeless ({items}); a key or item
## is one id or an Array of ids (a group such as "any planks"). "table" recipes need the 3×3 grid,
## "bench" recipes belong to the gunsmith bench (stage 3).

const COOK_TIME := 4.0

static func fits(want, id: int) -> bool:
	if want is Array:
		for w in want:
			if int(w) == id: return true
		return false
	return int(want) == id

## the result of a w×w crafting grid (Array of stacks/null, row by row): {"id", "count", "recipe"} or {}
## known: what this player has found (Inventory.known); a recipe marked "found" makes nothing without it. null: everything's known
static func match_recipe(grid: Array, w: int, station := "", known = []) -> Dictionary:
	if station == "bench":
		var fitted := fit_attachment(grid)
		if not fitted.is_empty():
			return fitted
	var min_x := w
	var min_y := w
	var max_x := -1
	var max_y := -1
	var present: Array = []
	for y in w:
		for x in w:
			var s = grid[y * w + x]
			if s != null:
				min_x = min(min_x, x); max_x = max(max_x, x)
				min_y = min(min_y, y); max_y = max(max_y, y)
				present.append(int(s.id))
	if max_x < 0:
		return {}
	var bw := max_x - min_x + 1
	var bh := max_y - min_y + 1
	for r in Data.recipes:
		if bool(r.get("bench", false)) != (station == "bench") or locked(r, known):
			continue
		if r.has("items"):
			var items: Array = r.items
			if items.size() != present.size():
				continue
			var left := present.duplicate()
			var ok := true
			for want in items:
				var k := -1
				for i in left.size():
					if fits(want, left[i]):
						k = i
						break
				if k < 0:
					ok = false
					break
				left.remove_at(k)
			if ok:
				return {"id": int(r.out[0]), "count": int(r.out[1]), "recipe": r}
			continue
		var rows: Array = r.rows
		var rh := rows.size()
		var rw := String(rows[0]).length()
		if rh != bh or rw != bw:
			continue
		for mirror in [false, true]:
			var ok := true
			for y in rh:
				if not ok: break
				var row := String(rows[y])
				for x in rw:
					var ch := row[rw - 1 - x if mirror else x]
					var s = grid[(min_y + y) * w + min_x + x]
					var id := int(s.id) if s != null else 0
					if ch == ".":
						if id != 0: ok = false
					elif id == 0 or not fits(r.key[ch], id):
						ok = false
					if not ok: break
			if ok:
				return {"id": int(r.out[0]), "count": int(r.out[1]), "recipe": r}
	return {}

## is this a recipe for something you must have found first, and haven't?
static func locked(r: Dictionary, known) -> bool:
	return known != null and bool(r.get("found", false)) and not (known as Array).has(int(r.out[0]))

static var _found := {}

## can this only be made once you've had one?
static func found_first(id: int) -> bool:
	if _found.is_empty():
		_found[0] = false
		for r in Data.recipes:
			if r.get("found", false): _found[int(r.out[0])] = true
	return _found.get(id, false)

## the gunsmith bench fits an attachment to a gun: a gun plus one attachment it doesn't have yet gives the
## same gun with it fitted (result has "stack": the modified gun). Guns.takes says what goes on what.
static func fit_attachment(grid: Array) -> Dictionary:
	var stacks := grid.filter(func(x): return x != null)
	if stacks.size() != 2:
		return {}
	var gun = null
	var att = null
	for st in stacks:
		if Guns.spec(int(st.id)).size() > 0:
			gun = st
		elif Items.info(int(st.id)).has("attach"):
			att = st
	if gun == null or att == null:
		return {}
	var k := String(Items.info(int(att.id)).attach)
	var have: Array = gun.get("att", [])
	if have.has(k) or not Guns.takes(int(gun.id), int(att.id)):
		return {}
	var out: Dictionary = (gun as Dictionary).duplicate(true)
	out.count = 1
	# a gun with no "mag" yet counts as full at its current size: write that down first, or a bigger
	# magazine would fill itself for free (QA 1.0.6)
	out.mag = Guns.mag_of(gun)
	var list: Array = have.duplicate()
	list.append(k)
	out.att = list
	return {"id": int(gun.id), "count": 1, "stack": out}

## the stack a crafting result gives (a fitted gun keeps its magazine and attachments)
static func result_stack(r: Dictionary) -> Dictionary:
	if r.has("stack"):
		return (r.stack as Dictionary).duplicate(true)
	return Items.mk_stack(int(r.id), int(r.count))

## uses up one item from every filled grid cell (after taking the result)
static func consume_grid(grid: Array) -> void:
	for i in grid.size():
		var s = grid[i]
		if s == null: continue
		s.count = int(s.count) - 1
		if int(s.count) <= 0:
			# a bucket of something gives the bucket back
			var empties := int(Items.info(int(s.id)).get("empties", 0))
			grid[i] = Items.mk_stack(empties) if empties > 0 else null

## what goes in each cell of a w×w grid for a recipe (an id, an Array group, or null); [] if it doesn't fit
static func recipe_layout(r: Dictionary, w: int) -> Array:
	if bool(r.get("table", false)) and w < 3:
		return []
	var cells := []
	cells.resize(w * w)
	cells.fill(null)
	if r.has("rows"):
		var rows: Array = r.rows
		for y in rows.size():
			var row := String(rows[y])
			for x in row.length():
				if row[x] != ".":
					cells[y * w + x] = r.key[row[x]]
	else:
		var items: Array = r.items
		for k in items.size():
			cells[(k / 2) * w + (k % 2)] = items[k]
	return cells

## can the inventory supply every ingredient of this recipe for a w×w grid?
static func can_craft(r: Dictionary, inv: Inventory, w: int) -> bool:
	var cells := recipe_layout(r, w)
	if cells.is_empty():
		return false
	var need := {}
	for c in cells:
		if c == null: continue
		var k := JSON.stringify(c)
		need[k] = int(need.get(k, 0)) + 1
	for k in need:
		if inv.count(JSON.parse_string(k)) < int(need[k]):
			return false
	return true

## recipes that can be made in a w×w grid (recipe book), in data order; with_table also lists the ones
## that need a workbench (the inventory's book shows them, marked as needing one)
static func recipes_for(w: int, station := "", with_table := false) -> Array:
	var out := []
	for r in Data.recipes:
		if bool(r.get("bench", false)) != (station == "bench"):
			continue
		if bool(r.get("table", false)) and w < 3 and not with_table:
			continue
		out.append(r)
	return out

static func first_id(want) -> int:
	return int(want[0]) if want is Array else int(want)

# ── furnaces ──
static func new_furnace() -> Dictionary:
	return {"input": null, "fuel": null, "output": null, "burn": 0.0, "burn_max": 0.0, "cook": 0.0}

static func smelt_result(id: int) -> int:
	return int(Data.smelting.get(id, 0))

## advances a furnace by dt seconds; returns true while it is burning
static func tick_furnace(f: Dictionary, dt: float) -> bool:
	var res := smelt_result(int(f.input.id)) if f.input != null else 0
	var out = f.output
	var can_smelt := res > 0 and (out == null or (int(out.id) == res and int(out.count) < Items.max_stack(res)))
	if f.burn > 0.0:
		f.burn = max(0.0, f.burn - dt)
	if f.burn <= 0.0 and can_smelt and f.fuel != null and Items.fuel_of(int(f.fuel.id)) > 0.0:
		f.burn = Items.fuel_of(int(f.fuel.id))
		f.burn_max = f.burn
		var empties := int(Items.info(int(f.fuel.id)).get("empties", 0))
		f.fuel.count = int(f.fuel.count) - 1
		if int(f.fuel.count) <= 0:
			f.fuel = Items.mk_stack(empties) if empties > 0 else null
	if f.burn > 0.0 and can_smelt:
		f.cook += dt
		if f.cook >= COOK_TIME:
			f.cook = 0.0
			f.input.count = int(f.input.count) - 1
			if int(f.input.count) <= 0:
				f.input = null
			if f.output != null:
				f.output.count = int(f.output.count) + 1
			else:
				f.output = Items.mk_stack(res, 1)
	else:
		f.cook = max(0.0, f.cook - dt * 2.0)
	return f.burn > 0.0
