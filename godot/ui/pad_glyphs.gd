extends RefCounted
## Button prompts drawn in code, in the game's pixel-art style: controller buttons for the three layouts
## (Xbox letters, PlayStation shapes, Nintendo letters), sticks, the D-pad, shoulders and triggers, the
## menu buttons, and a mouse with the pressed button lit. Each glyph is painted once at a small native
## size, scaled up with nearest filtering and cached.
##   Bindings: "joy:<n>" (Godot's SDL button numbers; 120/121 are the virtual trigger buttons Pad makes),
##   "ls"/"rs" (a stick to tilt), "mouse:<n>". Families: "xbox", "ps", "nintendo".
## Godot maps buttons by position: joy:0 is the bottom face button (Xbox A, PlayStation Cross, Nintendo B).

const BTN_LT := 120
const BTN_RT := 121

const RIM := Color("d6cfbb")
const BODY := Color("2b2925")
const BODY_HI := Color("45413a")
const LABEL := Color("f3ecd9")
const DIM := Color("6d685d")
const OCHRE := Color("e2a63b")
const INK := Color("1c1a16")
const XBOX_COLORS := [Color("7cc84a"), Color("ec5a44"), Color("4f9bf0"), Color("f2c53a")]
const PS_COLORS := [Color("9ab9ff"), Color("ff7373"), Color("f59ddc"), Color("52d8b0")]

## 5 × 7 pixel letters for the labels
const FONT := {
	"A": [".XXX.", "X...X", "X...X", "XXXXX", "X...X", "X...X", "X...X"],
	"B": ["XXXX.", "X...X", "X...X", "XXXX.", "X...X", "X...X", "XXXX."],
	"X": ["X...X", "X...X", ".X.X.", "..X..", ".X.X.", "X...X", "X...X"],
	"Y": ["X...X", "X...X", ".X.X.", "..X..", "..X..", "..X..", "..X.."],
	"L": ["X....", "X....", "X....", "X....", "X....", "X....", "XXXXX"],
	"R": ["XXXX.", "X...X", "X...X", "XXXX.", "X.X..", "X..X.", "X...X"],
	"T": ["XXXXX", "..X..", "..X..", "..X..", "..X..", "..X..", "..X.."],
	"S": [".XXXX", "X....", "X....", ".XXX.", "....X", "....X", "XXXX."],
	"Z": ["XXXXX", "....X", "...X.", "..X..", ".X...", "X....", "XXXXX"],
	"P": ["XXXX.", "X...X", "X...X", "XXXX.", "X....", "X....", "X...."],
	"1": ["..X..", ".XX..", "..X..", "..X..", "..X..", "..X..", ".XXX."],
	"2": [".XXX.", "X...X", "....X", "...X.", "..X..", ".X...", "XXXXX"],
	"3": ["XXXX.", "....X", "....X", ".XXX.", "....X", "....X", "XXXX."],
	"4": ["...X.", "..XX.", ".X.X.", "X..X.", "XXXXX", "...X.", "...X."],
}
const PS_SHAPES := {
	0: ["X.....X", ".X...X.", "..X.X..", "...X...", "..X.X..", ".X...X.", "X.....X"],
	1: ["..XXX..", ".X...X.", "X.....X", "X.....X", "X.....X", ".X...X.", "..XXX.."],
	2: [".......", ".XXXXX.", ".X...X.", ".X...X.", ".X...X.", ".XXXXX.", "......."],
	3: ["...X...", "...X...", "..X.X..", "..X.X..", ".X...X.", ".X...X.", "XXXXXXX"],
}

static var _cache := {}

# ── names ──
static func button_name(index: int, family: String) -> String:
	var fam := ["xbox", "ps", "nintendo"].find(family)
	if fam < 0:
		fam = 0
	var names := {
		0: ["A", "Cross", "B"], 1: ["B", "Circle", "A"], 2: ["X", "Square", "Y"], 3: ["Y", "Triangle", "X"],
		4: ["View", "Create", "Minus"], 5: ["Xbox", "PS", "Home"], 6: ["Menu", "Options", "Plus"],
		7: ["LS", "L3", "LS"], 8: ["RS", "R3", "RS"], 9: ["LB", "L1", "L"], 10: ["RB", "R1", "R"],
		11: ["D-pad up", "D-pad up", "D-pad up"], 12: ["D-pad down", "D-pad down", "D-pad down"],
		13: ["D-pad left", "D-pad left", "D-pad left"], 14: ["D-pad right", "D-pad right", "D-pad right"],
		15: ["Share", "Mic", "Capture"], 20: ["Touchpad", "Touchpad", "Touchpad"],
		BTN_LT: ["LT", "L2", "ZL"], BTN_RT: ["RT", "R2", "ZR"],
	}
	if names.has(index):
		return String(names[index][fam])
	if index >= 16 and index <= 19:
		return "Paddle %d" % (index - 15)
	return "Button %d" % index

## a binding as words: "A", "Cross", "Left stick"...
static func binding_name(binding: String, family: String) -> String:
	if binding.begins_with("joy:"):
		return button_name(int(binding.substr(4)), family)
	match binding:
		"ls": return "Left stick"
		"rs": return "Right stick"
	return binding

# ── textures ──
## the glyph for a binding at `scale` × its native pixel size (null if there is none)
static func texture_for(binding: String, family: String, scale := 2) -> Texture2D:
	var key := "%s|%s|%d" % [binding, family, scale]
	if _cache.has(key):
		return _cache[key]
	var img := paint_binding(binding, family)
	if img == null:
		return null
	if scale > 1:
		img.resize(img.get_width() * scale, img.get_height() * scale, Image.INTERPOLATE_NEAREST)
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t

static func paint_binding(binding: String, family: String) -> Image:
	if binding.begins_with("mouse:"):
		return _mouse(int(binding.substr(6)))
	if binding == "ls" or binding == "rs":
		return _stick("L" if binding == "ls" else "R", false)
	if not binding.begins_with("joy:"):
		return null
	var b := int(binding.substr(4))
	match b:
		0, 1, 2, 3:
			return _face(b, family)
		7, 8:
			var lbl := button_name(b, family)
			return _pill(lbl, 17 if lbl.length() > 1 else 13)
		9, 10:
			var lbl := button_name(b, family)
			return _pill(lbl, 17 if lbl.length() > 1 else 13)
		BTN_LT, BTN_RT:
			return _trigger(button_name(b, family))
		11, 12, 13, 14:
			return _dpad(b - 11)
		4, 6:
			return _menu_button(b, family)
	var other := button_name(b, family)
	return _pill(other.substr(0, 2).to_upper(), 17)

static func _blank(w: int, h: int) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	return img

static func _put(img: Image, rows: Array, at: Vector2i, c: Color) -> void:
	for y in rows.size():
		var row := String(rows[y])
		for x in row.length():
			if row[x] == "X":
				img.set_pixel(at.x + x, at.y + y, c)

static func _text(img: Image, text: String, cy: int, c: Color) -> void:
	var w := text.length() * 6 - 1
	var x := (img.get_width() - w) / 2
	for ch in text:
		if FONT.has(ch):
			_put(img, FONT[ch], Vector2i(x, cy), c)
		x += 6

## a round button: light rim, dark body with a lit top edge
static func _disk(d: int) -> Image:
	var img := _blank(d, d)
	var c := (d - 1) / 2.0
	for y in d:
		for x in d:
			var r := Vector2(x - c, y - c).length()
			if r > c + 0.35:
				continue
			var col := BODY
			if r > c - 0.75:
				col = RIM
			elif r > c - 1.9 and y < c - 1:
				col = BODY_HI
			img.set_pixel(x, y, col)
	return img

## a rounded box (shoulder buttons, stick clicks, PlayStation menu buttons)
static func _rounded(w: int, h: int, r_top: float, r_bottom: float) -> Image:
	var img := _blank(w, h)
	for y in h:
		for x in w:
			var r := r_top if y < h / 2 else r_bottom
			var cx := clampf(x, r, w - 1 - r)
			var cy := clampf(y, r, h - 1 - r)
			var d := Vector2(x - cx, y - cy).length()
			if d > r + 0.25:
				continue
			var edge := x == 0 or y == 0 or x == w - 1 or y == h - 1 or d > r - 0.8
			var col := RIM if edge else (BODY_HI if y == 1 else BODY)
			img.set_pixel(x, y, col)
	return img

static func _face(b: int, family: String) -> Image:
	var img := _disk(15)
	match family:
		"ps":
			_put(img, PS_SHAPES[b], Vector2i(4, 4), PS_COLORS[b])
		"nintendo":
			_text(img, ["B", "A", "Y", "X"][b], 4, LABEL)
		_:
			_text(img, ["A", "B", "X", "Y"][b], 4, XBOX_COLORS[b])
	return img

static func _pill(text: String, w: int) -> Image:
	var img := _rounded(w, 11, 3.0, 3.0)
	_text(img, text, 2, LABEL)
	return img

static func _trigger(text: String) -> Image:
	var w := 17 if text.length() > 1 else 13
	var img := _rounded(w, 13, 5.0, 2.0)
	_text(img, text, 4, LABEL)
	return img

static func _stick(letter: String, click: bool) -> Image:
	var img := _disk(15)
	for y in 15:
		for x in 15:
			if Vector2(x - 7, y - 7).length() <= 4.6:
				img.set_pixel(x, y, BODY_HI if not click else OCHRE.darkened(0.3))
	_text(img, letter, 4, LABEL)
	return img

## the D-pad with one arm lit: 0 up, 1 down, 2 left, 3 right (-1 none)
static func _dpad(lit: int) -> Image:
	var img := _blank(15, 15)
	var inside := func(x: int, y: int) -> bool:
		return (x >= 5 and x <= 9 and y >= 0 and y <= 14) or (y >= 5 and y <= 9 and x >= 0 and x <= 14)
	for y in 15:
		for x in 15:
			if not inside.call(x, y):
				continue
			var edge := false
			for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = Vector2i(x, y) + o
				if q.x < 0 or q.y < 0 or q.x > 14 or q.y > 14 or not inside.call(q.x, q.y):
					edge = true
			var arm := -1
			if y < 5: arm = 0
			elif y > 9: arm = 1
			elif x < 5: arm = 2
			elif x > 9: arm = 3
			var col := RIM if edge else BODY
			if not edge and arm == lit:
				col = LABEL
			elif not edge and arm >= 0:
				col = DIM.darkened(0.35)
			img.set_pixel(x, y, col)
	return img

static func _menu_button(b: int, family: String) -> Image:
	match family:
		"nintendo":
			var img := _disk(13)
			_put(img, ["..X..", "..X..", "XXXXX", "..X..", "..X.."] if b == 6 else [".....", ".....", "XXXXX", ".....", "....."], Vector2i(4, 4), LABEL)
			return img
		"ps":
			var img := _rounded(17, 11, 3.0, 3.0)
			if b == 6:
				_put(img, ["XXXXXXX", ".......", "XXXXXXX", ".......", "XXXXXXX"], Vector2i(5, 3), LABEL)
			else:
				_put(img, ["...X...", "..XXX..", ".X.X.X.", "...X...", "...X..."], Vector2i(5, 3), LABEL)
			return img
	var img := _disk(15)
	if b == 6:
		_put(img, ["XXXXX", ".....", "XXXXX", ".....", "XXXXX"], Vector2i(5, 5), LABEL)
	else:
		_put(img, ["XXXX..", "X..X..", "X.XXXX", "XXX..X", "..X..X", "..XXXX"], Vector2i(4, 4), LABEL)
	return img

## a mouse with the button lit: 1 left, 2 right, 3 middle
static func _mouse(button: int) -> Image:
	var w := 11
	var h := 15
	var img := _rounded(w, h, 4.5, 4.5)
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			if c.a == 0.0:
				continue
			if c == RIM:
				img.set_pixel(x, y, INK)
				continue
			var col := LABEL
			if y <= 6 and x != 5:
				if (button == 1 and x < 5) or (button == 2 and x > 5):
					col = OCHRE
			if y == 6 or (x == 5 and y < 6):
				col = INK
			if button == 3 and x == 5 and y >= 2 and y <= 4:
				col = OCHRE
			img.set_pixel(x, y, col)
	return img
