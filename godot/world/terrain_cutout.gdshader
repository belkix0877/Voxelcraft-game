shader_type spatial;
// Leaves, plants, glass, torches: alpha-tested, both sides, waving.
render_mode cull_disabled, diffuse_lambert, specular_disabled, ambient_light_disabled;
#include "res://world/terrain_common.gdshaderinc"

void fragment() {
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * COLOR.rgb;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	EMISSION = block_glow(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void light() {
	// light glows through leaves a little from behind
	float gate = smoothstep(0.55, 0.95, lightv.x);
	float wrap = clamp(dot(NORMAL, LIGHT) * 0.6 + 0.4, 0.0, 1.0);
	DIFFUSE_LIGHT += wrap * ATTENUATION * LIGHT_COLOR * gate / PI;
}
