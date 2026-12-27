shader_type spatial;
// Solid terrain without the light pass (used while shadows are off): the same look as terrain.gdshader,
// with the sun worked out per vertex (see terrain_common.gdshaderinc).
render_mode cull_back, unshaded;
#define LITE
#include "res://world/terrain_common.gdshaderinc"
#include "res://world/lava.gdshaderinc"

void fragment() {
	FOG = air_is_close() ? air(world_pos, CAMERA_POSITION_WORLD, 1.0) : air_here;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (is_cell(UV, LAVA_CELL)) {
		ALBEDO = light_curve(molten(world_pos, n, CAMERA_POSITION_WORLD, TIME));
	} else {
		vec4 t = solid_texture(UV);
		vec3 tint = COLOR.rgb;   // tint × ambient occlusion
		if (look.x > 0.5 && n.y > 0.5 && (is_cell(UV, LAWN_CELL) || is_cell(UV, MOSS_CELL))) {
			tint *= lawn(world_pos, n, (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		}
		vec4 year = solid_year(t.rgb, tint, n, UV, COLOR.a);
		vec3 albedo = surface(year.rgb, tint);
		ALBEDO = albedo * light_curve(sun_term + glow_light(n));
	}
}
