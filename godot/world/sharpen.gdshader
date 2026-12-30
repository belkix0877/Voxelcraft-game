shader_type canvas_item;
// 8a: a contrast-adaptive sharpen of the 3D image after it is scaled up to the window (render scale below
// 100%, a Retina screen drawn at normal density, dynamic resolution). Used on OpenGL, which has no FSR; on
// Vulkan, DirectX and Metal the FSR 1 upscaler sharpens instead (main.gd _apply_render_scale).
// (Where render scale or dynamic resolution made the picture coarser, the first branch below draws instead, on every renderer.)
// Each pixel is pushed away from the average of its four neighbours, by less where the neighbourhood already
// has strong contrast, and never past the neighbours' own range, so edges get crisper without bright halos.
// 8d: the same pass applies the colour look (saturation, contrast, a shadow/highlight tint) on every renderer,
// so OpenGL and Vulkan get the same grade. Classic, the default, draws no pass at all.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
// 0..1; set from the render scale by sharpen_layer.gd (more when the image was scaled up more)
uniform float strength = 0.5;
// above 0 while the world is drawn below the resolution the player's screen setting gives (Low, render scale, dynamic
// resolution): the size of one of its pixels, in pixels of the window. The steps along slanted edges are smoothed out
uniform float coarse = 0.0;
// the colour look (sharpen_layer.gd LOOKS); the defaults leave the colour as it is
uniform float saturation = 1.0;
uniform float contrast = 1.0;
uniform vec3 tint_shadow = vec3(1.0);
uniform vec3 tint_high = vec3(1.0);

vec3 grade(vec3 c) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, saturation);
	c = (c - 0.5) * contrast + 0.5;              // around the middle of the (sRGB) range
	c *= mix(tint_shadow, tint_high, smoothstep(0.0, 1.0, l));
	return clamp(c, 0.0, 1.0);
}

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	if (coarse > 0.0) {
		// which way an edge runs is read from the four corners round the pixel, and the picture is blended along it; where that
		// would take in something from past the edge, only half as far. After Timothy Lottes' FXAA (its short form), at the
		// distance of the pixels that were drawn, not of the window's. Then the grain that scaling up has washed out comes back
		// (in here and not in a function of its own: OpenGL drivers don't all compile a function that reads the screen)
		vec2 d = px * coarse * 0.5;
		vec3 nw = textureLod(screen_tex, SCREEN_UV - d, 0.0).rgb;
		vec3 ne = textureLod(screen_tex, SCREEN_UV + vec2(d.x, -d.y), 0.0).rgb;
		vec3 sw = textureLod(screen_tex, SCREEN_UV + vec2(-d.x, d.y), 0.0).rgb;
		vec3 se = textureLod(screen_tex, SCREEN_UV + d, 0.0).rgb;
		float lnw = luma(nw); float lne = luma(ne); float lsw = luma(sw); float lse = luma(se); float lc = luma(c);
		float lo = min(lc, min(min(lnw, lne), min(lsw, lse)));
		float hi = max(lc, max(max(lnw, lne), max(lsw, lse)));
		vec3 out_c = c;
		if (hi - lo > max(0.04, hi * 0.11)) {
			vec2 way = vec2((lsw + lse) - (lnw + lne), (lnw + lsw) - (lne + lse));
			float least = max((lnw + lne + lsw + lse) * 0.03125, 0.0078125);
			way = clamp(way / (min(abs(way.x), abs(way.y)) + least), vec2(-6.0), vec2(6.0)) * px * coarse;
			vec3 a = 0.5 * (textureLod(screen_tex, SCREEN_UV - way * 0.16667, 0.0).rgb + textureLod(screen_tex, SCREEN_UV + way * 0.16667, 0.0).rgb);
			vec3 b = a * 0.5 + 0.25 * (textureLod(screen_tex, SCREEN_UV - way * 0.5, 0.0).rgb + textureLod(screen_tex, SCREEN_UV + way * 0.5, 0.0).rgb);
			float lb = luma(b);
			out_c = lb < lo || lb > hi ? a : b;
		}
		vec3 least_c = min(c, min(min(nw, ne), min(sw, se)));
		vec3 most_c = max(c, max(max(nw, ne), max(sw, se)));
		COLOR = vec4(grade(clamp(out_c + (out_c - (nw + ne + sw + se) * 0.25) * strength, least_c, most_c)), 1.0);
	} else if (strength <= 0.0) {
		COLOR = vec4(grade(c), 1.0);
	} else {
	vec3 n = textureLod(screen_tex, SCREEN_UV + vec2(0.0, -px.y), 0.0).rgb;
	vec3 s = textureLod(screen_tex, SCREEN_UV + vec2(0.0, px.y), 0.0).rgb;
	vec3 e = textureLod(screen_tex, SCREEN_UV + vec2(px.x, 0.0), 0.0).rgb;
	vec3 w = textureLod(screen_tex, SCREEN_UV + vec2(-px.x, 0.0), 0.0).rgb;
	vec3 lo = min(c, min(min(n, s), min(e, w)));
	vec3 hi = max(c, max(max(n, s), max(e, w)));
	// AMD's CAS idea: less sharpening where the local range is already near its limits
	vec3 room = clamp(min(lo, 1.0 - hi) / max(hi, vec3(1e-4)), 0.0, 1.0);
	vec3 amount = sqrt(room) * strength;
	vec3 sharp = c + (c - (n + s + e + w) * 0.25) * amount * 2.0;
	COLOR = vec4(grade(clamp(sharp, lo, hi)), 1.0);
	}
}
