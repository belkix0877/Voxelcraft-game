extends SceneTree
## ONLY=cow (or sheep, pig), OUT=folder: one farm animal doing each of its small moves (grazing, cud, ears, tail, sniff, shake, run, swim), 8 frames each
const C := 200
class D:
	var type := "cow"; var dead := 0.0; var yaw := 0.0; var hspeed := 0.0; var speed := 1.3; var size := 2; var vel_y := 0.0
	var on_ground := true; var looking := false; var look_at := Vector3.ZERO; var head_y := 1.2; var global_position := Vector3.ZERO
	var draw := 0.0; var attack_anim := 0.0; var sheared := false; var sky := 1.0; var blk := 0.0; var hurt := 0.0; var burn := 0.0
	var max_hp := 10.0; var body = null
func _initialize() -> void:
	await process_frame
	var MM = load("res://entities/mob_model.gd"); MM.shared_ambient = Color(0.75, 0.78, 0.85); MM.shared_brightness = 1.0; MM.shared_version += 1
	var vp := SubViewport.new(); vp.size = Vector2i(C, C); vp.own_world_3d = true; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 2.1; cam.position = Vector3(0, 0.75, 10); vp.add_child(cam)
	var kind := OS.get_environment("ONLY")
	var rows := [["graze", 90, 14, 1.2], ["cud", 60, 8, 0.6], ["ears", 5, 3, 0.4], ["lash", 4, 9, 2.6], ["sniff", 5, 12, 1.2], ["shake", 3, 4, 0.5], ["run", 60, 5, 1.2], ["swim", 60, 9, 1.2]]
	var sheet := Image.create(C * 8, C * rows.size(), false, Image.FORMAT_RGBA8); sheet.fill(Color(0.36, 0.42, 0.48))
	for r in rows.size():
		var b = MM.new(kind, 0.45); vp.add_child(b); var m := D.new(); m.type = kind; var f = b._farm
		b.graze_t = 99.0; b.look_t = 99.0; f._lash_t = 99.0; f._ear_t = [99.0, 99.0]; f._sniff_t = 99.0; f._cud_t = 99.0; b.t = 5.0
		if rows[r][0] == "run": m.hspeed = 2.5
		if rows[r][0] == "swim": m.hspeed = 0.8; m.body = {"in_liquid": true}
		if rows[r][0] == "graze": b.graze_until = 999.0
		if rows[r][0] == "cud": f._cud_on = true
		b.animate(m, 0.016)
		match rows[r][0]:
			"ears": f._ear = [1.0, 0.6]
			"lash": f._lash = 1.0
			"sniff": f._sniff = 1.0
			"shake": f._shake = 1.0
		for n in int(rows[r][1]): b.animate(m, 1.0 / 60.0)
		for k in 8:
			for n in int(rows[r][2]): b.animate(m, 1.0 / 60.0)
			b.transform = Transform3D(Basis(Vector3.UP, -float(rows[r][3])), Vector3.ZERO) * b.transform
			for n in 2: await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8); sheet.blend_rect(img, Rect2i(0, 0, C, C), Vector2i(k * C, r * C))
		b.free()
	sheet.save_png(OS.get_environment("OUT") + "/life.png"); quit()
