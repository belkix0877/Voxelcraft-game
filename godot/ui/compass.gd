extends Control
## The compass strip along the top of the HUD (stage 4b). Shows the half of the horizon you face (±90°):
## ticks every 15°, the eight directions (N in ochre), and every marker (waypoints, the death point, the
## spawn) at its bearing. A marker off the strip's ends sits at the end it is nearer, faded. The marker
## nearest the middle (within NAME_CONE°) shows its name and distance under the strip. With none there, north and south
## say what lies that way: the pole or the equator (world/globe.gd).
## Reads a Navigation (set by the HUD on "nav_ready"); hidden with no world or with the "compass" setting off.

const UITheme := preload("res://ui/theme.gd")
const NavIcons := preload("res://ui/nav_icons.gd")

const WIDTH := 440.0
const HEIGHT := 28.0
const SPAN := 90.0                   # degrees from the middle to each end
const NAME_CONE := 9.0
const DIRS := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

var nav: Navigation = null
var _markers: Array[Dictionary] = []
var _marker_t := 0.0

func _init() -> void:
	name = "Compass"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	custom_minimum_size = Vector2(WIDTH, HEIGHT + 22.0)
	size = custom_minimum_size
	position = Vector2(-WIDTH * 0.5, 8)
	visible = false

func _ready() -> void:
	Events.on("waypoints_changed", _on_waypoints_changed)

func _exit_tree() -> void:
	Events.off("waypoints_changed", _on_waypoints_changed)

func _on_waypoints_changed(_d: Dictionary) -> void:
	_marker_t = 0.0

func _process(dt: float) -> void:
	var want := nav != null and is_instance_valid(nav) and bool(Settings.get_value("compass"))
	if visible != want:
		visible = want
	if not visible:
		return
	_marker_t -= dt
	if _marker_t <= 0.0:
		_marker_t = 0.5                # the spawn marker can change (a bed); waypoints announce themselves
		_markers = nav.markers()
	queue_redraw()

## where a bearing lands on the strip (x from the left), or NAN when it's behind you
static func x_of(rel: float) -> float:
	if absf(rel) > SPAN:
		return NAN
	return WIDTH * 0.5 + rel / SPAN * WIDTH * 0.5

func _draw() -> void:
	if nav == null or not is_instance_valid(nav):
		return
	var head := nav.heading()
	var body := Rect2(0, 0, WIDTH, HEIGHT)
	# the strip: dark glass with soft ends
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(UITheme.INK, 0.58)
	bg.set_corner_radius_all(6)
	bg.border_color = Color(UITheme.BONE, 0.14)
	bg.set_border_width_all(1)
	draw_style_box(bg, body)
	var font := UITheme.font_bold()
	var small := UITheme.font_body()
	# ticks and directions
	var first := int(ceil((head - SPAN) / 15.0)) * 15
	var d := first
	while d <= head + SPAN:
		var deg := posmod(d, 360)
		var x := x_of(Navigation.relative(float(deg), head))
		if not is_nan(x):
			var fade := _edge_fade(x)
			if DIRS.has(deg):
				var txt: String = DIRS[deg]
				var cardinal := deg % 90 == 0
				var f: Font = font if cardinal else small
				var fs := 17 if cardinal else 12
				var c: Color = UITheme.OCHRE if deg == 0 else (UITheme.BONE if cardinal else UITheme.BONE_DIM)
				var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string_outline(f, Vector2(x - w * 0.5, HEIGHT * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(UITheme.INK, 0.7 * fade))
				draw_string(f, Vector2(x - w * 0.5, HEIGHT * 0.5 + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(c, fade))
			else:
				draw_line(Vector2(x, HEIGHT - 8), Vector2(x, HEIGHT - 3), Color(UITheme.BONE_DIM, 0.55 * fade), 1.0)
		d += 15
	# markers: farther ones first, so the nearest draws on top
	var pos := nav.player_pos()
	var best := {}
	var best_rel := NAME_CONE
	var sorted := _markers.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return pos.distance_squared_to(a.pos) > pos.distance_squared_to(b.pos))
	for m: Dictionary in sorted:
		var rel := Navigation.relative(Navigation.bearing(pos, m.pos), head)
		var x := x_of(rel)
		var behind := is_nan(x)
		if behind:
			x = 10.0 if rel < 0.0 else WIDTH - 10.0
		var dist := Vector2(m.pos.x - pos.x, m.pos.z - pos.z).length()
		var alpha := 0.45 if behind else _edge_fade(x) * (1.0 if dist < 600.0 else 0.75)
		var s := 0.82 if dist > 64.0 else 0.95
		NavIcons.marker(self, m, Vector2(x, HEIGHT * 0.5), s, alpha)
		if not behind and absf(rel) < best_rel:
			best_rel = absf(rel)
			best = m
	# the middle notch
	var mid := WIDTH * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(mid - 5, HEIGHT + 1), Vector2(mid + 5, HEIGHT + 1), Vector2(mid, HEIGHT - 5)]), UITheme.OCHRE)
	# the marker you face, or what lies due north or south: its name and how far
	var txt := "%s · %s" % [String(best.name), distance_text(Vector3(best.pos).distance_to(pos))] if not best.is_empty() else _globe(pos.z, head)
	if txt != "":
		var w := small.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var at := Vector2(mid - w * 0.5, HEIGHT + 17)
		draw_string_outline(small, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(UITheme.INK, 0.85))
		draw_string(small, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.BONE)

func _globe(z: float, head: float) -> String:
	if nav.dim() != Dims.OVER or not Globe.known(): return ""
	var north := absf(Navigation.relative(0.0, head)) < NAME_CONE
	if not north and absf(Navigation.relative(180.0, head)) >= NAME_CONE: return ""
	var m := Globe.ahead(z, north)
	return "%s · %s" % [m.name, distance_text(m.far)]

## things fade out toward the strip's ends
static func _edge_fade(x: float) -> float:
	var e := minf(x, WIDTH - x)
	return clampf(e / 46.0, 0.15, 1.0)

## "12 m", "340 m", "1.2 km"
static func distance_text(d: float) -> String:
	if d < 1000.0:
		return "%d m" % roundi(d)
	return "%.1f km" % (d / 1000.0)
