shader_type canvas_item;
// 8a: a contrast-adaptive sharpen of the 3D image after it is scaled up to the window (render scale below
// 100%, a Retina screen drawn at normal density, dynamic resolution). Used on OpenGL, which has no FSR; on
// Vulkan, DirectX and Metal the FSR 1 upscaler sharpens instead (main.gd _apply_render_scale).
// Each pixel is pushed away from the average of its four neighbours, by less where the neighbourhood already
// has strong contrast, and never past the neighbours' own range, so edges get crisper without bright halos.
// 8d: the same pass applies the colour look (saturation, contrast, a shadow/highlight tint) on every renderer,
// so OpenGL and Vulkan get the same grade. Classic, the default, draws no pass at all.
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
// 0..1; set from the render scale by sharpen_layer.gd (more when the image was scaled up more)
uniform float strength = 0.5;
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

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	if (strength <= 0.0) {
		COLOR = vec4(grade(c), 1.0);
		return;
	}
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
