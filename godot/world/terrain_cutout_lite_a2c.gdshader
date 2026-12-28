shader_type spatial;
// terrain_cutout_lite.gdshader with alpha-to-coverage, used only while MSAA is on; see terrain_cutout_a2c.gdshader.
render_mode cull_disabled, unshaded, alpha_to_coverage_and_one;
#define LITE
#define LITE_WRAP
#define WAVING
#include "res://world/terrain_common.gdshaderinc"
uniform sampler2D atlas_cover : filter_linear, repeat_disable;

void fragment() {
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 grew = grew_at(MODEL_MATRIX, nw);
	int what = bough(UV, nw, grew);
	if (what == 1) discard;
	if (for_shadow(PROJECTION_MATRIX)) {
		ALPHA = what == 2 ? 1.0 : textureLod(atlas, UV, 0.0).a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	} else {
		FOG = air_is_close() ? air(world_pos, CAMERA_POSITION_WORLD, 1.0) : air_here;
		vec4 t = cutout_texture(UV, COLOR.a);
		vec3 tint = COLOR.rgb;
		vec3 year = cutout_year(t.rgb, tint, nw, grew, UV, COLOR.a, what);
		vec3 albedo = surface(year, tint);   // tint × ambient occlusion
		ALBEDO = albedo * light_curve(sun_term + glow_light((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz));
		ALPHA = what == 2 ? 1.0 : texture(atlas_cover, UV).a;
		ALPHA_SCISSOR_THRESHOLD = 0.25;
		ALPHA_ANTIALIASING_EDGE = 0.25;
		ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(atlas_cover, 0));
	}
}
