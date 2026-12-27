extends RefCounted
## The maps lie under snow where the land does (world/map_snow.gd): the warmth they go by is the land's own, nothing is
## worked out again while you stand still, and there is no winter outside the Overworld. And one Esc closes the naming window.

class Gen extends WorldGen:
	func warmth_at(x: float, z: float) -> float: return x * 0.001 + z * 0.00001

class Land extends VoxelWorld:
	func _init() -> void: pass

var tree: SceneTree
var was: Seasons
var s: Seasons
var land: VoxelWorld

func setup(t: SceneTree) -> void:
	tree = t
	was = Seasons.current
	land = Land.new()
	land.gen = Gen.new(1)
	s = Seasons.new(land)
	Seasons.current = s

func _dot(m: MapSnow, x: int, z: int) -> float: return m._img.get_pixel(posmod(x, MapSnow.DOTS), posmod(z, MapSnow.DOTS)).r

func test_it_goes_by_the_lands_own_warmth() -> String:
	for across: float in [512.0, 1800.0, 5200.0]:
		var m := MapSnow.new()
		var mat := ShaderMaterial.new()
		for at: Vector2 in [Vector2(10, 20), Vector2(700, -40), Vector2(-5000, 3100)]:
			m.tell(mat, at, across, true)
			if m._dot * (MapSnow.DOTS - 2) < across: return "%d blocks across don't fit in %d dots of %d" % [across, MapSnow.DOTS, m._dot]
			for q: Vector2 in [Vector2.ZERO, Vector2(-across, across) * 0.5, Vector2(across, -across) * 0.5]:
				var d := ((at + q) / m._dot).floor()
				var own: float = land.gen.warmth_at((d.x + 0.5) * m._dot, (d.y + 0.5) * m._dot)
				if absf(_dot(m, int(d.x), int(d.y)) - own) > 0.001: return "across %d at %s: %s, the land has %s" % [across, at + q, _dot(m, int(d.x), int(d.y)), own]
	return ""

func test_no_work_while_nothing_changes() -> String:
	var m := MapSnow.new()
	var mat := ShaderMaterial.new()
	m.tell(mat, Vector2(5, 5), 512.0, true)
	var all := m.worked
	for i in 50: m.tell(mat, Vector2(5 + i * 0.3, 5), 512.0, true)
	if m.worked != all: return "%d dots worked out standing still" % (m.worked - all)
	m.tell(mat, Vector2(37, 5), 512.0, true)
	if m.worked - all != MapSnow.DOTS: return "a step of one dot worked out %d" % (m.worked - all)
	return ""

func test_the_year_of_both_halves() -> String:
	var m := MapSnow.new()
	var mat := ShaderMaterial.new()
	s.lies = [-0.8, 0.9]
	m.tell(mat, Vector2.ZERO, 512.0, true)
	if not Vector3(mat.get_shader_parameter("lies")).is_equal_approx(Vector3(-0.8, 0.9, 1)): return "told %s" % mat.get_shader_parameter("lies")
	m.tell(mat, Vector2.ZERO, 512.0, false)
	return "" if Vector3(mat.get_shader_parameter("lies")).z == 0.0 else "snow on the map of the Emberdeep"

func test_both_maps_can_draw_it() -> String:
	var big: Control = load("res://ui/map_screen.gd").MapCanvas.new()
	var small: Control = load("res://ui/minimap.gd").new()
	var out := ""
	for m: ShaderMaterial in [big.mat, small.mat]:
		var has := m.shader.get_shader_uniform_list().map(func(u: Dictionary) -> String: return u.name)
		for u: String in ["own_map", "own_size", "lies", "poles"]:
			if not has.has(u): out = "%s: no %s in its shader (does it compile?)" % ["the big map" if m == big.mat else "the minimap", u]
	big.free()
	small.free()
	return out

func test_one_esc_closes_the_naming_window() -> String:
	var box: Control = load("res://ui/pet_name_screen.gd").new()
	tree.root.add_child(box)
	var shut := [0]
	box.close_requested.connect(func() -> void: shut[0] += 1)
	box.open(null)
	box.field.grab_focus()
	await tree.process_frame
	var e := InputEventKey.new()
	e.keycode = KEY_ESCAPE
	e.physical_keycode = KEY_ESCAPE
	e.pressed = true
	tree.root.push_input(e)
	var out := "" if shut[0] == 1 else "asked to close %d times" % shut[0]
	box.queue_free()
	return out

func test_zz_cleanup() -> String:
	Seasons.current = was
	land.free()
	return ""
