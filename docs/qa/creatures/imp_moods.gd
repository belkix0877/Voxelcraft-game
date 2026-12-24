extends SceneTree
## OUT=folder: the ember imp in each of its moods, 8 frames each (hover, scratch, fly, hunt, strike, hurt, death)
const C := 220
class D:
	var type := "imp"; var dead := 0.0; var yaw := 0.0; var hspeed := 0.0; var speed := 3.6; var size := 2; var vel_y := 0.0
	var on_ground := true; var looking := false; var look_at := Vector3(0, 0.8, 6); var head_y := 0.78; var global_position := Vector3.ZERO
	var draw := 0.0; var attack_anim := 0.0; var sheared := false; var sky := 1.0; var blk := 0.0; var hurt := 0.0; var burn := 0.0
	var max_hp := 10.0; var chasing := false
func _initialize() -> void:
	await process_frame
	var MM = load("res://entities/mob_model.gd"); MM.shared_ambient = Color(0.75, 0.78, 0.85); MM.shared_brightness = 1.0; MM.shared_version += 1
	var vp := SubViewport.new(); vp.size = Vector2i(C, C); vp.own_world_3d = true; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 1.9; cam.position = Vector3(0, 1.25, 5); cam.rotation.x = -0.17; vp.add_child(cam)
	# name, frames before, frames between, turn
	var rows := [["hover", 40, 3, 0.5], ["scratch", 40, 5, 0.3], ["fly", 60, 3, 1.3], ["hunt", 60, 3, 0.7], ["strike", 60, 2, 1.1], ["hurt", 60, 3, 1.1], ["death", 60, 5, 0.7]]
	var sheet := Image.create(C * 8, C * rows.size(), false, Image.FORMAT_RGBA8); sheet.fill(Color(0.36, 0.42, 0.48))
	for r in rows.size():
		var b = MM.new("imp", 0.3); vp.add_child(b); var m := D.new(); var what: String = rows[r][0]
		b.look_t = 99.0; b.t = 5.0; b._imp._scratch_t = 99.0
		match what:
			"scratch": b._imp._scratch_t = 0.0
			"fly": m.hspeed = 3.0
			"hunt": m.hspeed = 3.6; m.chasing = true; m.looking = true
			"strike", "hurt": m.chasing = true; m.looking = true
		for n in int(rows[r][1]): b.animate(m, 1.0 / 60.0)
		match what:
			"strike": m.attack_anim = 1.0
			"hurt": m.hurt = 0.4
			"death": m.dead = 0.01
		for k in 8:
			for n in int(rows[r][2]):
				m.attack_anim = maxf(0.0, m.attack_anim - 3.0 / 60.0); m.hurt = maxf(0.0, m.hurt - 1.0 / 60.0)
				if m.dead > 0.0: m.dead += 1.0 / 60.0
				b.animate(m, 1.0 / 60.0)
			b.transform = Transform3D(Basis(Vector3.UP, -float(rows[r][3])), Vector3.ZERO) * b.transform
			for n in 2: await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8); sheet.blend_rect(img, Rect2i(0, 0, C, C), Vector2i(k * C, r * C))
		b.free()
	sheet.save_png(OS.get_environment("OUT") + "/moods.png"); quit()
