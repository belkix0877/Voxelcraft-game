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
		// Then the grain that scaling up has washed out comes back.
		// (in here and not in a function of its own: OpenGL drivers don't all compile a function that reads the screen)
		vec2 d = px * coarse;
		vec3 n = textureLod(screen_tex, SCREEN_UV - vec2(0.0, d.y), 0.0).rgb;
		vec3 s = textureLod(screen_tex, SCREEN_UV + vec2(0.0, d.y), 0.0).rgb;
		vec3 e = textureLod(screen_tex, SCREEN_UV + vec2(d.x, 0.0), 0.0).rgb;
		vec3 w = textureLod(screen_tex, SCREEN_UV - vec2(d.x, 0.0), 0.0).rgb;
		vec2 change = vec2(luma(e) - luma(w), luma(s) - luma(n));
		float steep = length(change);
		vec3 mended = c;
		float much = smoothstep(EVEN, EDGE, steep);
		if (much > 0.0) {
			vec2 along = vec2(-change.y, change.x) / steep * d;
			vec3 near = textureLod(screen_tex, SCREEN_UV + along * 0.6, 0.0).rgb + textureLod(screen_tex, SCREEN_UV - along * 0.6, 0.0).rgb;
			vec3 far = textureLod(screen_tex, SCREEN_UV + along * 1.5, 0.0).rgb + textureLod(screen_tex, SCREEN_UV - along * 1.5, 0.0).rgb;
			mended = mix(c, c * 0.2 + near * 0.24 + far * 0.16, much);
		}
		vec3 darkest = min(c, min(min(n, s), min(e, w)));
		vec3 brightest = max(c, max(max(n, s), max(e, w)));
		COLOR = vec4(grade(clamp(mended + (mended - (n + s + e + w) * 0.25) * strength * 0.5, darkest, brightest)), 1.0);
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
