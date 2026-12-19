import re
root = '/home/user/Voxelcraft-game/godot/'

def sub(path, old, new, count=1):
    p = root + path
    s = open(p).read()
    assert old in s, (path, old[:60])
    s = s.replace(old, new, count)
    open(p, 'w').write(s)

# ── Blocks constants ──
sub('world/blocks.gd', 'const BLOOM_LEAVES := 76\n',
    'const BLOOM_LEAVES := 76\nconst PRESSURE_PLATE := 81\nconst DART_WALL := 82\nconst CRACKED_BRICK := 83\n')

# ── Barrows: the trap hall ──
B = 'world/barrows.gd'
sub(B, 'const SHRINE := "shrine"\n', 'const SHRINE := "shrine"\nconst TRAP := "trap"\n')
sub(B, 'const COBBLE_SLAB := 54\n', 'const COBBLE_SLAB := 54\nconst LADDER := 62\nconst PRESSURE_PLATE := 81\nconst DART_WALL := 82\nconst CRACKED_BRICK := 83\n')
# floor 1 may deal a trap hall; floor 2 always has one
sub(B, '	var deal: Array = [STORE] if f == 0 else [GUARD]\n	var pool: Array = [GUARD, GUARD, LIBRARY, CRYPT, FLOODED, SHRINE] if f == 0 else [CRYPT, CRYPT, LIBRARY, FLOODED, SHRINE, STORE, GUARD]',
    '	var deal: Array = [STORE] if f == 0 else [GUARD, TRAP]\n	var pool: Array = [GUARD, GUARD, LIBRARY, CRYPT, FLOODED, SHRINE, TRAP] if f == 0 else [CRYPT, CRYPT, LIBRARY, FLOODED, SHRINE, STORE, GUARD]')
sub(B, '	# room types: floor 1 always has a storeroom, floor 2 always a guard room; then a seeded deal',
    '	# room types: floor 1 always has a storeroom, floor 2 always a guard room and a trap hall; then a seeded deal')
sub(B, '	var big := type in [LANDING, STAIR, FLOODED, SHRINE]', '	var big := type in [LANDING, STAIR, FLOODED, SHRINE, TRAP]')
# trap halls are always lit: a trap should be fair to spot
sub(B, 'room.type in [SHRINE, LANDING, STAIR] or h.call(0) < 0.5)', 'room.type in [SHRINE, LANDING, STAIR, TRAP] or h.call(0) < 0.5)')
sub(B, '''		LANDING:
			c.put(x1, y, z1, COBBLE_SLAB)''', '''		TRAP:
			_trap_hall(c, room, f, y)
		LANDING:
			c.put(x1, y, z1, COBBLE_SLAB)''')
sub(B, '''## a spiral stair round a centre pillar''', '''## a trap hall (9 or 11 wide): two dart lines across the walk lines, each a raised plate with a dart wall in the
## side wall that faces it (holes at chest height), and a cracked floor west of the middle over a 3-deep pit with
## a ladder up its east side (the ladder's top shows in the floor: a clue for those who look)
func _trap_hall(c, room: Dictionary, f: int, y: int) -> void:
	var cx: int = room.cx
	var cz: int = room.cz
	# the east-west walk line: a plate east of the middle; its dart wall in the north wall shoots south (facing 0)
	c.put(cx + 2, y, cz, PRESSURE_PLATE)
	c.put(cx + 2, y + 1, room.z0 - 1, DART_WALL, 0)
	# the north-south walk line: a plate north of the middle; its dart wall in the east wall shoots west (facing 1)
	c.put(cx, y, cz - 2, PRESSURE_PLATE)
	c.put(room.x1 + 1, y + 1, cz - 2, DART_WALL, 1)
	# the cracked floor and the pit under it
	var px0 := maxi(room.x0 + 1, cx - 4)
	var px1 := cx - 2
	_solid(c, px0 - 1, y - 5, cz - 2, px1 + 1, y - 2, cz + 2, f)
	_fill(c, px0, y - 4, cz - 1, px1, y - 2, cz + 1, AIR)
	_fill(c, px0, y - 1, cz - 1, px1, y - 1, cz + 1, CRACKED_BRICK)
	for yy in range(y - 4, y):
		c.put(px1, yy, cz + 1, LADDER, 1)   # against the pit's east wall


## a spiral stair round a centre pillar''')

# ── BarrowManager: a slime waits in a trap hall's pit ──
M = 'world/barrow_manager.gd'
sub(M, '## - a shrine heals the player to full once, and again only after they\'ve been far away.\n',
    '## - a shrine heals the player to full once, and again only after they\'ve been far away;\n## - when a trap hall\'s cracked floor starts to give way (Traps: "trap_sprung"), a slime appears in the pit below.\n')
sub(M, '''func setup(m: Node) -> void:
	main = m
	load_dict(Game.world_info.get("barrows", {}))
''', '''func setup(m: Node) -> void:
	main = m
	load_dict(Game.world_info.get("barrows", {}))
	Events.on("trap_sprung", _on_trap_sprung)


func _exit_tree() -> void:
	Events.off("trap_sprung", _on_trap_sprung)


## a cracked floor giving way in a trap hall: the pit's slime, once per Barrow room (not on Peaceful)
func _on_trap_sprung(d: Dictionary) -> void:
	if String(d.get("kind", "")) != "floor" or main == null or main.world == null:
		return
	var gen: WorldGen = main.world.gen
	if gen.gen_version < 2 or gen.structures == null or (main.dims != null and main.dims.dim != Dims.OVER):
		return
	var q: Vector3i = d.pos
	for b: Dictionary in gen.structures.barrows.barrows_near(q.x, q.z, q.x + 1, q.z + 1):
		for f in b.floors.size():
			var fl: Dictionary = b.floors[f]
			if q.y != int(fl.y) - 1:
				continue
			for i in fl.rooms.size():
				var room: Dictionary = fl.rooms[i]
				if room.type != Barrows.TRAP or q.x < room.x0 or q.x > room.x1 or q.z < room.z0 or q.z > room.z1:
					continue
				var key := room_key(b, f, i) + ",pit"
				if spawned.has(key):
					return
				spawned[key] = true
				if Game.difficulty() != "peaceful" and main.mobs != null:
					main.mobs.spawn("slime", Vector3(room.cx - 3 + 0.5, fl.y - 4, room.cz + 0.5))
				return
''')

# ── Arrow: a trap's dart hits the player and creatures alike ──
A = 'entities/arrow.gd'
sub(A, '''		if owner_kind == "mob":
			if mm.arrow_hits_player(self):
				return false
		elif mm.arrow_hits_mob(self):
			return false''', '''		if owner_kind != "player" and mm.arrow_hits_player(self):
			return false
		if owner_kind != "mob" and mm.arrow_hits_mob(self):
			return false''')

sub('entities/mob_manager.gd', '"cause": "An arrow got you.", "from": a.pos - a.vel.normalized()}',
    '"cause": "A dart trap got you." if a.owner_kind == "trap" else "An arrow got you.", "from": a.pos - a.vel.normalized()}')
sub('main.gd', 'var barrows: BarrowManager = null    # the Barrows\' guards and shrines (world gen 2)\n',
    'var barrows: BarrowManager = null    # the Barrows\' guards and shrines (world gen 2)\nvar traps: Traps = null              # pressure plates, dart walls and crumbling floors\n')
sub('main.gd', '	barrows.setup(self)\n', '	barrows.setup(self)\n	traps = Traps.new()\n	add_child(traps)\n	traps.setup(self)\n')
sub('world/dimensions.gd', '	main.sim.clear()\n', '	main.sim.clear()\n	if main.traps != null:\n		main.traps.clear()\n')
