shader_type spatial;
// Falling rain. Each particle carries a handful of drops (Weather.drops()), and how many of them fall is a number, so a
// light rain turns into a downpour without starting the particles again.
//   VERTEX where the drop is about its particle · UV.x -1 .. 1 across the streak, UV.y -1 .. 1 along it · UV2.x its turn, 0..1
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;
uniform vec3 way = vec3(0.0, -1.0, 0.0);     // which way it falls (the wind slants it)
uniform float amount = 1.0;                  // 0 none .. 1 every drop
uniform float half_long = 0.42;              // half a streak's length, in blocks
uniform float thick = 0.013;
uniform float flake = 0.0;                    // 1: round flakes, as wide as they are long, not streaks
uniform vec3 tint : source_color = vec3(0.74, 0.81, 0.95);
uniform float light = 1.0;                   // how bright the day is
uniform sampler2D cover : filter_nearest, hint_default_black;     // the roofs about you (world/rain_cover.gd)
uniform vec4 cover_at = vec4(0.0);           // its corner (x, z), its size, 1 = there is one
uniform float dark = 0.0;                     // this share of them is seen against the light, as a real flake is
uniform vec3 dark_tint : source_color = vec3(0.47, 0.52, 0.61);   // times the tint
varying float fade;
varying float shade;

void vertex() {
	shade = step(fract(UV2.x * 37.0), dark);
	vec3 mid = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz + VERTEX;
	vec3 to_eye = CAMERA_POSITION_WORLD - mid;
	float far = length(to_eye);
	vec3 side = normalize(cross(way, to_eye) + vec3(1e-5, 0.0, 0.0));
	// a streak thinner than a pixel would flicker: it stays a pixel wide and grows fainter instead
	float pixel = 2.0 * far / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float wide = max(thick, pixel);
	float on = step(UV2.x, amount - 0.001);
	if (cover_at.w > 0.5) {
		vec2 cell = floor(mid.xz - cover_at.xy);
		if (all(greaterThanEqual(cell, vec2(0.0))) && all(lessThan(cell, vec2(cover_at.z)))) {
			on *= step(texelFetch(cover, ivec2(cell), 0).r, mid.y);
		}
	}
	fade = on * smoothstep(0.8, 4.0, far) * thick / wide * (1.0 - smoothstep(12.0, 17.0, far));      // (a drop before your eyes would be a bar)
	vec3 along = flake > 0.5 ? normalize(cross(to_eye, side)) * wide * 0.5 : way * half_long;
	vec3 p = mid + (side * UV.x * wide * 0.5 + along * UV.y) * on;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
}

void fragment() {
	ALBEDO = tint * light * mix(vec3(1.0), dark_tint, shade);
	ALPHA = clamp(fade, 0.0, 1.0) * (flake > 0.5 ? 0.9 * smoothstep(1.0, 0.45, length(UV)) : mix(0.36, 0.75, shade) * (1.0 - UV.y * UV.y));
}
