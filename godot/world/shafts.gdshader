shader_type spatial;
// Shafts of sunlight between trees and over hills (world/shafts.gd; High and above). One sheet over the finished picture:
// from each pixel it looks along the line to the sun and counts how much open sky it meets on the way.
render_mode unshaded, blend_add, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform vec3 shine = vec3(0.0);           // their colour and strength, linear (0: the node hides itself)
global uniform bool opengl_srgb;
global uniform vec4 air_sun_dir;
varying flat vec3 sun_at;                 // the sun on the screen, 0..1, and in z how far it's before the eye
varying flat vec3 sun_view;
const int LOOKS = 28;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
	sun_view = normalize((VIEW_MATRIX * vec4(air_sun_dir.xyz, 0.0)).xyz);
	vec4 c = PROJECTION_MATRIX * vec4(sun_view, 0.0);
	sun_at = vec3(c.xy / max(c.w, 1e-3) * 0.5 + 0.5, c.w);
}

void fragment() {
	if (sun_at.z <= 0.02) discard;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, 0.5, 1.0);
	float toward = max(dot(normalize(v.xyz / v.w), sun_view), 0.0);
	float fall = toward * toward;
	fall *= fall * toward;
	if (fall < 0.02) discard;
	float grain = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec2 stride = (sun_at.xy - SCREEN_UV) / float(LOOKS);
	float open_sky = 0.0;
	float all = 0.0;
	for (int i = 0; i < LOOKS; i++) {
		vec2 p = SCREEN_UV + stride * (float(i) + grain);
		if (p.x < 0.0 || p.y < 0.0 || p.x > 1.0 || p.y > 1.0) break;
		float w = 1.0 - 0.6 * float(i) / float(LOOKS);
		// (nothing drawn there: the far end of the depth, 0)
		open_sky += textureLod(depth_tex, p, 0.0).r <= 1e-7 ? w : 0.0;
		all += w;
	}
	float k = open_sky / max(all, 1.0);
	// the sky itself already glows round the sun
	k *= textureLod(depth_tex, SCREEN_UV, 0.0).r <= 1e-7 ? 0.15 : 1.0;
	// it fades as the sun leaves the picture, instead of going out at the edge
	vec2 off = max(abs(sun_at.xy - 0.5) - 0.5, vec2(0.0));
	vec3 c = shine * (k * k * k * 1.5 * fall * (1.0 - smoothstep(0.0, 0.45, max(off.x, off.y))));
	ALBEDO = opengl_srgb ? pow(c, vec3(1.0 / 2.2)) * 0.5 : c;
}
