extends RefCounted
## The world list's cards (ui/world_card.gd, ui/world_picture.gd)

const WorldCard := preload("res://ui/world_card.gd")

func test_a_picture_is_cut_to_the_card_from_the_middle() -> String:
	var img := Image.create(1000, 1000, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	img.fill_rect(Rect2i(0, 220, 1000, 560), Color.GREEN)
	var s := WorldPicture.small(img)
	if s.get_size() != WorldPicture.SIZE: return "size %s" % s.get_size()
	for at: Vector2i in [Vector2i(3, 3), Vector2i(396, 221), Vector2i(200, 112)]:
		if s.get_pixelv(at).g < 0.9: return "the cut isn't from the middle: %s at %s" % [s.get_pixelv(at), at]
	return "" if WorldPicture.small(Image.create(64, 40, false, Image.FORMAT_RGB8)).get_size() == WorldPicture.SIZE else "a tiny window"

func test_a_picture_is_kept_with_its_world_and_goes_with_it() -> String:
	var w := Game.create_world("Card test", "7", "survival", {})
	var img := Image.create(640, 360, false, Image.FORMAT_RGB8)
	img.fill(Color(0.2, 0.5, 0.8))
	var before := WorldPicture.read(w.id)
	WorldPicture.store(img, WorldPicture.path(w.id))
	var after := WorldPicture.read(w.id)
	w.day = 12
	w.played = 12000.0
	var card: Button = WorldCard.new(w, "Hard")
	var now := String((card.find_child("Now", true, false) as Label).text)
	var had := card.picture != null
	card.free()
	Game.delete_world(w.id)
	WorldPicture.store(img, WorldPicture.path(w.id))      # one still being saved when its world goes
	if before != null: return "a picture before any was taken"
	if after == null or not had: return "the picture wasn't kept"
	if not now.begins_with("Day 12  ·  3 h 20 min played"): return "the card says '%s'" % now
	return "" if not DirAccess.dir_exists_absolute("%s/%s" % [Game.WORLDS_DIR, w.id]) else "the picture brought a deleted world's folder back"

func test_a_damaged_picture_is_only_a_missing_one() -> String:
	var w := Game.create_world("Card test 2", "7", "creative", {})
	var f := FileAccess.open(WorldPicture.path(w.id), FileAccess.WRITE)
	f.store_string("not a picture")
	f.close()
	var t := WorldPicture.read(w.id)
	var card: Button = WorldCard.new(w, "Normal")
	card.free()
	Game.delete_world(w.id)
	return "" if t == null else "a picture out of nothing"

func test_the_view_out_of_focus_is_tiny_and_keeps_its_shape() -> String:
	for c in [[Vector2i(2560, 1600), Vector2i(160, 100)], [Vector2i(3440, 1440), Vector2i(160, 67)], [Vector2i(300, 900), Vector2i(160, 320)]]:
		var s := WorldPicture.soft(Image.create(c[0].x, c[0].y, false, Image.FORMAT_RGB8))
		if s.get_size() != c[1] or s.has_mipmaps(): return "%s became %s" % [c[0], s.get_size()]
	return ""

func test_time_played_reads_well() -> String:
	for c in [[90.0, "1 min"], [3600.0, "1 h"], [12000.0, "3 h 20 min"], [40000.0, "11 h"]]:
		if WorldCard.length(c[0]) != c[1]: return "%s s reads '%s'" % [c[0], WorldCard.length(c[0])]
	return ""
