shader_type spatial;
// Solid terrain: textured, AO, sky-gated sun and ambient, warm block light.
render_mode cull_back, diffuse_lambert, specular_disabled;
#include "res://world/terrain_common.gdshaderinc"

void fragment() {
	vec4 t = texture(atlas, UV);
	ALBEDO = t.rgb * COLOR.rgb;
	AO = sky_exposure();
	AO_LIGHT_AFFECT = 0.0;
	EMISSION = block_glow(ALBEDO);
}

void light() {
	terrain_light(NORMAL, LIGHT, LIGHT_COLOR, ATTENUATION, DIFFUSE_LIGHT);
}
