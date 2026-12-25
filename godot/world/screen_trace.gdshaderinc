// What a mirror on the ground shows of the land: the reflected ray is followed through the picture already drawn. Forward+
// only (Vulkan, DirectX 12, Metal). Used by the Mirror water and by the puddles of the Realistic preset.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
const int SSR_STEPS = 32;     // march steps, each 15% longer than the last (about 60 m of reach)
const int SSR_REFINE = 5;     // halvings once the ray has passed behind something

// the view-space depth (negative z) of what's drawn at a screen point. Forward+ only: its depth is already
// the NDC z (OpenGL would need depth * 2 - 1), and the inverse projection undoes the reverse-Z mapping.
float view_depth(vec2 uv, mat4 inv_proj) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.z / v.w;
}

vec2 to_screen(vec3 p, mat4 proj) {
	vec4 c = proj * vec4(p, 1.0);
	return c.xy / c.w * 0.5 + 0.5;
}

// marches the reflected ray from the water through the depth buffer. Returns the colour it hits and how far to
// trust it (a): faded towards the screen's edges and the end of its reach, 0 when it leaves the screen or
// reaches the sky, so the sky colour shows there instead.
vec4 trace_screen(vec3 origin, vec3 dir, mat4 proj, mat4 inv_proj) {
	float step_len = 0.25;
	vec3 p = origin;
	vec3 last = origin;
	for (int i = 0; i < SSR_STEPS; i++) {
		last = p;
		p += dir * step_len;
		step_len *= 1.15;
		if (p.z > -0.05) break;   // came back past the camera's near plane
		vec2 uv = to_screen(p, proj);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) break;
		float behind = view_depth(uv, inv_proj) - p.z;   // > 0 once the ray is past the surface drawn there
		if (behind > 0.0 && behind < step_len * 2.0 + 0.3) {
			// halve the last step until the hit is exact
			vec3 a = last;
			vec3 b = p;
			for (int j = 0; j < SSR_REFINE; j++) {
				vec3 m = (a + b) * 0.5;
				if (view_depth(to_screen(m, proj), inv_proj) - m.z > 0.0) {
					b = m;
				} else {
					a = m;
				}
			}
			vec2 hit = to_screen(b, proj);
			vec2 edge = smoothstep(vec2(0.0), vec2(0.08), hit) * (1.0 - smoothstep(vec2(0.92), vec2(1.0), hit));
			float reach = 1.0 - float(i) / float(SSR_STEPS);
			return vec4(textureLod(screen_tex, hit, 0.0).rgb, edge.x * edge.y * reach);
		}
		if (behind >= step_len * 2.0 + 0.3) break;   // passed behind a thin edge: nothing to reflect there
	}
	return vec4(0.0);
}
