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
const FORWARD_PLUS_ONLY := ["res://world/water_ssr.gdshader"]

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
			if path in FORWARD_PLUS_ONLY and RenderingServer.get_current_rendering_method() == "gl_compatibility":
				print("  (%s doesn't compile on OpenGL; the game uses it on Forward+ only)" % path)
			else:
				bad.append(path)   # every shader of ours has uniforms (directly or from an include)
		elif path in FORWARD_PLUS_ONLY and RenderingServer.get_current_rendering_method() == "gl_compatibility":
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
