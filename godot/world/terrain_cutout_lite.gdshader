shader_type spatial;
// Leaves, plants, glass, torches without the light pass (used while shadows are off); see terrain_lite.gdshader.
render_mode cull_disabled, unshaded;
#define LITE
#define LITE_WRAP
#include "res://world/terrain_common.gdshaderinc"

void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 albedo = t.rgb * COLOR.rgb;
	ALBEDO = albedo * sun_term + block_glow(albedo, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
