extends SceneTree
## The player model in every pose, from three sides, with armour and held items: pictures and outlines to compare
## models by. OUT = folder. Writes you.png (the sheet), masks.png (outlines, white on black) and outlines.json.
## Run it on the old and the new model, then compare_outlines.py on the two folders.
const W := 220
const H := 300
const VIEWS := {"front": 0.0, "side": -PI * 0.5, "back": PI}
func item(n: String) -> int:
	var t = JSON.parse_string(FileAccess.get_file_as_string("res://assets/data/items.json"))
	for k in t: if String(t[k].name).to_upper().replace(" ", "_") == n: return int(k)
	return 0
func _initialize() -> void:
	await process_frame   # the autoloads are up now, so the game classes can load
	var MM = load("res://entities/mob_model.gd"); var PV = load("res://player/player_view.gd"); var GM = load("res://entities/gun_model.gd"); var IM = load("res://entities/item_mesh.gd")
	var vp := SubViewport.new(); vp.size = Vector2i(W, H); vp.own_world_3d = true; vp.transparent_bg = true; vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS; root.add_child(vp)
	var cam := Camera3D.new(); cam.projection = Camera3D.PROJECTION_ORTHOGONAL; cam.size = 2.6; cam.position = Vector3(0, 0.95, 5); vp.add_child(cam)
	var sun := DirectionalLight3D.new(); sun.rotation = Vector3(-0.7, 0.6, 0); sun.light_energy = 0.8; vp.add_child(sun)
	var body = MM.new("player", 0.3); vp.add_child(body)
	var arm := MeshInstance3D.new(); arm.material_override = body.mat; body.skel.add_child(arm); arm.skeleton = NodePath(".."); arm.skin = MM._model(MM.source_model("player") if "use_player_v2" in MM else "player").skin
	var hand := BoneAttachment3D.new(); body.skel.add_child(hand)
	hand.bone_idx = body.call("hand_bone") if body.has_method("hand_bone") else body.part_index("armR")
	var lift: Vector3 = body.call("hand_offset") if body.has_method("hand_offset") else Vector3.ZERO
	var im = PV.item_material(); var gm = GM.flat_material()
	for m in [im, gm]: m.set_shader_parameter("light_level", 1.0)
	var me = PV.Proxy.new(); me.looking = true
	var pick := item("DIAMOND_PICKAXE"); var sword := item("IRON_SWORD"); var none := [0, 0, 0, 0]
	# name, walk, phase, held, aim, pitch, attack, armour
	var P := [["stand", 0, 0, 0, 0, 0, 0, none], ["stride", 1, PI / 2, 0, 0, 0, 0, none], ["stride back", 1, -PI / 2, 0, 0, 0, 0, none],
		["pickaxe", 0, 0, pick, 0, 0, 0, none], ["swing", 0, 0, sword, 0, 0, 0.5, none], ["carry repeater", 0, 0, 190, PV.CARRY_AIM, 0, 0, none],
		["aim repeater", 0, 0, 190, 1, 0, 0, none], ["aim up", 0, 0, 190, 1, 0.6, 0, none], ["aim down", 0, 0, 190, 1, -0.6, 0, none], ["aim sidearm", 0, 0, 189, 1, 0, 0, none],
		["draw bow", 0, 0, 165, 1, 0, 0, none]]
	for a in [["leather", 150], ["iron", 154], ["thornhide", 206], ["mireplate", 213]]:
		var ids := [a[1], a[1] + 1, a[1] + 2, a[1] + 3]
		P.append(["%s" % a[0], 0, 0, 0, 0, 0, 0, ids]); P.append(["%s stride" % a[0], 1, PI / 2, 0, 0, 0, 0, ids])
	P.append(["jump", 0, 0, 0, 0, 0, 0, none]); P.append(["mid stride", 1, 0.0, 0, 0, 0, 0, none]); P.append(["mid stride 2", 1, PI, 0, 0, 0, 0, none]); P.append(["mireplate mid", 1, 0.0, 0, 0, 0, 0, [213, 214, 215, 216]]); P.append(["iron jump", 0, 0, 0, 0, 0, 0, [154, 155, 156, 157]])
	var cols := 5; var rows := ceili(P.size() / float(cols))
	var sheet := Image.create(cols * W * 3, rows * H, false, Image.FORMAT_RGBA8); sheet.fill(Color(0.36, 0.42, 0.48)); var masks := Image.create(sheet.get_width(), sheet.get_height(), false, Image.FORMAT_L8)
	var out := {}; var i := 0
	for q in P:
		for c in hand.get_children(): c.free()
		arm.mesh = MM.armor_mesh(body, q[7]); var id := int(q[3]); var gun = null
		if id != 0:
			if id in [189, 190, 191]: gun = PV.gun_in_hand(id, [], gm); hand.add_child(gun)
			else:
				var mi := MeshInstance3D.new(); mi.mesh = IM.for_item(id); mi.material_override = im; mi.transform = PV.item_in_hand(id); mi.transform.origin -= lift; hand.add_child(mi)
		var v := 0
		for vn in VIEWS:
			var yaw: float = VIEWS[vn]
			me.yaw = 0.0; me.holding = id != 0; me.aim = q[4]; me.aim_pitch = q[5]; me.attack_anim = q[6]; me.look_at = Vector3(0, me.head_y + tan(float(q[5])) * 9.0, 9.0)
			body.yaw_s = 0.0; body.t = 0.0; body.walk = q[1]; body.phase = q[2]; body.look = 0.0; body.look_p = 0.0; me.on_ground = not String(q[0]).ends_with("jump")
			if "_air" in body: body._air = 0.0 if me.on_ground else 1.0
			if q[1] > 0: me.hspeed = 4.3
			else: me.hspeed = 0.0
			body.animate(me, 0.0); body.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO) * body.transform
			if gun != null:
				gun.transform = PV.gun_carried(id, body.skel.get_bone_global_pose(hand.bone_idx).basis.get_rotation_quaternion(), 1.0 if q[4] >= 1 else 0.0); gun.transform.origin -= lift
			for f in 2: await process_frame
			await RenderingServer.frame_post_draw
			var img: Image = vp.get_texture().get_image(); img.convert(Image.FORMAT_RGBA8)
			var at := Vector2i((i % cols) * W * 3 + v * W, i / cols * H); sheet.blend_rect(img, Rect2i(0, 0, W, H), at)
			var lo := Vector2i(W, H); var hi := Vector2i(-1, -1); var n := 0
			for y in H: for x in W:
				if img.get_pixel(x, y).a > 0.5: n += 1; lo = Vector2i(mini(lo.x, x), mini(lo.y, y)); hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y)); masks.set_pixel(at.x + x, at.y + y, Color.WHITE)
			var px := 2.6 / H
			out["%s / %s" % [q[0], vn]] = {"cell": [at.x, at.y], "pixels": n, "wide": snappedf((hi.x - lo.x + 1) * px, 0.001), "tall": snappedf((hi.y - lo.y + 1) * px, 0.001), "box": [lo.x, lo.y, hi.x, hi.y]}; v += 1
		i += 1
	var d := OS.get_environment("OUT"); sheet.save_png(d + "/you.png"); masks.save_png(d + "/masks.png")
	var f := FileAccess.open(d + "/outlines.json", FileAccess.WRITE); f.store_string(JSON.stringify({"blocks_per_pixel": 2.6 / H, "cell": [W, H], "poses": out}, " ")); f.close()
	printerr("YOU poses %d, stand front %s, side %s" % [P.size(), out["stand / front"], out["stand / side"]]); quit()
