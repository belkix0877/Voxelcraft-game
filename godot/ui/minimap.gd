extends Control
## The minimap, top right of the HUD (stage 4b): a round window onto the explored map around you, north up
## (or turning with you: the "minimap_rotate" setting), with every marker on it. A marker beyond the rim
## sits on the rim as a small arrow pointing its way. "minimap_zoom" (= / - keys) is pixels per block.
## The picture is WorldMap's wrap-around window texture, drawn by a shader (so moving costs nothing here);
## the markers, the rim and you are drawn on top.

const UITheme := preload("res://ui/theme.gd")
const NavIcons := preload("res://ui/nav_icons.gd")

const SIZES := {"small": 150.0, "medium": 190.0, "large": 240.0}
const ZOOMS := [0.5, 1.0, 1.5, 2.0, 3.0, 4.0]
const MARGIN := 12.0
const RIM := 4.0

const SHADER := """
shader_type canvas_item;
uniform sampler2D map_tex : repeat_enable, filter_nearest;
uniform vec2 center;          // you, in blocks (x, z)
uniform vec2 window_origin;   // the window texture's top-left corner, in blocks
uniform float window_size;    // its size, in blocks
uniform float view;           // blocks across the minimap
uniform float angle;          // radians: turns the map so you face up
uniform vec4 empty_color : source_color;
#include "res://world/map_snow.gdshaderinc"
void fragment() {
	vec2 s = UV - vec2(0.5);
	float r = length(s);
	float edge = 1.0 - smoothstep(0.485, 0.5, r);
	mat2 rot = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
	vec2 w = center + rot * s * view;
	vec2 rel = w - window_origin;
	vec4 c = empty_color;
	if (rel.x >= 0.0 && rel.y >= 0.0 && rel.x < window_size && rel.y < window_size) {
		vec4 m = texture(map_tex, w / window_size);
		c = mix(empty_color, vec4(with_snow(m.rgb, w), 1.0), m.a);
	}
	// a soft vignette toward the rim
	c.rgb *= mix(1.0, 0.72, smoothstep(0.3, 0.5, r));
	COLOR = vec4(c.rgb, c.a * edge);
}
"""

var nav: Navigation = null
var map_rect: ColorRect
var overlay: Control
var mat: ShaderMaterial
var snow := MapSnow.new()
var _markers: Array[Dictionary] = []
var _marker_t := 0.0
var diameter := 190.0

func _init() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	map_rect = ColorRect.new()
	map_rect.name = "Map"
	map_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	mat.set_shader_parameter("empty_color", Color(0.09, 0.085, 0.075, 0.92))
	map_rect.material = mat
	add_child(map_rect)
	# markers, the rim and you: a child drawn over the map (a control draws itself under its children)
	overlay = Overlay.new()
	overlay.mm = self
	add_child(overlay)
	visible = false
	_fit()

func _ready() -> void:
	Events.on("waypoints_changed", _on_waypoints_changed)
	Events.on("setting_changed", _on_setting)

func _exit_tree() -> void:
	Events.off("waypoints_changed", _on_waypoints_changed)
	Events.off("setting_changed", _on_setting)

func _on_waypoints_changed(_d: Dictionary) -> void:
	_marker_t = 0.0

func _on_setting(d: Dictionary) -> void:
	if String(d.get("key", "")) == "minimap_size":
		_fit()

func _fit() -> void:
	diameter = float(SIZES.get(String(Settings.get_value("minimap_size")), 190.0))
	custom_minimum_size = Vector2(diameter, diameter)
	size = custom_minimum_size
	position = Vector2(-diameter - MARGIN, MARGIN)
	offset_left = -diameter - MARGIN
	offset_right = -MARGIN
	offset_top = MARGIN
	offset_bottom = MARGIN + diameter
	map_rect.position = Vector2.ZERO
	map_rect.size = Vector2(diameter, diameter)
	if overlay != null:
		overlay.position = Vector2.ZERO
		overlay.size = Vector2(diameter, diameter)

## the bottom edge in HUD space (the FPS and coordinates sit under it)
func bottom() -> float:
	return MARGIN + diameter

func zoom() -> float:
	return clampf(float(Settings.get_value("minimap_zoom")), ZOOMS[0], ZOOMS[-1])

## blocks across the minimap
func view() -> float:
	return diameter / zoom()

## the angle the map is turned by (radians): your heading when it turns with you, else 0 (north up)
func turn() -> float:
	return deg_to_rad(nav.heading()) if bool(Settings.get_value("minimap_rotate")) else 0.0

## steps the zoom up or down through ZOOMS
static func step_zoom(z: float, dir: int) -> float:
	var i := 0
	var best := INF
	for j in ZOOMS.size():
		if absf(float(ZOOMS[j]) - z) < best:
			best = absf(float(ZOOMS[j]) - z)
			i = j
	return float(ZOOMS[clampi(i + dir, 0, ZOOMS.size() - 1)])

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not Game.is_playing() or event.is_echo():
		return
	var dir := 0
	if event.is_action_pressed("minimap_zoom_in"):
		dir = 1
	elif event.is_action_pressed("minimap_zoom_out"):
		dir = -1
	if dir != 0:
		Settings.set_value("minimap_zoom", step_zoom(zoom(), dir))
		get_viewport().set_input_as_handled()

func _process(dt: float) -> void:
	var want := nav != null and is_instance_valid(nav) and nav.map != null and bool(Settings.get_value("minimap"))
	if visible != want:
		visible = want
	if not visible:
		return
	_marker_t -= dt
	if _marker_t <= 0.0:
		_marker_t = 0.5
		_markers = nav.markers()
	var p := nav.player_pos()
	var win := nav.map.mini_window()
	mat.set_shader_parameter("map_tex", nav.map.mini_tex)
	mat.set_shader_parameter("center", Vector2(p.x, p.z))
	mat.set_shader_parameter("window_origin", win.position)
	mat.set_shader_parameter("window_size", win.size.x)
	mat.set_shader_parameter("view", view())
	mat.set_shader_parameter("angle", turn())
	snow.tell(mat, Vector2(p.x, p.z), win.size.x, nav.dim() == Dims.OVER)
	overlay.queue_redraw()

## where a world point lands on the minimap, relative to its middle (pixels)
func to_screen(world: Vector3, you: Vector3, ang: float) -> Vector2:
	var off := Vector2(world.x - you.x, world.z - you.z) * zoom()
	return off.rotated(-ang)

func draw_overlay(ci: CanvasItem) -> void:
	if nav == null or not is_instance_valid(nav):
		return
	var mid := Vector2(diameter, diameter) * 0.5
	var r := diameter * 0.5
	var you := nav.player_pos()
	var ang := turn()
	# markers: on the map, or on the rim pointing their way
	var sorted := _markers.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return you.distance_squared_to(a.pos) > you.distance_squared_to(b.pos))
	for m: Dictionary in sorted:
		var at := to_screen(m.pos, you, ang)
		if at.length() <= r - 11.0:
			NavIcons.marker(ci, m, mid + at, 0.9)
		else:
			var d := at.normalized()
			var c: Color = m.color if String(m.kind) == "waypoint" else (UITheme.EMBER if String(m.kind) == "death" else UITheme.BONE)
			NavIcons.edge_arrow(ci, mid + d * (r - 7.0), d, c, 1.15)
	# the rim, and north on it
	ci.draw_arc(mid, r - RIM * 0.5, 0.0, TAU, 96, Color(UITheme.INK, 0.9), RIM, true)
	ci.draw_arc(mid, r - RIM - 0.5, 0.0, TAU, 96, Color(UITheme.BONE, 0.18), 1.0, true)
	var north := Vector2(0, -1).rotated(-ang)
	var np := mid + north * (r - 10.0)
	ci.draw_circle(np, 9.0, UITheme.INK)
	var font := UITheme.font_bold()
	var w := font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	ci.draw_string(font, np + Vector2(-w * 0.5, 4.6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UITheme.OCHRE)
	# you
	var face := Vector2(0, -1) if ang != 0.0 else Vector2(0, -1).rotated(deg_to_rad(nav.heading()))
	NavIcons.player_arrow(ci, mid, face, 1.0)

class Overlay extends Control:
	var mm

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		mm.draw_overlay(self)
