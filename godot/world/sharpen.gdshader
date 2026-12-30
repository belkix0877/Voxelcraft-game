shader_type canvas_item;
// 8a: what is done to the 3D image after it was scaled up to the window (render scale below 100%, a Retina screen drawn at
// normal density, dynamic resolution). Two things, both ours: slanted edges that stand in steps are smoothed (mends), and
// the grain that scaling up washes out is brought back (strength). When Vulkan, DirectX or Metal sharpen with FSR 1
// instead, this isn't drawn (main.gd _apply_sharpen).
// 8d: the same pass applies the colour look (saturation, contrast, a shadow/highlight tint) on every renderer,
// so OpenGL and Vulkan get the same grade. Classic, the default, draws no pass at all.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
// how much of the grain comes back; from the render scale, and more with the Sharpen setting on (sharpen_layer.gd). 0 = off
uniform float strength = 0.0;
// the size of a drawn pixel, in pixels of the window. 0: only the colour look
uniform float coarse = 0.0;
// 1 where the steps along edges are smoothed
uniform float mends = 0.0;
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

// how much the light changes over two drawn pixels: below the first it is grain, from the second on a clear edge
const float EVEN = 0.03;
const float EDGE = 0.14;

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	if (coarse > 0.0) {
		// How the light changes across and down, from the four neighbours one drawn pixel away. An edge runs at right angles to
		// that, so the picture is averaged along the edge, over a pixel and a half to each side, and never across it: steps
		// melt into a line. The stronger the change, the more; an even face or a thin blade, the same on both sides, stays.
		// (in here and not in a function of its own: OpenGL drivers don't all compile a function that reads the screen)
		vec2 d = px * coarse;
		vec3 n = textureLod(screen_tex, SCREEN_UV - vec2(0.0, d.y), 0.0).rgb;
		vec3 s = textureLod(screen_tex, SCREEN_UV + vec2(0.0, d.y), 0.0).rgb;
		vec3 e = textureLod(screen_tex, SCREEN_UV + vec2(d.x, 0.0), 0.0).rgb;
		vec3 w = textureLod(screen_tex, SCREEN_UV - vec2(d.x, 0.0), 0.0).rgb;
		vec2 change = vec2(luma(e) - luma(w), luma(s) - luma(n));
		float steep = length(change);
		vec3 mended = c;
		float much = smoothstep(EVEN, EDGE, steep) * mends;
		if (much > 0.0) {
			vec2 along = vec2(-change.y, change.x) / steep * d;
			vec3 near = textureLod(screen_tex, SCREEN_UV + along * 0.6, 0.0).rgb + textureLod(screen_tex, SCREEN_UV - along * 0.6, 0.0).rgb;
			vec3 far = textureLod(screen_tex, SCREEN_UV + along * 1.5, 0.0).rgb + textureLod(screen_tex, SCREEN_UV - along * 1.5, 0.0).rgb;
			mended = mix(c, c * 0.2 + near * 0.24 + far * 0.16, much);
		}
		// the grain is what sets a pixel apart from its four neighbours. All of it comes back stronger, but never past what
		// stands beside it, so no edge gets a bright or a dark rim
		vec3 grain = mended - (n + s + e + w) * 0.25;
		vec3 darkest = min(c, min(min(n, s), min(e, w)));
		vec3 brightest = max(c, max(max(n, s), max(e, w)));
		COLOR = vec4(grade(clamp(mended + grain * strength, darkest, brightest)), 1.0);
	} else {
		COLOR = vec4(grade(c), 1.0);
	}
}
