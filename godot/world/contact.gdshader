shader_type spatial;
// Contact shading (Settings "ssao"; the Realistic preset): corners, the foot of trees and walls and the ground under plants
// get a little darker, because less light finds its way in. One sheet over the finished land, before the water; it reads
// only how far away things are, so it works on every renderer.
render_mode unshaded, blend_mix, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
global uniform bool opengl_srgb;
uniform float strength = 0.80;
const int LOOKS = 14;
const float REACH = 0.95;          // blocks
const float REACH_END = 70.0;      // it fades out by here

// (OpenGL in Godot 4.3 declares the depth texture after a shader's own functions, so only fragment() can read it: a
// function that did kept the whole shader from compiling there)
#define PLACE(uv) place(uv, textureLod(depth_tex, uv, 0.0).r, INV_PROJECTION_MATRIX)
vec3 place(vec2 uv, float d, mat4 inv_proj) {
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, opengl_srgb ? d * 2.0 - 1.0 : d, 1.0);
	return v.xyz / v.w;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	if (textureLod(depth_tex, SCREEN_UV, 0.0).r <= 1e-7) discard;
	vec3 p = PLACE(SCREEN_UV);
	if (-p.z > REACH_END) discard;
	// the way the surface faces, from its neighbours; of two, the one that lies nearer (the other may be past an edge)
	vec3 l = p - PLACE(SCREEN_UV - vec2(px.x, 0.0));
	vec3 r = PLACE(SCREEN_UV + vec2(px.x, 0.0)) - p;
	vec3 u = p - PLACE(SCREEN_UV - vec2(0.0, px.y));
	vec3 d = PLACE(SCREEN_UV + vec2(0.0, px.y)) - p;
	vec3 n = normalize(cross(abs(l.z) < abs(r.z) ? l : r, abs(u.z) < abs(d.z) ? u : d));
	if (dot(n, p) > 0.0) n = -n;
	float spin = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) * TAU;
	vec2 wide = vec2(abs(PROJECTION_MATRIX[0][0]), abs(PROJECTION_MATRIX[1][1])) * 0.5 * REACH / max(-p.z, 0.3);
	wide = min(wide, vec2(0.25));
	float shut = 0.0;
	for (int i = 0; i < LOOKS; i++) {
		float k = (float(i) + 0.5) / float(LOOKS);
		float a = spin + float(i) * 2.399963;
		vec3 v = PLACE(SCREEN_UV + vec2(cos(a), sin(a)) * wide * k) - p;
		float dd = dot(v, v);
		shut += max(dot(v, n) - 0.015 + 0.002 * p.z, 0.0) / (dd + 0.02) * max(1.0 - dd / (REACH * REACH), 0.0);
	}
	float k = clamp(1.0 - shut * strength / float(LOOKS), 0.40, 1.0);
	k = mix(k, 1.0, smoothstep(REACH_END * 0.5, REACH_END, -p.z));
	// black, laid on as thick as the light that's missing. (Not blend_mul: with glow on, OpenGL scales all it draws to a
	// quarter, and a multiplied picture came out nearly black.)
	ALBEDO = vec3(0.0);
	ALPHA = 1.0 - (opengl_srgb ? pow(k, 1.0 / 2.2) : k);
}
