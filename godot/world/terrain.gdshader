shader_type spatial;
// Solid terrain: textured, AO, sky-gated sun and ambient, warm block light.
render_mode cull_back, diffuse_lambert, specular_disabled, ambient_light_disabled;
#include "res://world/terrain_common.gdshaderinc"

void fragment() {
	FOG = air_is_close() ? air(world_pos, CAMERA_POSITION_WORLD, 1.0) : air_here;
	vec4 t = solid_texture(UV);
	ALBEDO = surface(t.rgb, COLOR.rgb);   // tint × ambient occlusion
	EMISSION = block_glow(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void light() {
	terrain_light(NORMAL, LIGHT, LIGHT_COLOR, ATTENUATION, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, LIGHT_IS_DIRECTIONAL, ALBEDO, DIFFUSE_LIGHT);
}
