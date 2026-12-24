extends SceneTree
## OUT=folder: the stalker in each of its moods, 8 frames each (stand, rest on one leg, wade, stride, sees you, strike, unfold, hurt, death)
const C := 220
class D:
	var type := "stalker"; var dead := 0.0; var yaw := 0.0; var hspeed := 0.0; var speed := 3.2; var size := 2; var vel_y := 0.0
	var on_ground := true; var looking := false; var look_at := Vector3(0, 1.6, 6); var head_y := 2.1; var global_position := Vector3.ZERO
	var draw := 0.0; var attack_anim := 0.0; var sheared := false; var sky := 1.0; var blk := 0.0; var hurt := 0.0; var burn := 0.0
	var max_hp := 30.0; var chasing := false; var gust := 0.0
	func unfolded() -> float: return clampf(1.0 - gust / 0.35, 0.0, 1.0)
func _initialize() -> void:
	await process_frame
	var MM = load("res://entities/mob_model.gd"); MM.shared_ambient = Color(0.75, 0.78, 0.85); MM.shared_brightness = 1.0; MM.shared_version += 1
	var vp := SubViewport.new(); vp.size = Vector2i(C, C); vp.own_world_3d = true; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 3.2; cam.position = Vector3(0, 2.1, 5); cam.rotation.x = -0.17; vp.add_child(cam)
	# name, frames before, frames between, turn
	var rows := [["stand", 40, 8, 0.7], ["rest", 260, 8, 0.7], ["wade", 60, 8, 1.35], ["stride", 60, 4, 1.35], ["sees", 40, 6, 0.4], ["strike", 90, 2, 1.2], ["unfold", 90, 3, 0.5], ["hurt", 60, 3, 1.2], ["death", 60, 8, 0.8]]
	var sheet := Image.create(C * 8, C * rows.size(), false, Image.FORMAT_RGBA8); sheet.fill(Color(0.36, 0.42, 0.48))
	for r in rows.size():
		var b = MM.new("stalker", 0.3); vp.add_child(b); var m := D.new(); var what: String = rows[r][0]
		b.look_t = 99.0; b.t = 5.0; b.mat.set_shader_parameter("green_glow", 0.45)
		match what:
			"wade": m.hspeed = 1.2
			"stride": m.hspeed = 3.2; m.chasing = true
			"strike", "hurt": m.chasing = true; m.looking = true
		for n in int(rows[r][1]): b.animate(m, 1.0 / 60.0)
		match what:
			"sees": m.chasing = true; m.looking = true
			"strike": m.attack_anim = 1.0
			"unfold": m.gust = 0.35; m.chasing = true; m.looking = true
			"hurt": m.hurt = 0.5
			"death": m.dead = 0.01
		for k in 8:
			for n in int(rows[r][2]):
				m.attack_anim = maxf(0.0, m.attack_anim - 3.0 / 60.0); m.gust = maxf(0.0, m.gust - 1.0 / 60.0); m.hurt = maxf(0.0, m.hurt - 1.0 / 60.0)
				if m.dead > 0.0: m.dead += 1.0 / 60.0
				b.animate(m, 1.0 / 60.0)
			b.transform = Transform3D(Basis(Vector3.UP, -float(rows[r][3])), Vector3.ZERO) * b.transform
			for n in 2: await process_frame
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8); sheet.blend_rect(img, Rect2i(0, 0, C, C), Vector2i(k * C, r * C))
		b.free()
	sheet.save_png(OS.get_environment("OUT") + "/moods.png"); quit()
