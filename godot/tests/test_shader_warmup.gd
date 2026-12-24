extends RefCounted
## Stage 7g: shader pre-caching. While the loading screen is up, ShaderWarmup draws each material the game
## uses once (one per shader for ShaderMaterials), on its own kind of node (mesh, multimesh, canvas item),
## plus the shaders only later things use, and frees itself after a few frames.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _shader(kind: String) -> Shader:
	var sh := Shader.new()
	sh.code = "shader_type %s; void fragment() { COLOR = vec4(1.0); }" % kind if kind == "canvas_item" \
		else "shader_type spatial; void fragment() { ALBEDO = vec3(1.0); }"
	return sh

func _mat(sh: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func test_collects_each_shader_once_per_kind() -> String:
	var root := Node3D.new()
	tree.root.add_child(root)
	var sh_a := _shader("spatial")
	var a1 := MeshInstance3D.new()
	a1.mesh = BoxMesh.new()
	a1.material_override = _mat(sh_a)
	root.add_child(a1)
	var a2 := MeshInstance3D.new()           # another material on the same shader: drawn once
	a2.mesh = BoxMesh.new()
	a2.material_override = _mat(sh_a)
	a2.visible = false                       # hidden things count too (they'll show later)
	root.add_child(a2)
	var std := StandardMaterial3D.new()
	std.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.material = std
	b.mesh = bm
	root.add_child(b)
	var sh_p := _shader("spatial")
	var p := CPUParticles3D.new()            # drawn as a multimesh
	var pm := QuadMesh.new()
	pm.material = _mat(sh_p)
	p.mesh = pm
	p.emitting = false
	root.add_child(p)
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var r := ColorRect.new()
	r.material = _mat(_shader("canvas_item"))
	layer.add_child(r)
	var w := ShaderWarmup.new()
	w.gather(root)
	var err := ""
	if w.spatial.size() != 2: err = "expected 2 spatial materials (one per shader, plus the standard one), got %d" % w.spatial.size()
	elif not w.spatial.has(std): err = "the mesh's own surface material wasn't collected"
	elif w.multimesh.size() != 1 or (w.multimesh[0] as ShaderMaterial).shader != sh_p: err = "the particle material wasn't collected as a multimesh"
	elif w.canvas.size() != 1: err = "expected 1 canvas material, got %d" % w.canvas.size()
	if err == "":
		var before := w.spatial.size()
		w.add_extras()
		var shaders := w.spatial.map(func(m): return (m as ShaderMaterial).shader.resource_path if m is ShaderMaterial else "")
		if not shaders.has("res://entities/mob.gdshader"): err = "the mob shader isn't warmed"
		elif not shaders.has("res://entities/drop_item.gdshader"): err = "the drop shader isn't warmed"
		elif w.spatial.size() < before + 5: err = "extras added %d materials, expected at least 5 (4 shaders, arrow, bolt)" % (w.spatial.size() - before)
	w.free()
	root.queue_free()
	return err

func test_draws_for_a_few_frames_then_frees_itself() -> String:
	var root := Node3D.new()
	tree.root.add_child(root)
	var cam := Camera3D.new()
	cam.position = Vector3(3, 70, -2)
	root.add_child(cam)
	var m := MeshInstance3D.new()
	m.mesh = BoxMesh.new()
	m.material_override = _mat(_shader("spatial"))
	root.add_child(m)
	var w := ShaderWarmup.new()
	w.gather(root)
	root.add_child(w)
	w.place(cam)
	var err := ""
	if w.get_child_count() != w.spatial.size() + w.multimesh.size() + 1: err = "%d boxes for %d materials" % [w.get_child_count(), w.count()]
	elif w.global_position.distance_to(cam.global_position) > 0.5: err = "the boxes aren't in front of the camera"
	elif (w.get_child(0) as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON: err = "the boxes don't cast shadows (the shadow pass wouldn't compile)"
	if err == "":
		await w.finished
		await tree.process_frame
		if is_instance_valid(w): err = "the warm-up node didn't free itself"
	if err == "":
		# the whole thing, as the loading screen runs it
		var t0 := Time.get_ticks_msec()
		await ShaderWarmup.run(root, cam)
		await tree.process_frame
		for c in root.get_children():
			if c is ShaderWarmup: err = "run() left its node behind"
		if Time.get_ticks_msec() - t0 > 5000: err = "run() took over 5 s"
	root.queue_free()
	return err

## both versions of each shader get drawn: first with the scene's lights hidden, then with a lamp; the lights come back
func test_with_and_without_a_light() -> String:
	var root := Node3D.new()
	tree.root.add_child(root)
	var l := OmniLight3D.new()
	root.add_child(l)
	var w := ShaderWarmup.new()
	w.gather(root)
	root.add_child(w)
	w.place(null)
	var err := ""
	if l.visible or w._lamp.visible: err = "a light is on in the first half"
	for i in ShaderWarmup.FRAMES / 2 + 1: await tree.process_frame
	if err == "" and is_instance_valid(w) and not (l.visible and w._lamp.visible): err = "no light in the second half"
	for i in ShaderWarmup.FRAMES: await tree.process_frame
	if err == "" and not l.visible: err = "the scene's light never came back"
	root.queue_free()
	await tree.process_frame
	return err
