class_name Opening
extends CanvasLayer
## The first thing you see: the road at sunrise, with the game's name over it (John's picture, assets/title). The clouds drift, a
## chimney smokes, three birds cross, the traveller's lantern flickers. Once each time the game starts, over the menu, while
## the menu's valley is still being made behind it; any key or button goes on.
## On Low nothing in it moves.

const AT := "res://assets/title/"
const ThemeBuilder := preload("res://ui/theme.gd")
const PIC := Vector2(640, 360)
const FADE := 0.7
const NAME_FADE := 0.25                 # the name goes first: the menu has one of its own
const HELD := 0.4                       # seconds before a key counts: the click that started the game is not meant for it
const PLUME := 22                       # puffs in the air at once
const PUFF := 6.4                       # seconds one lasts
const WARM := 20                        # frames the land behind is drawn for, so all it needs is ready when it's seen

signal gone                             # the name is away and the menu begins to show

var behind := Callable()                # is the menu's land there yet? (while the picture hides it, it isn't drawn)
var _drawn := 0
var going := false
var still := false
var t := 0.0
var moved := 0.0                        # seconds the picture has moved: none on Low, whatever makes it draw itself again
var _pic := Control.new()
var _title := Control.new()
var _line: Label
var _sky: Texture2D = load(AT + "sky.png")
var _land: Texture2D = load(AT + "land.png")
var _glow: Texture2D = load(AT + "glow.png")
var _name: Texture2D = load(AT + "wordmark.png")
var _moves: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AT + "anim.json"))

func _init() -> void:
	name = "Opening"
	layer = 100

func _ready() -> void:
	still = String(Settings.get_value("preset")) == "low"
	_pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pic.mouse_filter = Control.MOUSE_FILTER_STOP
	_pic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_pic.theme = ThemeBuilder.build()
	_pic.draw.connect(_draw_it)
	add_child(_pic)
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.draw.connect(_draw_name)
	_pic.add_child(_title)
	_line = Label.new()
	_line.theme_type_variation = "BoneLabel"
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_line.anchor_left = 0.5                 # the middle of the right half: clear of the traveller and the road
	_line.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_line.offset_bottom = -26
	_line.add_theme_color_override("font_outline_color", Color(0.08, 0.10, 0.06, 0.85))
	_line.add_theme_constant_override("outline_size", 6)
	_pic.add_child(_line)

func _process(dt: float) -> void:
	if not going and Game.state != Game.State.MENU: go()       # (a world was opened without a key: it's in nobody's way)
	t += dt
	_line.text = "Press any button" if Pad.active else "Press any key"
	if not going: _line.modulate.a = smoothstep(HELD, HELD + 0.8, t) * (1.0 if still else 0.80 + 0.20 * cos(t * 2.2))
	if not going and _drawn <= WARM and behind.is_valid() and behind.call():
		_drawn += 1
		if _drawn > WARM: get_viewport().disable_3d = true
	if still: return
	moved += dt
	_pic.queue_redraw()

func _exit_tree() -> void:
	get_viewport().disable_3d = false

func _input(event: InputEvent) -> void:
	if going or Game.state != Game.State.MENU: return
	var on: bool = (event is InputEventKey and event.pressed and not event.echo and not event.keycode in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_F11, KEY_PRINT, KEY_VOLUMEUP, KEY_VOLUMEDOWN, KEY_VOLUMEMUTE]) \
		or (event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]) \
		or (event is InputEventJoypadButton and event.pressed)
	# (what the menu behind it would take for its own; whether a controller is in use, Pad sees before)
	if on or event is InputEventJoypadMotion or event is InputEventMouseButton or event is InputEventAction: get_viewport().set_input_as_handled()
	if on and t >= HELD: go()

## fades to the menu
func go() -> void:
	if going: return
	going = true
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().disable_3d = false
	var tw := create_tween()
	tw.tween_interval(0.05)
	tw.tween_property(_title, "modulate:a", 0.0, NAME_FADE)
	tw.parallel().tween_property(_line, "modulate:a", 0.0, NAME_FADE)
	tw.tween_callback(gone.emit)
	tw.tween_property(_pic, "modulate:a", 0.0, FADE).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(queue_free)

## the picture fills the window, whatever its shape: how large one of its dots is, and where its corner lies.
## A wide window loses sky, never the road and who walks on it
static func fit(window: Vector2) -> Transform2D:
	var k := maxf(window.x / PIC.x, window.y / PIC.y)
	return Transform2D(0.0, Vector2(k, k), 0.0, (window - PIC * k) * Vector2(0.5, 1.0))

func _draw_it() -> void:
	var size := _pic.size
	var to := fit(size)
	var k := to.get_scale().x
	var lap := moved / float(_moves.loop_s)
	_pic.draw_set_transform_matrix(to)
	_pic.draw_texture(_sky, Vector2.ZERO)
	for c: Dictionary in _moves.clouds:
		var span: float = PIC.x + c.w
		_cloud(fposmod(c.x + lap * c.laps * span, span) - c.w, c)
	_pic.draw_texture(_land, Vector2.ZERO)
	_smoke()
	_birds(lap)
	var l: Dictionary = _moves.lantern
	var bright: float = l.base
	for i in l.periods_s.size(): bright += float(l.amounts[i]) * sin(moved * TAU / float(l.periods_s[i]))
	_pic.draw_texture(_glow, Vector2.ZERO, Color(1, 1, 1, bright))

## the name: as large as in the picture, but never wider than the window
func _draw_name() -> void:
	var size := _title.size
	var wide := minf(_name.get_width() * fit(size).get_scale().x / 3.0, size.x * 0.86)
	var tall := wide * _name.get_height() / _name.get_width()
	_title.draw_texture_rect(_name, Rect2((size.x - wide) * 0.5, size.y * 0.08, wide, tall), false)

func _cloud(x: float, c: Dictionary) -> void:
	var lit := Color8(int(c.lit[0]), int(c.lit[1]), int(c.lit[2]))
	var dark := Color8(int(c.dark[0]), int(c.dark[1]), int(c.dark[2]))
	for i in int(c.w) / 6:
		var cut := 2.0 if i % 3 == 0 else 0.0
		_pic.draw_rect(Rect2(x + i * 6, c.y + cut, 6, c.h - cut), dark)
		_pic.draw_rect(Rect2(x + i * 6, c.y + c.h - 1, 6, 2), lit)

## puffs rise from the chimney, slower as they go, lean with the breeze, swell and thin out
func _smoke() -> void:
	var s: Dictionary = _moves.smoke
	for i in PLUME:
		var turns := moved / PUFF + float(i) / PLUME
		var a := fposmod(turns, 1.0)
		var own := fposmod(floorf(turns) * 0.37 + i * 0.618, 1.0)          # (no two puffs alike)
		var up := lerpf(a, 1.0 - (1.0 - a) * (1.0 - a), 0.5)
		var big := 1.6 + a * (2.6 + own * 1.4)
		var x: float = s.x + a * a * s.drift_px * (0.8 + own * 0.6) + sin(moved * 0.9 + own * 2.0 - a * 5.0) * a * 1.2
		_pic.draw_rect(Rect2(x - big * 0.5 + 0.8, s.y - up * s.rise_px - big * 0.5, big, big),
			Color(0.965, 0.925, 0.90, 0.55 * (1.0 - a) * smoothstep(0.0, 0.04, a)))

## three birds: some beats of the wings, then a glide that sinks a little
func _birds(lap: float) -> void:
	var b: Dictionary = _moves.birds
	for i in b.start.size():
		var x := fposmod(float(b.start[i][0]) + lap * float(b.laps) * (PIC.x + 60.0), PIC.x + 60.0) - 30.0
		var own: float = moved + i * 1.7
		var glide := smoothstep(0.55, 0.65, fposmod(own * 0.21, 1.0))
		var beat := lerpf(sin(own * TAU * float(b.flap_hz)), 0.25, glide)
		var y: float = b.start[i][1] + sin(own * 0.9) * 2.0 - beat * 0.35
		var ink := Color(0.275, 0.204, 0.282)
		_pic.draw_rect(Rect2(x - 0.5, y - 0.5, 1.4, 1.0), ink)
		for side: float in [-1.0, 1.0]:
			_pic.draw_line(Vector2(x + 0.2, y), Vector2(x + 0.2 + side * 2.2, y - beat * 1.7), ink, 0.8)
