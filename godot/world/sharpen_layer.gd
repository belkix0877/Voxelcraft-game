class_name SharpenLayer
extends CanvasLayer
## 8a: sharpens the 3D image on OpenGL when it is drawn below the window's resolution (see sharpen.gdshader), smooths its edges
## when render scale or dynamic resolution made it coarser (every renderer),
## and 8d: applies the colour look in the same pass. A full-screen rect on a layer under the HUD (UIRoot is
## layer 10, the portal overlay 12), so menus and text are never touched. Hidden (no cost) while there is
## nothing to sharpen and the look is Classic.

const LAYER := 1

## colour looks: saturation, contrast, and a tint for shadows and for highlights (multiplied in sRGB).
## Classic is today's picture and draws no pass.
const LOOKS := {
	"classic":   {"saturation": 1.0,  "contrast": 1.0,  "tint_shadow": Vector3(1.0, 1.0, 1.0),    "tint_high": Vector3(1.0, 1.0, 1.0)},
	"vivid":     {"saturation": 1.22, "contrast": 1.06, "tint_shadow": Vector3(1.0, 1.0, 1.0),    "tint_high": Vector3(1.0, 1.0, 1.0)},
	"warm":      {"saturation": 1.05, "contrast": 1.02, "tint_shadow": Vector3(1.02, 0.99, 0.95), "tint_high": Vector3(1.05, 1.0, 0.91)},
	"cool":      {"saturation": 0.98, "contrast": 1.02, "tint_shadow": Vector3(0.94, 0.99, 1.05), "tint_high": Vector3(0.97, 1.0, 1.04)},
	"cinematic": {"saturation": 0.9,  "contrast": 1.12, "tint_shadow": Vector3(0.93, 1.0, 1.05),  "tint_high": Vector3(1.05, 1.0, 0.93)},
}

var _look := "classic"
var _sharpen := 0.0
var _coarse := 0.0
var _rect: ColorRect
var _mat: ShaderMaterial

func _init() -> void:
	layer = LAYER
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://world/sharpen.gdshader")
	_rect = ColorRect.new()
	_rect.material = _mat
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_rect)
	visible = false

## On OpenGL a world that has run a while before anything reads the screen gives this pass a black picture (seen on Mesa); used
## once as the game starts, it is right ever after. So it is drawn for a few frames then, where it changes nothing
const WARM_FRAMES := 3
var _warm := false

func _ready() -> void:
	if DisplayServer.get_name() == "headless": return
	_warm = true
	_refresh()
	for i in WARM_FRAMES: await RenderingServer.frame_post_draw
	_warm = false
	_refresh()

## how much of the grain comes back at full strength: by itself, and with the Sharpen setting on
const GRAIN := 0.5
const GRAIN_MORE := 1.6

## the strength for a 3D scale: none at 100%, rising to full at 50% and below
static func strength_for(scale_3d: float) -> float:
	return clampf((1.0 - scale_3d) * 2.0, 0.0, 1.0)

## on: the player's setting; scale_3d: the viewport's current 3D scale; mend: it's drawn coarser than their screen setting
## alone would have it (render scale, dynamic resolution), and the edges are smoothed as well
func update(on: bool, scale_3d: float, mend := false) -> void:
	mend = mend and scale_3d < 0.999
	_coarse = 1.0 / scale_3d if mend else 0.0
	_sharpen = strength_for(scale_3d) if on or mend else 0.0
	_mat.set_shader_parameter("coarse", 1.0 / scale_3d if _sharpen > 0.0 else 0.0)
	_mat.set_shader_parameter("mends", 1.0 if mend else 0.0)
	_mat.set_shader_parameter("strength", _sharpen * (GRAIN_MORE if on else GRAIN))
	_refresh()

func coarse() -> float:
	return _coarse if visible else 0.0

func strength() -> float:
	return _sharpen if visible else 0.0

## 8d: one of LOOKS (anything else is Classic)
func set_look(look_name: String) -> void:
	_look = look_name if LOOKS.has(look_name) else "classic"
	for k in LOOKS[_look]:
		_mat.set_shader_parameter(k, LOOKS[_look][k])
	_refresh()

func look() -> String:
	return _look

func _refresh() -> void:
	visible = _warm or _sharpen > 0.0 or _look != "classic"
