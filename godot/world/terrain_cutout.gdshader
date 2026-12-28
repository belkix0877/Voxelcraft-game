shader_type spatial;
// Leaves, plants, glass, torches: alpha-tested, both sides, waving.
render_mode cull_disabled, diffuse_lambert, specular_disabled, ambient_light_disabled;
#define WAVING
#include "res://world/terrain_common.gdshaderinc"
varying float leaf;       // the wave amount: 0.5 on leaves

void fragment() {
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 grew = grew_at(MODEL_MATRIX, nw);
	int what = bough(UV, nw, grew);
	if (what == 1) discard;
	if (for_shadow(PROJECTION_MATRIX)) {
		ALPHA = what == 2 ? 1.0 : textureLod(atlas, UV, 0.0).a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	} else {
		leaf = COLOR.a;
		FOG = air_is_close() ? air(world_pos, CAMERA_POSITION_WORLD, 1.0) : air_here;
		SPECULAR = sky_sheen();
		vec4 t = cutout_texture(UV, COLOR.a);
		vec3 tint = COLOR.rgb;
		vec3 year = cutout_year(t.rgb, tint, nw, grew, UV, COLOR.a, what);
		ALBEDO = surface(year, tint);   // tint × ambient occlusion
		ALPHA = what == 2 ? 1.0 : t.a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
		EMISSION = block_glow(ALBEDO, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	}
}

void light() {
	// light glows through leaves a little from behind
	float gate = LIGHT_IS_DIRECTIONAL ? smoothstep(0.55, 0.95, lightv.x) * clear_sun : 1.0;
	float wrap = clamp(dot(NORMAL, LIGHT) * 0.6 + 0.4, 0.0, 1.0);
	wrap += shine_through(LIGHT, VIEW, leaf);
	vec3 s = wrap * ATTENUATION * sun_light_colour(LIGHT_COLOR) * gate / PI;
	DIFFUSE_LIGHT += sun_add(s, opengl_srgb ? glow_light((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz) : vec3(0.0), LIGHT_IS_DIRECTIONAL, ALBEDO);
}
