shader_type spatial;
// Far terrain (world/far_terrain.gd): flat-coloured blocky land beyond the render distance. Lit like the
// terrain (sun Lambert, sky ambient, the brightness floor) so the two match where they meet, but unshaded:
// the sun is worked out per vertex, which is exact on flat faces and skips the engine's light pass. Inside
// the loaded area it is cut away, with a dithered fade over the last stretch so the seam doesn't show.
render_mode cull_back, unshaded;

uniform vec3 sky_ambient : source_color = vec3(0.45, 0.5, 0.6);
uniform float brightness = 0.5;
uniform vec2 hole_center = vec2(0.0);
uniform float hole_radius = 100.0;
uniform float fade_width = 16.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);   // towards the sun or moon
uniform vec3 sun_color = vec3(0.0);           // its colour × energy (linear)
uniform vec3 horizon : source_color = vec3(0.68, 0.80, 0.95);   // the sky at the horizon, which open water reflects

varying vec3 world_pos;
varying vec3 light_term;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// tiles are never rotated: NORMAL is a world direction
	light_term = clamp(dot(NORMAL, sun_dir), 0.0, 1.0) * sun_color
		+ sky_ambient * (0.72 + 0.28 * NORMAL.y) + vec3(0.035 + brightness * 0.05);
}

// 4×4 ordered dither threshold (0..1)
float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	int m[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

void fragment() {
	float k = (length(world_pos.xz - hole_center) - hole_radius) / fade_width;
	if (k < 1.0 && k < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 col = COLOR.rgb * light_term;
	// open water (alpha 0): the sky's reflection at grazing angles, like the real water's, so the far sea
	// doesn't show as a dark band between the loaded water and the horizon
	if (COLOR.a < 0.5) {
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		col = mix(col, horizon, clamp(0.2 + fres, 0.0, 0.9));
	}
	ALBEDO = col;
}
