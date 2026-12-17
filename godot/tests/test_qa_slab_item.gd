extends RefCounted
## QA (Alex's slab task): the held and dropped cobblestone slab (and the full cobblestone block) should not
## look "holey". Both are DropManager.block_mesh boxes drawn with cull off and an alpha cut-out at 0.5
## (drop_item.gdshader), so holes would come from a missing face or from see-through texels in the tile.

func test_slab_item_mesh_has_six_solid_faces() -> String:
	var img := ItemMesh._atlas()
	for key in ["COBBLE_SLAB", "COBBLE", "STONE_SLAB" if Data.block_ids.has("STONE_SLAB") else "COBBLE"]:
		var id := int(Data.block_ids[key])
		if ItemMesh.is_flat(id): return "%s is drawn as a flat icon, not a box" % key
		var m := ItemMesh.for_item(id) as ArrayMesh
		if m == null or m.get_surface_count() != 1: return "%s: no mesh" % key
		var a := m.surface_get_arrays(0)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		if verts.size() != 36: return "%s: %d vertices, a box needs 36 (6 faces)" % [key, verts.size()]
		var box := AABB(verts[0], Vector3.ZERO)
		for v in verts: box = box.expand(v)
		var centre := box.get_center()
		var tall := 0.5 if key.ends_with("SLAB") else 1.0
		if absf(box.size.y - tall) > 0.01 or absf(box.size.x - 1.0) > 0.01 or absf(box.size.z - 1.0) > 0.01:
			return "%s: box is %s" % [key, box.size]
		# every face of the box is there: one pair of triangles per side, each on its side's plane
		var sides := {}
		for t in 12:
			var n := (verts[t * 3 + 1] - verts[t * 3]).cross(verts[t * 3 + 2] - verts[t * 3]).normalized()
			var mid := (verts[t * 3] + verts[t * 3 + 1] + verts[t * 3 + 2]) / 3.0
			var out := (mid - centre)
			var axis := n.abs().max_axis_index()
			sides["%d%s" % [axis, "+" if out[axis] > 0 else "-"]] = int(sides.get("%d%s" % [axis, "+" if out[axis] > 0 else "-"], 0)) + 1
		if sides.size() != 6: return "%s: faces on %d sides, not 6 (%s)" % [key, sides.size(), sides]
		# every texel each face shows is opaque (the shader discards alpha < 0.5)
		var w := img.get_width()
		var h := img.get_height()
		for f in 6:
			var lo := Vector2(1e9, 1e9)
			var hi := Vector2(-1e9, -1e9)
			for k in 6:
				var uv := uvs[f * 6 + k]
				lo = lo.min(uv)
				hi = hi.max(uv)
			var holes := 0
			for py in range(int(lo.y * h), int(ceil(hi.y * h))):
				for px in range(int(lo.x * w), int(ceil(hi.x * w))):
					if img.get_pixel(px, py).a < 0.5:
						holes += 1
			if holes > 0:
				return "%s face %d shows %d see-through texels (UV %s..%s): holes in the hand and on the ground" % [key, f, holes, lo, hi]
	return ""
