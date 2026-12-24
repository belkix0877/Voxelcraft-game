shader_type spatial;
// Water: translucent, rippling surface normal, sky reflection at grazing angles (the body is in
// water_common.gdshaderinc; water_ssr.gdshader is the same water with screen-space reflections, Forward+ only).
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx, ambient_light_disabled;
#include "res://world/water_common.gdshaderinc"
