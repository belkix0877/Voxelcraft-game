extends SceneTree
## OUT=folder: the Mossling in each of its moods, 8 frames each (stand, walk, sit and wag, curious, growl, bite, dig, toss, shy, hurt)
const C := 200
class D:
	var type := "mossling"; var dead := 0.0; var yaw := 0.0; var hspeed := 0.0; var speed := 1.5; var size := 2; var vel_y := 0.0
	var on_ground := true; var looking := false; var look_at := Vector3(0, 0.5, 9); var head_y := 0.5; var global_position := Vector3.ZERO
	var draw := 0.0; var attack_anim := 0.0; var sheared := false; var sky := 1.0; var blk := 0.0; var hurt := 0.0; var burn := 0.0
	var max_hp := 10.0; var body = null
	var pose_sit := 0.0; var pose_growl := 0.0; var pose_dig := 0.0; var pose_happy := 0.0; var pose_curious := 0.0; var pose_shy := 0.0; var pose_toss := 0.0
func _initialize() -> void:
	await process_frame
	var MM = load("res://entities/mob_model.gd"); MM.shared_ambient = Color(0.75, 0.78, 0.85); MM.shared_brightness = 1.0; MM.shared_version += 1
	var vp := SubViewport.new(); vp.size = Vector2i(C, C); vp.own_world_3d = true; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 1.45; cam.position = Vector3(0, 1.4, 5); cam.rotation.x = -0.22; vp.add_child(cam)
	# name, frames before, frames between, turn
	var rows := [["stand", 40, 8, 0.6], ["walk", 40, 4, 1.35], ["sit", 60, 3, 0.7], ["curious", 60, 14, 0.4], ["growl", 60, 3, 1.2], ["bite", 60, 2, 1.2], ["dig", 60, 2, 1.0], ["toss", 1, 4, 1.2], ["shy", 60, 5, 0.9], ["hurt", 40, 3, 1.2]]
	var sheet := Image.create(C * 8, C * rows.size(), false, Image.FORMAT_RGBA8); sheet.fill(Color(0.36, 0.42, 0.48))
	for r in rows.size():
		var b = MM.new("mossling", 0.3); vp.add_child(b); var m := D.new(); var f = b._farm; var what: String = rows[r][0]
		b.graze_t = 99.0; b.look_t = 99.0; f._lash_t = 99.0; f._ear_t = [99.0, 99.0]; f._sniff_t = 99.0; b.t = 5.0
		match what:
			"walk": m.hspeed = 1.5
			"sit": m.pose_sit = 1.0; m.pose_happy = 1.0; m.looking = true
			"curious": m.pose_curious = 1.0; m.looking = true
			"growl", "bite": m.pose_growl = 1.0
			"dig": m.pose_dig = 1.0
			"shy": m.pose_shy = 1.0
		for n in int(rows[r][1]): b.animate(m, 1.0 / 60.0)
		if what == "bite": m.attack_anim = 1.0
		if what == "toss": m.pose_toss = 1.0
		if what == "hurt": m.hurt = 0.35
		for k in 8:
			for n in int(rows[r][2]):
				m.attack_anim = maxf(0.0, m.attack_anim - 4.0 / 60.0); m.pose_toss = maxf(0.0, m.pose_toss - 2.0 / 60.0)
				b.animate(m, 1.0 / 60.0)
			b.transform = Transform3D(Basis(Vector3.UP, -float(rows[r][3])), Vector3.ZERO) * b.transform
			for n in 2: await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8); sheet.blend_rect(img, Rect2i(0, 0, C, C), Vector2i(k * C, r * C))
		b.free()
	sheet.save_png(OS.get_environment("OUT") + "/moods.png"); quit()
