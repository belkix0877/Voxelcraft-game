extends SceneTree
## Every creature in each basic pose from three sides, for old/new pictures, with what each model costs.
## OUT = folder, ONLY = comma list of models (default: all). Run on the old and the new source with the same scale
## (it comes from the creature's size in mobs.json, not from the model), then compare_sheets.py OLD NEW OUTFILE.
## Writes <model>.png (rows = poses, columns = front, side, back) and numbers.json (triangles, parts, animate() cost).
const C := 200
const VIEWS := [0.0, -PI * 0.5, PI]
const TYPES := {"player": "player", "player_v2": "player", "zombie": "zombie", "skeleton": "skeleton", "spider": "spider",
	"villager_farmer": "villager", "villager_smith": "villager", "villager_builder": "villager", "villager_shepherd": "villager", "villager_butcher": "villager",
	"cow": "cow", "sheep": "sheep", "pig": "pig", "slime": "slime", "mossling": "mossling", "imp": "imp", "stalker": "stalker",
	"knight": "knight", "thornback": "thornback", "warden": "warden", "tyrant": "tyrant", "wyrm_head": "wyrm", "wyrm_seg": "wyrm", "wyrm_tail": "wyrm"}
## everything MobModel.animate reads from a creature, at rest
class Dummy:
	var type := ""; var dead := 0.0; var yaw := 0.0; var hspeed := 0.0; var speed := 2.0; var size := 2; var vel_y := 0.0
	var on_ground := true; var looking := false; var look_at := Vector3.ZERO; var head_y := 1.5; var global_position := Vector3.ZERO
	var draw := 0.0; var attack_anim := 0.0; var sheared := false; var sky := 1.0; var blk := 0.0; var hurt := 0.0; var burn := 0.0
	var holding := false; var aim := 0.0; var aim_pitch := 0.0; var hp := 20.0; var max_hp := 20.0
	var raise := 0.0; var lower := 0.0; var paw := 0.0; var guard := 0.0; var slump := 0.0; var cast := 0.0; var swim := 0.0; var stun := 0.0
	var chasing := false; var kind := ""; var riding := false; var crouch := 0.0; var sitting := false
func _initialize() -> void:
	await process_frame
	var MM = load("res://entities/mob_model.gd"); var defs = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/mobs.json"))
	MM.shared_ambient = Color(0.75, 0.78, 0.85); MM.shared_brightness = 1.0; MM.shared_version += 1
	var out := OS.get_environment("OUT"); var only := OS.get_environment("ONLY").split(",", false); var numbers := {}
	var vp := SubViewport.new(); vp.size = Vector2i(C, C); vp.own_world_3d = true; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; vp.add_child(cam)
	for name in TYPES:
		if (not only.is_empty() and not name in only) or not MM.has_model(name): continue
		var type: String = TYPES[name]; var d: Dictionary = defs.get(type, {"w": 0.6, "h": 1.8, "speed": 4.3})
		var span: float = maxf(float(d.h), float(d.w) * 2.1) * 1.15 + 0.3
		cam.size = span; cam.position = Vector3(0, float(d.h) * 0.5 if not name.begins_with("wyrm") else 0.0, 10)
		var body = MM.new(name, float(d.w) * 0.5); vp.add_child(body)
		var tris := 0
		for s in body.mesh_instance.mesh.get_surface_count():
			var a = body.mesh_instance.mesh.surface_get_arrays(s); tris += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] != null else a[Mesh.ARRAY_VERTEX].size()) / 3
		var poses := [["stand", {}, 0.0, 0.0], ["stride", {}, 1.0, PI / 2], ["other stride", {}, 1.0, -PI / 2], ["attack", {"attack_anim": 0.5, "looking": true}, 0.0, 0.0], ["dead", {"dead": 0.4}, 0.0, 0.0]]
		if type == "sheep": poses.append(["sheared", {"sheared": true}, 0.0, 0.0])
		if type in ["sheep", "cow"]: poses.append(["grazing", {}, 0.0, 0.0])
		if type == "skeleton": poses.append(["drawing", {"draw": 1.0, "looking": true}, 0.0, 0.0])
		if type == "thornback": poses.append(["rearing", {"raise": 1.0}, 0.0, 0.0])
		if type == "warden": poses.append(["swimming", {"swim": 1.0}, 0.0, 0.0])
		var sheet := Image.create(C * 3, C * poses.size(), false, Image.FORMAT_RGBA8); sheet.fill(Color(0.36, 0.42, 0.48)); var names := []
		for r in poses.size():
			var me := Dummy.new(); me.type = type; me.speed = float(d.speed); me.head_y = float(d.h) * 0.85; me.look_at = Vector3(0, me.head_y, 9)
			for k in poses[r][1]: me.set(k, poses[r][1][k])
			me.hspeed = me.speed if poses[r][2] > 0.0 else 0.0
			for v in 3:
				body.yaw_s = 0.0; body.t = 0.0; body.walk = poses[r][2]; body.phase = poses[r][3]; body.look = 0.0; body.look_p = 0.0
				body.t_look = 0.0; body.t_look_p = 0.0; body.look_t = 9.0; body.graze_t = 9.0; body.squash = 0.0; body.was_ground = true
				body.graze = 1.0 if poses[r][0] == "grazing" else 0.0
				body.animate(me, 0.0)
				if me.dead > 0.0: body.position.x += float(d.h) * 0.5   # it tips onto its side: keep it in the picture
				body.transform = Transform3D(Basis(Vector3.UP, VIEWS[v]), Vector3.ZERO) * body.transform
				for f in 2: await process_frame
				await RenderingServer.frame_post_draw
				var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8); sheet.blend_rect(img, Rect2i(0, 0, C, C), Vector2i(v * C, r * C))
			names.append(poses[r][0])
		var w := Dummy.new(); w.type = type; w.speed = float(d.speed); w.hspeed = w.speed; w.looking = true; w.look_at = Vector3(2, 1, 9)
		var best := 1e9
		for run in 5:
			var t0 := Time.get_ticks_usec()
			for i in 400: body.animate(w, 0.016)
			best = minf(best, (Time.get_ticks_usec() - t0) / 400.0)
		numbers[name] = {"triangles": tris, "parts": body.parts.size(), "animate_us": snappedf(best, 0.1), "poses": names}
		sheet.save_png("%s/%s.png" % [out, name]); printerr("SHEET %s tris %d parts %d animate %.1f us" % [name, tris, body.parts.size(), best]); body.free()
	var f := FileAccess.open(out + "/numbers.json", FileAccess.WRITE); f.store_string(JSON.stringify(numbers, " ")); f.close(); printerr("SHEET DONE"); quit()
