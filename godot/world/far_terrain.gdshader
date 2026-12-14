shader_type spatial;
// Far terrain (world/far_terrain.gd): flat-coloured blocky land beyond the render distance. Lit like the
// terrain (sun Lambert, sky ambient, the brightness floor) so the two match where they meet. Inside the
// loaded area it is cut away, with a dithered fade over the last stretch so the seam doesn't show.
render_mode cull_back, diffuse_lambert, specular_disabled, ambient_light_disabled;

uniform vec3 sky_ambient : source_color = vec3(0.45, 0.5, 0.6);
uniform float brightness = 0.5;
uniform vec2 hole_center = vec2(0.0);
uniform float hole_radius = 100.0;
uniform float fade_width = 16.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	ALBEDO = COLOR.rgb;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	EMISSION = ALBEDO * (sky_ambient * (0.72 + 0.28 * n.y) + vec3(0.035 + brightness * 0.05));
}

void light() {
	// LIGHT_COLOR arrives multiplied by PI (see terrain_common.gdshaderinc)
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR / PI;
}
