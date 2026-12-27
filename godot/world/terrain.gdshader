shader_type spatial;
// Solid terrain: textured, AO, sky-gated sun and ambient, warm block light.
render_mode cull_back, diffuse_lambert, specular_disabled, ambient_light_disabled;
#include "res://world/terrain_common.gdshaderinc"
#include "res://world/lava.gdshaderinc"

void fragment() {
	FOG = air_is_close() ? air(world_pos, CAMERA_POSITION_WORLD, 1.0) : air_here;
	SPECULAR = sky_sheen();
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (is_cell(UV, LAVA_CELL)) {
		ALBEDO = vec3(0.0);
		EMISSION = light_curve(molten(world_pos, n, CAMERA_POSITION_WORLD, TIME));
	} else {
		vec4 t = solid_texture(UV);
		vec3 tint = COLOR.rgb;   // tint × ambient occlusion
		if (look.x > 0.5 && n.y > 0.5 && (is_cell(UV, LAWN_CELL) || is_cell(UV, MOSS_CELL))) {
			tint *= lawn(world_pos, n, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		}
		vec4 year = solid_year(t.rgb, tint, n, UV, COLOR.a);
		ALBEDO = surface(year.rgb, tint);
		EMISSION = block_glow(ALBEDO, n);
	}
}

void light() {
	terrain_light(NORMAL, LIGHT, LIGHT_COLOR, ATTENUATION, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, LIGHT_IS_DIRECTIONAL, ALBEDO, DIFFUSE_LIGHT);
}
