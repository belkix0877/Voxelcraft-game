shader_type spatial;
// Solid terrain without the light pass (used while shadows are off): the same look as terrain.gdshader,
// with the sun worked out per vertex (see terrain_common.gdshaderinc).
render_mode cull_back, unshaded;
#define LITE
#include "res://world/terrain_common.gdshaderinc"

void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 albedo = t.rgb * COLOR.rgb;
	ALBEDO = albedo * sun_term + block_glow(albedo, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
