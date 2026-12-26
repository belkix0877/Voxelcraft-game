shader_type spatial;
// Leaves, plants, glass, torches without the light pass (used while shadows are off); see terrain_lite.gdshader.
render_mode cull_disabled, unshaded;
#define LITE
#define LITE_WRAP
#define WAVING
#include "res://world/terrain_common.gdshaderinc"

void fragment() {
	if (for_shadow(PROJECTION_MATRIX)) {
		ALPHA = textureLod(atlas, UV, 0.0).a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	} else {
		FOG = air_is_close() ? air(world_pos, CAMERA_POSITION_WORLD, 1.0) : air_here;
		vec4 t = cutout_texture(UV, COLOR.a);
		vec3 albedo = surface(t.rgb, COLOR.rgb);   // tint × ambient occlusion
		ALBEDO = albedo * light_curve(sun_term + glow_light((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz));
		ALPHA = t.a;
		ALPHA_SCISSOR_THRESHOLD = 0.5;
	}
}
