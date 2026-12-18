shader_type spatial;
// 9b "Mirror" water: water.gdshader plus screen-space reflections (hills, trees and mobs mirrored in it), traced
// through the depth buffer. Forward+ only (Vulkan, DirectX 12, Metal): world.set_water_quality never picks it
// on OpenGL, where water.gdshader's sky reflection stands in.
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx, ambient_light_disabled;
#define WATER_SSR
#include "res://world/water_common.gdshaderinc"
