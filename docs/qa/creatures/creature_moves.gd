extends SceneTree
## A film strip of each creature's moves, 8 frames each, so an animation can be judged without running the game.
## Rows: walk (one stride), strike (attack_anim 1 to 0 in 1/3 s, as in the game), strike from the front, hurt and
## death, seen from the side. OUT = folder, ONLY = comma list of models. Writes <model>_moves.png.
## Also prints SNAP when a part turns more than 40 degrees between two frames 1/60 s apart: a move that jumps.
const C := 170
const N := 8
class Dummy:
	var type := ""; var dead := 0.0; var yaw := 0.0; var hspeed := 0.0; var speed := 2.0; var size := 2; var vel_y := 0.0
	var on_ground := true; var looking := true; var look_at := Vector3.ZERO; var head_y := 1.5; var global_position := Vector3.ZERO
	var draw := 0.0; var attack_anim := 0.0; var sheared := false; var sky := 1.0; var blk := 0.0; var hurt := 0.0; var burn := 0.0
	var holding := false; var aim := 0.0; var aim_pitch := 0.0; var hp := 20.0; var max_hp := 20.0
	var raise := 0.0; var lower := 0.0; var paw := 0.0; var guard := 0.0; var slump := 0.0; var cast := 0.0; var swim := 0.0; var stun := 0.0
func _initialize() -> void:
	await process_frame
	var MM = load("res://entities/mob_model.gd"); var defs = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/mobs.json"))
	MM.shared_ambient = Color(0.75, 0.78, 0.85); MM.shared_brightness = 1.0; MM.shared_version += 1
	var vp := SubViewport.new(); vp.size = Vector2i(C, C); vp.own_world_3d = true; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; vp.add_child(cam)
	for name in OS.get_environment("ONLY").split(",", false):
		var type: String = "villager" if name.begins_with("villager") else name
		var d: Dictionary = defs.get(type, {"w": 0.6, "h": 1.8, "speed": 4.3})
		cam.size = maxf(float(d.h), float(d.w) * 2.1) * 1.2 + 0.3; cam.position = Vector3(0, float(d.h) * 0.5, 10)
		var body = MM.new(name, float(d.w) * 0.5); vp.add_child(body)
		var sheet := Image.create(C * N, C * 5, false, Image.FORMAT_RGBA8); sheet.fill(Color(0.36, 0.42, 0.48))
		for row in 5:
			var me := Dummy.new(); me.type = type; me.speed = float(d.speed); me.head_y = float(d.h) * 0.85; me.look_at = Vector3(0, me.head_y, 9)
			body.yaw_s = 0.0; body.t = 0.0; body.walk = 0.0; body.phase = 0.0; body.look = 0.0; body.look_p = 0.0; body.graze = 0.0; body.graze_t = 99.0; body.graze_until = 0.0; body.squash = 0.0
			if row == 0: me.hspeed = me.speed; body.walk = 1.0
			for i in 30: body.animate(me, 1.0 / 60.0)
			# how long the row lasts: a full stride, the strike, a hurt flash, the fall
			var rate := 8.0 + 2.0 * me.speed if type == "spider" else 5.0 + 2.6 * me.speed
			var secs: float = [TAU / rate, 1.0 / 3.0, 1.0 / 3.0, 0.35, 0.5][row]; var steps := maxi(N, roundi(secs * 60.0)); var shown := 0
			if row in [1, 2]: me.attack_anim = 1.0
			if row == 3: me.hurt = 0.3
			var was := []
			for s in steps:
				if row in [1, 2]: me.attack_anim = maxf(0.0, me.attack_anim - 1.0 / 20.0)
				if row == 3: me.hurt = maxf(0.0, me.hurt - 1.0 / 60.0)
				if row == 4: me.dead += 1.0 / 60.0
				body.animate(me, 1.0 / 60.0); var now := []
				for b in body.skel.get_bone_count(): now.append(body.skel.get_bone_pose_rotation(b))
				for b in was.size():
					var turn := rad_to_deg((was[b] as Quaternion).angle_to(now[b]))
					if turn > 40.0: printerr("SNAP %s %s: part %s turns %d degrees in one frame" % [name, ["walk", "strike", "strike", "hurt", "death"][row], body.parts[b].tag, turn])
				was = now
				if s >= shown * steps / N and shown < N:
					var keep: Transform3D = body.transform
					if row == 4: body.position.x += float(d.h) * 0.5 * minf(1.0, me.dead * 3.0)
					body.transform = Transform3D(Basis(Vector3.UP, 0.0 if row in [2, 4] else -PI * 0.5), Vector3.ZERO) * body.transform
					for f in 2: await process_frame
					await RenderingServer.frame_post_draw
					var img := vp.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8); sheet.blend_rect(img, Rect2i(0, 0, C, C), Vector2i(shown * C, row * C)); shown += 1
					body.transform = keep
		sheet.save_png("%s/%s_moves.png" % [OS.get_environment("OUT"), name]); printerr("MOVES %s" % name); body.free()
	printerr("MOVES DONE"); quit()
