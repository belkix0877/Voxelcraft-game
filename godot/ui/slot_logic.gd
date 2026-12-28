extends RefCounted
## The rules of an open container screen, with no rendering: what a click, shift-click, number key,
## double-click or drag does to the slots, the crafting grid and the item held on the cursor.
## The container screen draws this and feeds it mouse input; tests drive it directly.
##
## A slot is addressed by a ref Dictionary {"k": kind, "i": index}:
##   "inv" 0–35 (0–8 hotbar)   "armor" 0–3 (head, chest, legs, feet)   "grid" 0–w*w-1   "out" (crafting result)
##   "furnace" 0 input, 1 fuel, 2 output   "chest" 0–26   "pal" (creative palette, i = item id)   "trash"
## A stack is {id, count} plus "dur"; an empty slot is null (Items / Inventory rules).
##
## Every method that changes something returns true; the caller then calls inv.changed().

const FURNACE_KEYS := ["input", "fuel", "output"]
const SWAP_KINDS := ["inv", "armor", "grid", "chest", "furnace", "out", "pal"]
const LEFT := MOUSE_BUTTON_LEFT
const RIGHT := MOUSE_BUTTON_RIGHT

var kind := "inventory"          # inventory | table | furnace | chest
var inv: Inventory
var creative := false
var all_known := false           # creative, at a bench too: nothing has to be found first
var data := {}                   # furnace or chest Dictionary (shared with gameplay)
var w := 0                       # crafting grid width (0 = no grid)
var grid: Array = []
var cursor = null                # the stack held on the mouse
var result := {}                 # Crafting.match_recipe() of the grid, kept up to date
var book_recipe := {}            # the recipe the book laid out: refilled after each craft while ingredients last

# drag-spreading state
var dragging := false
var drag_button := 0
var drag_refs: Array = []
var _drag_cursor = null          # cursor as it was when the drag started
var _drag_before: Array = []     # each dragged slot as it was before the drag

func open(p_kind: String, p_inv: Inventory, p_creative := false, p_data := {}) -> void:
	kind = p_kind
	inv = p_inv
	creative = p_creative
	data = p_data if p_data != null else {}
	w = 3 if (kind == "table" or kind == "gunsmith") else (2 if kind == "inventory" and not creative else 0)
	grid = []
	grid.resize(w * w)
	grid.fill(null)
	cursor = null
	book_recipe = {}
	dragging = false
	drag_refs = []
	refresh_result()

static func ref(k: String, i := 0) -> Dictionary:
	return {"k": k, "i": i}

static func same_ref(a: Dictionary, b: Dictionary) -> bool:
	return String(a.get("k", "")) == String(b.get("k", "")) and int(a.get("i", 0)) == int(b.get("i", 0))

# ── reading and writing slots ──
func get_slot(r: Dictionary):
	var i := int(r.get("i", 0))
	match String(r.get("k", "")):
		"inv": return inv.slots[i]
		"armor": return inv.armor[i]
		"grid": return grid[i]
		"chest": return (data.slots as Array)[i]
		"furnace": return data.get(FURNACE_KEYS[i])
		"out":
			return {"id": int(result.id), "count": int(result.count)} if not result.is_empty() else null
		"pal": return Items.mk_stack(i, Items.max_stack(i))
	return null

func set_slot(r: Dictionary, s) -> void:
	if s != null and int(s.count) <= 0:
		s = null
	var i := int(r.get("i", 0))
	match String(r.get("k", "")):
		"inv": inv.slots[i] = s
		"armor": inv.armor[i] = s
		"grid":
			grid[i] = s
			book_recipe = {}   # the player arranged the grid by hand
			refresh_result()
		"chest": (data.slots as Array)[i] = s
		"furnace": data[FURNACE_KEYS[i]] = s

func refresh_result() -> void:
	result = Crafting.match_recipe(grid, w, station(), known()) if w > 0 else {}

## what the player has found, for the recipes that ask for it (null: everything, in creative)
func known():
	return null if all_known else inv.known

## which recipes this grid makes: the gunsmith bench has its own
func station() -> String:
	return "bench" if kind == "gunsmith" else ""

## can this stack be put into the slot? (armor only takes the matching piece, outputs take nothing)
func accepts(r: Dictionary, s) -> bool:
	if s == null:
		return true
	var k := String(r.get("k", ""))
	match k:
		"armor":
			var a: Dictionary = Items.info(int(s.id)).get("armor", {})
			return not a.is_empty() and int(a.get("slot", -1)) == int(r.get("i", 0))
		"furnace":
			var i := int(r.get("i", 0))
			if i == 2:
				return false
			if i == 1:
				return Items.fuel_of(int(s.id)) > 0.0
			return true
		"out", "pal":
			return false
		"chest":
			if data.get("satchel", false) and Items.info(int(s.id)).has("bag"):
				return false
			if data.has("only") and not Items.info(int(s.id)).has(data.only):      # (a creel: fish)
				return false
	return true

## the most of this stack's item that fits in the slot
func slot_limit(r: Dictionary, s) -> int:
	if String(r.get("k", "")) == "armor":
		return 1
	return Items.max_stack(int(s.id))

static func stackable(a, b) -> bool:
	return a != null and b != null and int(a.id) == int(b.id) and Items.max_stack(int(a.id)) > 1 \
		and not a.has("dur") and not b.has("dur")

static func copy_with(s: Dictionary, n: int) -> Dictionary:
	var c := s.duplicate(true)
	c.count = n
	return c

## the satchel whose window this is: it stays put while open (moving it copied its bag, so the window kept
## filling the old copy and the items were doubled — QA 1.0.6)
func locked(st) -> bool:
	return st is Dictionary and kind == "chest" and bool(data.get("satchel", false)) and st.get("bag") is Array \
		and is_same(st.bag, data.slots)

# ── clicks ──
## a plain left or right click on a slot (no shift); returns true if anything changed
func click(r: Dictionary, button: int) -> bool:
	var k := String(r.get("k", ""))
	if k == "pal":
		return _click_palette(int(r.i), button)
	if k == "trash":
		if cursor == null:
			return false
		cursor = null
		return true
	if k == "out":
		return take_result(false)
	var st = get_slot(r)
	if locked(st):
		return false
	var take_only := k == "furnace" and int(r.i) == 2
	if button == RIGHT:
		if cursor == null:
			if st == null:
				return false
			var half := int(ceil(int(st.count) / 2.0))
			cursor = copy_with(st, half)
			st.count = int(st.count) - half
			set_slot(r, st)
			return true
		if take_only:
			return _take_into_cursor(r, st)
		if not accepts(r, cursor):
			return false
		if st == null:
			set_slot(r, copy_with(cursor, 1))
			_cursor_less(1)
			return true
		if stackable(st, cursor):
			if int(st.count) >= slot_limit(r, st):
				return false
			st.count = int(st.count) + 1
			set_slot(r, st)
			_cursor_less(1)
			return true
		return _swap(r, st)
	# left
	if cursor == null:
		if st == null:
			return false
		cursor = st
		set_slot(r, null)
		return true
	if take_only:
		return _take_into_cursor(r, st)
	if not accepts(r, cursor):
		return false
	if st == null:
		var n: int = min(int(cursor.count), slot_limit(r, cursor))
		set_slot(r, copy_with(cursor, n))
		_cursor_less(n)
		return true
	if stackable(st, cursor):
		var room := slot_limit(r, st) - int(st.count)
		if room <= 0:
			return false
		var t: int = min(room, int(cursor.count))
		st.count = int(st.count) + t
		set_slot(r, st)
		_cursor_less(t)
		return true
	return _swap(r, st)

func _swap(r: Dictionary, st) -> bool:
	if int(cursor.count) > slot_limit(r, cursor):
		return false
	var held = cursor
	cursor = st
	set_slot(r, held)
	return true

## from a take-only slot: pick it all up, or top up a matching cursor stack
func _take_into_cursor(r: Dictionary, st) -> bool:
	if st == null:
		return false
	if cursor == null:
		cursor = st
		set_slot(r, null)
		return true
	if not stackable(cursor, st):
		return false
	var t: int = min(int(st.count), Items.max_stack(int(st.id)) - int(cursor.count))
	if t <= 0:
		return false
	cursor.count = int(cursor.count) + t
	st.count = int(st.count) - t
	set_slot(r, st)
	return true

func _cursor_less(n: int) -> void:
	cursor.count = int(cursor.count) - n
	if int(cursor.count) <= 0:
		cursor = null

## creative palette: left = a full stack, right = one more of it; clicking with something else held deletes it
func _click_palette(id: int, button: int) -> bool:
	if cursor != null and int(cursor.id) != id:
		cursor = null
		return true
	if cursor != null:
		var mx := Items.max_stack(id)
		if int(cursor.count) >= mx:
			if button == LEFT:
				cursor = null   # a second click on a full stack puts it back
				return true
			return false
		cursor.count = mx if button == LEFT else int(cursor.count) + 1
		return true
	cursor = Items.mk_stack(id, Items.max_stack(id) if button == LEFT else 1)
	return true

## take the crafting result onto the cursor (or, with all, craft as many as fit straight into the inventory)
func take_result(all: bool) -> bool:
	if result.is_empty():
		return false
	var id := int(result.id)
	var n := int(result.count)
	if all:
		var made := 0
		var items := 0
		for guard in 256:
			if result.is_empty() or int(result.id) != id or inv.room(id) < int(result.count):
				break
			var per := int(result.count)
			var left: int = move_into(Crafting.result_stack(result), inv.slots, _inv_order())
			if left > 0:
				break
			Crafting.consume_grid(grid)
			_refill_from_book()
			refresh_result()
			made += 1
			items += per
		if items > 0:
			_crafted(id, items)
		return made > 0
	if cursor == null:
		cursor = Crafting.result_stack(result)
	elif int(cursor.id) == id and Items.max_stack(id) > 1 and int(cursor.count) + n <= Items.max_stack(id) and not cursor.has("dur"):
		cursor.count = int(cursor.count) + n
	else:
		return false
	Crafting.consume_grid(grid)
	_refill_from_book()
	refresh_result()
	_crafted(id, n)
	return true

## "item_crafted" {id, count}: the Field Journal counts what you make
func _crafted(id: int, n: int) -> void:
	Events.emit_event("item_crafted", {"id": id, "count": n})

## once a craft empties a grid the book laid out, lay the same recipe out again if the inventory still has it
func _refill_from_book() -> void:
	if book_recipe.is_empty():
		return
	for s in grid:
		if s != null:
			return
	var r := book_recipe
	if not Crafting.can_craft(r, inv, w) or fill_recipe(r) != "":
		book_recipe = {}

# ── shift-click (quick move) ──
func shift_click(r: Dictionary) -> bool:
	var k := String(r.get("k", ""))
	if k == "out":
		return take_result(true)
	if k == "pal":
		var id := int(r.i)
		return move_into(Items.mk_stack(id, Items.max_stack(id)), inv.slots, _inv_order()) < Items.max_stack(id)
	if k == "trash":
		return false
	var st = get_slot(r)
	if st == null or locked(st):
		return false
	var before := int(st.count)
	var left := before
	if k == "inv":
		var i := int(r.i)
		var arm: Dictionary = Items.info(int(st.id)).get("armor", {})
		if kind == "inventory" and not creative and not arm.is_empty() and inv.armor[int(arm.slot)] == null:
			inv.armor[int(arm.slot)] = st
			set_slot(r, null)
			return true
		if kind == "furnace" and (Crafting.smelt_result(int(st.id)) > 0 or Items.fuel_of(int(st.id)) > 0.0):
			# smeltable things go in the top; fuel (or a log that can't fit on top) goes below
			if Crafting.smelt_result(int(st.id)) > 0 and accepts(ref("furnace", 0), st):
				left = _move_to_furnace(st, 0)
			if left == before and Items.fuel_of(int(st.id)) > 0.0:
				left = _move_to_furnace(st, 1)
		elif kind == "chest":
			if not accepts(ref("chest", 0), st):
				return false
			left = move_into(st, data.slots, range((data.slots as Array).size()))
		else:
			left = move_into(st, inv.slots, range(9, 36) if i < 9 else range(0, 9))
	else:
		# grid, armor, chest, furnace → the player's inventory
		left = move_into(st, inv.slots, _inv_order())
	if left == before:
		return false
	st.count = left
	set_slot(r, st if left > 0 else null)
	if k == "grid":
		refresh_result()
	return true

func _move_to_furnace(st: Dictionary, i: int) -> int:
	var key: String = FURNACE_KEYS[i]
	var cur = data.get(key)
	if cur == null:
		data[key] = st.duplicate(true)
		return 0
	if not stackable(cur, st):
		return int(st.count)
	var t: int = min(int(st.count), Items.max_stack(int(st.id)) - int(cur.count))
	cur.count = int(cur.count) + t
	return int(st.count) - t

## the order items go into the player's inventory: like a pickup (hotbar first)
static func _inv_order() -> Array:
	return range(0, 36)

## moves a stack into arr at the given indices: tops up matching stacks first, then empty slots.
## The stack passed in is not changed; returns how many did not fit.
static func move_into(st: Dictionary, arr: Array, idxs: Array) -> int:
	var n := int(st.count)
	var mx := Items.max_stack(int(st.id))
	if mx > 1 and not st.has("dur"):
		for i in idxs:
			if n <= 0: break
			var s = arr[i]
			if stackable(s, st) and int(s.count) < mx:
				var t: int = min(n, mx - int(s.count))
				s.count = int(s.count) + t
				n -= t
	for i in idxs:
		if n <= 0: break
		if arr[i] == null:
			var t: int = min(n, mx)
			arr[i] = copy_with(st, t)
			n -= t
	return n

# ── number keys and double-click ──
## swap the hovered slot with hotbar slot n (0–8)
func swap_hotbar(r: Dictionary, n: int) -> bool:
	var k := String(r.get("k", ""))
	if k == "inv" and int(r.i) == n:
		return false
	if not SWAP_KINDS.has(k):
		return false   # trade icons, the recipe book and the bin hold no real slot
	var hot = inv.slots[n]
	if locked(hot) or (k == "inv" and locked(get_slot(r))):
		return false
	if k == "out":
		if hot != null or result.is_empty():
			return false
		inv.slots[n] = Crafting.result_stack(result)
		Crafting.consume_grid(grid)
		_crafted(int(inv.slots[n].id), int(inv.slots[n].count))
		_refill_from_book()
		refresh_result()
		return true
	if k == "pal":
		inv.slots[n] = Items.mk_stack(int(r.i), Items.max_stack(int(r.i)))
		return true
	if k == "trash":
		return false
	var st = get_slot(r)
	if st == null and hot == null:
		return false
	if hot != null and (not accepts(r, hot) or int(hot.count) > slot_limit(r, hot)):
		return false
	inv.slots[n] = st
	set_slot(r, hot)
	return true

## double-click with a stack held: collect matching items from the container and inventory onto it
func gather() -> bool:
	if cursor == null or cursor.has("dur"):
		return false
	var mx := Items.max_stack(int(cursor.id))
	if mx <= 1 or int(cursor.count) >= mx:
		return false
	var got := false
	var pools: Array = []
	if kind == "chest":
		pools.append(data.slots)
	pools.append(inv.slots)
	# partial stacks first, so full stacks stay where they are when possible
	for pass_full in [false, true]:
		for arr in pools:
			for i in (arr as Array).size():
				if int(cursor.count) >= mx: break
				var s = arr[i]
				if not stackable(s, cursor):
					continue
				if (int(s.count) >= mx) != pass_full:
					continue
				var t: int = min(int(s.count), mx - int(cursor.count))
				cursor.count = int(cursor.count) + t
				s.count = int(s.count) - t
				if int(s.count) <= 0:
					arr[i] = null
				got = true
	return got

# ── drag spreading ──
## can the drag spread into this slot? (empty or the same item with room, and the slot takes it)
func drag_target_ok(r: Dictionary, held) -> bool:
	if held == null:
		return false
	var k := String(r.get("k", ""))
	if not (k in ["inv", "armor", "grid", "chest", "furnace"]):
		return false
	if not accepts(r, held):
		return false
	var st = _drag_slot_before(r) if dragging else get_slot(r)
	if st == null:
		return true
	return stackable(st, held) and int(st.count) < slot_limit(r, st)

func _drag_slot_before(r: Dictionary):
	for j in drag_refs.size():
		if same_ref(drag_refs[j], r):
			return _drag_before[j]
	return get_slot(r)

## press with a stack held on a slot it can go into: starts a drag (a click if the mouse never leaves the slot)
func drag_begin(r: Dictionary, button: int) -> bool:
	if cursor == null or not drag_target_ok(r, cursor):
		return false
	dragging = true
	drag_button = button
	drag_refs = []
	_drag_before = []
	_drag_cursor = cursor.duplicate(true)
	drag_add(r)
	return true

## the mouse moved onto another slot while the button is held
func drag_add(r: Dictionary) -> bool:
	if not dragging:
		return false
	for d in drag_refs:
		if same_ref(d, r):
			return false
	if not drag_target_ok(r, _drag_cursor):
		return false
	if drag_button == LEFT and drag_refs.size() >= int(_drag_cursor.count):
		return false  # every slot already gets at least one
	if drag_button == RIGHT and drag_refs.size() >= int(_drag_cursor.count):
		return false
	var b = get_slot(r)
	drag_refs.append(r)
	_drag_before.append(b.duplicate(true) if b != null else null)
	_apply_drag()
	return true

## re-spreads the held stack over the dragged slots, from how they were when the drag started
func _apply_drag() -> void:
	var total := int(_drag_cursor.count)
	var per := 1 if drag_button == RIGHT else int(total / max(1, drag_refs.size()))
	var left := total
	for j in drag_refs.size():
		var r: Dictionary = drag_refs[j]
		var before = _drag_before[j]
		var have := int(before.count) if before != null else 0
		var limit := slot_limit(r, _drag_cursor)
		var t: int = min(per, limit - have, left)
		t = max(t, 0)
		left -= t
		if have + t <= 0:
			set_slot(r, null)
		else:
			var s := copy_with(_drag_cursor, have + t)
			set_slot(r, s)
	cursor = copy_with(_drag_cursor, left) if left > 0 else null

func drag_end() -> void:
	dragging = false
	drag_refs = []
	_drag_before = []
	_drag_cursor = null

# ── recipe book ──
## returns the grid to the inventory, then lays out the recipe from the inventory (all = as many sets as possible).
## Returns "" on success, or why it could not ("table", "missing").
func fill_recipe(r: Dictionary, all := false) -> String:
	if w <= 0:
		return "table"
	var cells := Crafting.recipe_layout(r, w)
	if cells.is_empty():
		return "table"
	if Crafting.locked(r, known()):
		return "found"
	# clicking the recipe that is already laid out adds one more set
	var had := 0
	if not all and book_recipe == r:
		had = 64
		for i in cells.size():
			if cells[i] != null:
				had = mini(had, 0 if grid[i] == null else int(grid[i].count))
	for i in grid.size():
		if grid[i] != null:
			var left: int = move_into(grid[i], inv.slots, _inv_order())
			grid[i] = copy_with(grid[i], left) if left > 0 else null
	refresh_result()
	for s in grid:
		if s != null:
			return "missing"  # the inventory is full and the grid could not be cleared
	if not Crafting.can_craft(r, inv, w):
		return "missing"
	# the most sets the inventory (and a stack per cell) allows
	var most := 64
	var need := {}
	for c in cells:
		if c == null: continue
		var key := JSON.stringify(c)
		need[key] = int(need.get(key, 0)) + 1
	for key in need:
		most = min(most, int(inv.count(JSON.parse_string(key)) / int(need[key])))
	for c in cells:
		if c != null:
			most = min(most, Items.max_stack(Crafting.first_id(c)))
	most = max(most, 1)
	var sets := most if all else mini(1 + had, most)
	for n in sets:
		for i in cells.size():
			var want = cells[i]
			if want == null:
				continue
			# keep each cell to one kind of item, so "any planks" doesn't mix in one slot
			var have = grid[i]
			var pick = int(have.id) if have != null else want
			var got := inv.take(pick, 1)
			if got.is_empty():
				continue
			if have == null:
				grid[i] = Items.mk_stack(int(got[0]), 1)
			else:
				have.count = int(have.count) + 1
	# a cell can run out of its kind (3 oak and 5 birch planks for two tables): keep only whole sets in the
	# grid and put the rest back, so nothing is stranded there (crafting the result lays out the next set)
	var whole := 64
	for i in cells.size():
		if cells[i] != null:
			whole = mini(whole, 0 if grid[i] == null else int(grid[i].count))
	for i in cells.size():
		if cells[i] != null and grid[i] != null and int(grid[i].count) > whole:
			var extra := copy_with(grid[i], int(grid[i].count) - whole)
			grid[i].count = whole
			var left: int = move_into(extra, inv.slots, _inv_order())
			if left > 0:
				grid[i].count = int(grid[i].count) + left
		if grid[i] != null and int(grid[i].count) <= 0:
			grid[i] = null
	book_recipe = r
	refresh_result()
	return ""

# ── closing ──
## puts the crafting grid and the cursor back into the inventory; returns what didn't fit (to drop)
func return_items() -> Array:
	book_recipe = {}
	var overflow: Array = []
	var back: Array = []
	for i in grid.size():
		if grid[i] != null:
			back.append(grid[i])
			grid[i] = null
	if cursor != null:
		back.append(cursor)
		cursor = null
	for s in back:
		var rest = inv.add_stack(s)   # keeps every field of a non-stacking item
		if rest != null:
			overflow.append(rest)
	refresh_result()
	return overflow

## takes the stack (or one item) off the cursor to throw it
func drop_from_cursor(all: bool):
	if cursor == null:
		return null
	if all or int(cursor.count) <= 1:
		var s = cursor
		cursor = null
		return s
	cursor.count = int(cursor.count) - 1
	return copy_with(cursor, 1)

## takes the stack (or one item) out of a slot to throw it (Q while hovering)
func drop_from_slot(r: Dictionary, all: bool):
	var k := String(r.get("k", ""))
	if not (k in ["inv", "armor", "grid", "chest", "furnace"]):
		return null
	var st = get_slot(r)
	if st == null or locked(st):
		return null
	if all or int(st.count) <= 1:
		set_slot(r, null)
		return st
	st.count = int(st.count) - 1
	set_slot(r, st)
	return copy_with(st, 1)

# ── item categories (creative tabs) ──
static func category(id: int) -> String:
	if Data.is_block(id):
		return "blocks"
	var info: Dictionary = Items.info(id)
	if info.has("food"):
		return "food"
	if info.has("tool") or info.has("dmg") or info.has("armor") or info.has("attach") or info.has("dur") \
			or info.has("empties") or _is_combat_item(id):
		return "tools"
	if info.has("places"):
		return "blocks"
	return "materials"

static func _is_combat_item(id: int) -> bool:
	var guns: Dictionary = Data.tables.get("guns", {})
	for key in guns:
		if int(Data.item_ids.get(key, -1)) == id:
			return true
		if int(Data.item_ids.get(String((guns[key] as Dictionary).get("ammo", "")), -1)) == id:
			return true
	return id == int(Data.item_ids.get("ARROW", -1)) or id == int(Data.item_ids.get("BOW", -1)) \
		or id == int(Data.item_ids.get("SKATEBOARD", -1)) or id == int(Data.item_ids.get("BUCKET", -1))
