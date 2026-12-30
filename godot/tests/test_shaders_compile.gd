extends RefCounted
## Every shader the game uses must compile. The headless test run uses Godot's dummy renderer, which compiles
## no shaders, so a broken shader used to pass the whole suite (8d: an early "return" in fragment() stopped
## the sharpen pass from compiling). Two guards:
##  - test_no_return_in_processor_functions runs everywhere: a text check for that mistake, over the .gdshader
##    files and the shaders written inside .gd files.
##  - test_shaders_compile runs only with a real renderer (a run without --headless): every shader file must
##    compile, which shows as its uniform list being filled in. Headless, it skips (and says so once).

const PROCESSORS := ["vertex", "fragment", "light", "start", "process", "sky", "fog"]
## shaders the game only uses on Forward+ (Vulkan, DirectX 12, Metal); on OpenGL their result is only printed
const FORWARD_PLUS_ONLY := ["res://world/water_ssr.gdshader", "res://world/puddle_mirror.gdshader"]

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_no_return_in_processor_functions() -> String:
	var sources := {}
	for path in _files("res://", [".gdshader", ".gdshaderinc"]):
		sources[path] = FileAccess.get_file_as_string(path)   # includes too: water_common holds fragment()
	for path in _files("res://", [".gd"]):
		var i := 0
		for code in _inline_shaders(FileAccess.get_file_as_string(path)):
			sources["%s (shader %d)" % [path, i]] = code
			i += 1
	if sources.size() < 15: return "found only %d shaders; the scan is broken" % sources.size()
	# the check itself: it must flag the 8d mistake and leave a return in a helper function alone
	var bad_sample := "shader_type canvas_item;\nvec3 f(vec3 c) { return c; }\nvoid fragment() {\n\tif (true) {\n\t\tCOLOR = vec4(1.0);\n\t\treturn;\n\t}\n}\n"
	if _return_in_processor(bad_sample) != "fragment": return "the check missed a return in fragment()"
	if _return_in_processor(bad_sample.replace("\t\treturn;\n", "")) != "": return "the check flagged a return in a helper"
	for name in sources:
		var fn := _return_in_processor(sources[name])
		if fn != "":
			return "%s: \"return\" inside %s(); Godot won't compile that, use if/else" % [name, fn]
	return ""

## the name of the first processor function (fragment, vertex, ...) that has a return in it, or ""
func _return_in_processor(source: String) -> String:
	var code := _strip_comments(source)
	var head := RegEx.create_from_string("void\\s+(%s)\\s*\\(\\s*\\)\\s*\\{" % "|".join(PROCESSORS))
	var ret := RegEx.create_from_string("\\breturn\\b")
	for m in head.search_all(code):
		if ret.search(_body(code, m.get_end() - 1)) != null:
			return m.get_string(1)
	return ""

## OpenGL in Godot 4.3 declares the depth and screen textures after a shader's own functions, so only fragment() itself may
## read them there. A helper that did kept the shader from compiling, with the effect simply missing: contact shading
## never showed on OpenGL, and the check below can't see it, because the uniforms are all known by then.
func test_no_helper_reads_the_depth() -> String:
	var hint := RegEx.create_from_string("uniform\\s+\\w+\\s+(\\w+)\\s*:[^;]*hint_(depth|screen|normal_roughness)_texture")
	var looked := 0
	for path in _files("res://", [".gdshader"]):
		if path in FORWARD_PLUS_ONLY: continue
		var bad := _helper_reads(FileAccess.get_file_as_string(path), hint)
		if bad != "": return "%s reads %s in a function of its own; OpenGL can't compile that (use a #define)" % [path, bad]
		looked += 1
	if looked < 10: return "looked at only %d shaders" % looked
	var sample := "uniform sampler2D deep : hint_depth_texture;\n#define D(uv) texture(deep, uv).r\nfloat f(vec2 p) { return texture(deep, p).r; }\nvoid fragment() { ALBEDO = vec3(D(UV)); }"
	if _helper_reads(sample, hint) != "deep": return "the check missed a helper that reads the depth"
	if _helper_reads(sample.replace("return texture(deep, p).r;", "return p.x;"), hint) != "": return "the check flagged fragment()"
	return ""

func _helper_reads(source: String, hint: RegEx) -> String:
	var code := _strip_comments(source)
	var start := RegEx.create_from_string("void\\s+fragment\\s*\\(").search(code)
	if start == null: return ""
	for m in hint.search_all(code):
		var word := RegEx.create_from_string("\\b%s\\b" % m.get_string(1))
		for line in code.substr(0, start.get_start()).split("\n"):
			if line.strip_edges().begins_with("#define") or line.contains("uniform "): continue
			if word.search(line) != null: return m.get_string(1)
	return ""

func test_shaders_compile() -> String:
	if DisplayServer.get_name() == "headless":
		print("  (test_shaders_compile skipped: headless runs compile no shaders; run without --headless to check)")
		return ""
	var bad := []
	for path in _files("res://", [".gdshader"]):
		var sh := load(path) as Shader
		if sh == null:
			bad.append(path + " (didn't load)")
		elif (sh.code.contains("uniform ") or sh.code.contains("#include")) and sh.get_shader_uniform_list().is_empty():
			if path in FORWARD_PLUS_ONLY and RenderingServer.get_rendering_device() == null:
				print("  (%s doesn't compile on OpenGL; the game uses it on Forward+ only)" % path)
			else:
				bad.append(path)   # every shader of ours has uniforms (directly or from an include)
		elif path in FORWARD_PLUS_ONLY and RenderingServer.get_rendering_device() == null:
			print("  (%s compiles on OpenGL too)" % path)
	return "" if bad.is_empty() else "didn't compile: %s" % ", ".join(bad)

# ── helpers ──
func _files(dir_path: String, exts: Array) -> Array:
	var out := []
	var d := DirAccess.open(dir_path)
	if d == null:
		return out
	for f in d.get_files():
		var base := f.trim_suffix(".remap")
		for e in exts:
			if base.ends_with(e):
				out.append(dir_path.path_join(base))
	for sub in d.get_directories():
		if not sub.begins_with(".") and sub != "addons":
			out.append_array(_files(dir_path.path_join(sub), exts))
	return out

## the triple-quoted strings in a script that hold a shader
func _inline_shaders(src: String) -> Array:
	var out := []
	var parts := src.split("\"\"\"")
	for i in range(1, parts.size(), 2):
		if parts[i].contains("shader_type"):
			out.append(parts[i])
	return out

func _strip_comments(code: String) -> String:
	var re := RegEx.create_from_string("/\\*[\\s\\S]*?\\*/|//[^\\n]*")
	return re.sub(code, "", true)

## the text between the brace at open_at and its matching closing brace
func _body(code: String, open_at: int) -> String:
	var depth := 0
	for i in range(open_at, code.length()):
		var ch := code[i]
		if ch == "{":
			depth += 1
		elif ch == "}":
			depth -= 1
			if depth == 0:
				return code.substr(open_at + 1, i - open_at - 1)
	return code.substr(open_at + 1)

## Chance and grain in the shaders are the game's own (world/dice.gdshaderinc). Lines that everybody passes round belong to
## somebody, and five of them had found their way in: this knows them by their numbers.
func test_no_borrowed_chance() -> String:
	const KNOWN := ["43758.5", "12.9898", "78.233", "311.7", "0.1031", "0.1030", "33.33", "31.32", "52.98291", "0.06711056", "0.00583715", "123.34", "456.21", "45.32"]
	var looked := 0
	for path in _files("res://", [".gdshader", ".gdshaderinc", ".gd"]):
		if path.begins_with("res://tests/"): continue
		var text := FileAccess.get_file_as_string(path)
		var codes: Array = [text] if not path.ends_with(".gd") else Array(_inline_shaders(text))
		for code: String in codes:
			looked += 1
			for k: String in KNOWN:
				if _strip_comments(code).contains(k): return "%s has %s in it, a number from somebody's published line; use world/dice.gdshaderinc" % [path, k]
	return "" if looked > 25 else "looked at only %d shaders" % looked
