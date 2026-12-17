class_name SharpenLayer
extends CanvasLayer
## 8a: sharpens the 3D image on OpenGL when it is drawn below the window's resolution (see sharpen.gdshader).
## A full-screen rect on a layer under the HUD (UIRoot is layer 10, the portal overlay 12), so menus and text
## are never touched. Hidden (no cost) while the scale is 100% or the setting is off.

const LAYER := 1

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

## the strength for a 3D scale: none at 100%, rising to full at 50% and below
static func strength_for(scale_3d: float) -> float:
	return clampf((1.0 - scale_3d) * 2.0, 0.0, 1.0)

## on: the player's setting; scale_3d: the viewport's current 3D scale
func update(on: bool, scale_3d: float) -> void:
	var k := strength_for(scale_3d) if on else 0.0
	visible = k > 0.0
	if visible:
		_mat.set_shader_parameter("strength", k)

func strength() -> float:
	return float(_mat.get_shader_parameter("strength")) if visible else 0.0
