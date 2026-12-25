extends SceneTree
## houses as people really build them, put to Towns.home(): which are refused though they shouldn't be?
var w; var B; var T; var o := Vector3i(0, 100, 0); var ST; const D := 63; const PL := 9; const GL := 20; const LAD := 62; const TO := 38; const BED := 41
func put(x: int, y: int, z: int, id: int, m := 0) -> void: w.set_block(o.x + x, o.y + y, o.z + z, id, m)
func box(x0: int, y0: int, z0: int, x1: int, y1: int, z1: int, id: int) -> void:
	for y in range(y0, y1 + 1): for z in range(z0, z1 + 1): for x in range(x0, x1 + 1): put(x, y, z, id)
func door(x: int, y: int, z: int, side := 0) -> void: put(x, y, z, D, side); put(x, y + 1, z, D, side | 8 if ST.DOOR_TOP == 8 else side | ST.DOOR_TOP)
## a house of these outer sizes: floor at y0 - 1 is the ground, walls h high, a roof
func house(x: int, z: int, lx: int, lz: int, h := 3, y0 := 0) -> void:
	box(x, y0, z, x + lx - 1, y0 + h, z + lz - 1, PL); box(x + 1, y0, z + 1, x + lx - 2, y0 + h - 1, z + lz - 2, 0)
func clear() -> void: box(-14, 0, -14, 22, 14, 22, 0); box(-14, -6, -14, 22, -1, 22, 3)
var cases := {}
func _initialize() -> void:
	await process_frame
	root.get_node("Game").world_info = {"gen": 2}; T = load("res://world/towns.gd"); ST = load("res://world/structures.gd")
	w = load("res://world/world.gd").new(4242); w.render_distance = 4; root.add_child(w); var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 60000 and w.meshed_around(Vector3(4, 70, 4), 2).x < 25: w.update(Vector3(4, 70, 4), 50.0); await process_frame
	cases = {
	"the smallest, 5 x 5": func(): house(0, 0, 5, 5); door(2, 0, 0); put(1, 0, 1, TO); return [[1, 0, 3]],
	"a floor one step above the ground": func(): box(0, 0, 0, 6, 0, 6, PL); house(0, 0, 7, 7, 3, 1); door(3, 1, 0); put(1, 1, 1, TO); return [[1, 1, 5]],
	"the same, with a step before the door": func(): box(0, 0, 0, 6, 0, 6, PL); house(0, 0, 7, 7, 3, 1); door(3, 1, 0); put(3, 0, -1, 55); put(1, 1, 1, TO); return [[1, 1, 5]],
	"the same, a full block as step": func(): box(0, 0, 0, 6, 0, 6, PL); house(0, 0, 7, 7, 3, 1); door(3, 1, 0); put(3, 0, -1, PL); put(1, 1, 1, TO); return [[1, 1, 5]],
	"a roof that sticks out one": func(): house(0, 0, 7, 7); box(-1, 3, -1, 7, 3, 7, PL); door(3, 0, 0); put(1, 0, 1, TO); return [[1, 0, 5]],
	"a porch, four deep": func(): house(0, 0, 7, 7); box(0, 3, -4, 6, 3, -1, PL); door(3, 0, 0); put(1, 0, 1, TO); return [[1, 0, 5]],
	"a door in the side": func(): house(0, 0, 7, 7); door(6, 0, 3, 1); put(1, 0, 1, TO); return [[1, 0, 5]],
	"a bedroom behind an inside door": func(): house(0, 0, 11, 7); box(5, 0, 1, 5, 2, 5, PL); door(5, 0, 3, 1); door(2, 0, 0); put(1, 0, 1, TO); put(8, 0, 1, TO); return [[9, 0, 5]],
	"the same, a gap instead of the door": func(): house(0, 0, 11, 7); box(5, 0, 1, 5, 2, 5, PL); box(5, 0, 3, 5, 1, 3, 0); door(2, 0, 0); put(1, 0, 1, TO); return [[9, 0, 5]],
	"two floors, 7 x 7, a ladder": func(): house(0, 0, 7, 7, 7); box(1, 3, 1, 5, 3, 5, PL); box(1, 0, 1, 1, 3, 1, LAD); door(3, 0, 0); put(5, 0, 1, TO); return [[5, 4, 5]],
	"two floors, 9 x 9": func(): house(0, 0, 9, 9, 7); box(1, 3, 1, 7, 3, 7, PL); box(1, 0, 1, 1, 3, 1, LAD); door(4, 0, 0); put(7, 0, 1, TO); return [[5, 4, 5]],
	"one hall, 11 x 9, four high": func(): house(0, 0, 11, 9, 4); door(5, 0, 0); put(1, 0, 1, TO); return [[1, 0, 7]],
	"a pitched roof, 9 x 7": func():
		house(0, 0, 9, 7); box(1, 3, 1, 7, 3, 5, 0)
		for i in 4: box(0, 3 + i, i, 8, 3 + i, 6 - i, PL); box(1, 3 + i, i + 1, 7, 3 + i, 5 - i, 0)
		box(0, 6, 3, 8, 6, 3, PL); door(4, 0, 0); put(1, 0, 1, TO); return [[1, 0, 5]],
	"a bed in the cellar": func(): house(0, 0, 7, 7); box(1, -4, 1, 5, -2, 5, 0); box(1, -4, 1, 1, -1, 1, LAD); door(3, 0, 0); put(5, 0, 1, TO); put(5, -4, 1, TO); return [[5, -4, 5]],
	"two beds in one room": func(): house(0, 0, 7, 7); door(3, 0, 0); put(1, 0, 1, TO); return [[1, 0, 5], [5, 0, 5]],
	"six beds in the smallest": func(): house(0, 0, 5, 5); door(2, 0, 0); put(1, 0, 1, TO); return [[1, 0, 3], [2, 0, 3], [3, 0, 3], [1, 0, 2], [3, 0, 2], [3, 0, 1]],
	"dug into a hill, the door in its face": func(): box(-4, 0, 0, 12, 6, 12, 3); box(1, 0, 1, 5, 2, 5, 0); door(3, 0, 0); put(1, 0, 1, TO); return [[1, 0, 5]],
	"on a slope: the ground falls away": func(): box(0, 0, 0, 6, 0, 6, 3); house(0, 0, 7, 7, 3, 1); door(3, 1, 0); put(3, 0, -1, 3); box(-14, -1, -14, 22, -1, -3, 0); put(1, 1, 1, TO); return [[1, 1, 5]],
	"a fire lit in the furnace": func(): house(0, 0, 7, 7); door(3, 0, 0); put(1, 0, 1, TO); put(5, 0, 1, 23); return [[1, 0, 5]],
	"a garden: tilled ground before the door": func(): house(0, 0, 7, 7); box(-2, -1, -6, 8, -1, -1, 48); door(3, 0, 0); put(1, 0, 1, TO); return [[1, 0, 5]],
	# and these should be refused
	"NO: a hole in the wall": func(): house(0, 0, 7, 7); door(3, 0, 0); put(1, 0, 1, TO); put(0, 1, 3, 0); return [[1, 0, 5]],
	"NO: no light anywhere": func(): house(0, 0, 7, 7); door(3, 0, 0); return [[1, 0, 5]],
	"NO: a door into solid rock": func(): house(0, 0, 7, 7); box(0, 0, -8, 6, 5, -1, 3); door(3, 0, 0); put(1, 0, 1, TO); return [[1, 0, 5]],
	"NO: a door high up, onto nothing": func(): box(0, 0, 0, 6, 3, 6, PL); house(0, 0, 7, 7, 3, 4); door(3, 4, 0); put(1, 4, 1, TO); return [[1, 4, 5]],
	"NO: only an inside door, the house shut": func(): house(0, 0, 11, 7); box(5, 0, 1, 5, 2, 5, PL); door(5, 0, 3, 1); put(1, 0, 1, TO); put(8, 0, 1, TO); return [[9, 0, 5]]}
	for k in cases:
		clear(); var beds: Array = cases[k].call(); for b in beds: put(b[0], b[1], b[2], BED)
		var say := []
		for b in beds:
			var t0 := Time.get_ticks_usec(); var h: Dictionary = T.home(w, o + Vector3i(b[0], b[1], b[2]))
			say.append(("home" + ("" if h.prof == "" else " for a " + h.prof) + " door " + str(h.door - o)) if h.lacks == "" else "REFUSED, wants: " + String(h.lacks)); if b == beds[0]: say[0] += "  (%d us)" % (Time.get_ticks_usec() - t0)
		print("%-42s %s" % [k, " | ".join(say)])
	quit()
