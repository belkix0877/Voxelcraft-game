shader_type canvas_item;
// A picture out of focus and a little darker, more so on the left where the words are: the last frame behind the pause
// menu or the end of a life, and where you last stood behind the loading screen. The picture is a tiny one (WorldPicture.soft). (Not the screen's own smaller copies: on OpenGL those come out black.)
uniform sampler2D view : repeat_disable, filter_linear;
uniform bool has_view = false;
uniform float amount = 0.0;      // 0 the world as it is .. 1 blurred
uniform float grey = 0.0;        // how much of its colour it has lost (the end of a life)
uniform vec2 fit = vec2(1.0);    // the part of the picture that fills the window, if its shape has changed
uniform vec3 tint = vec3(0.055, 0.05, 0.043);

void fragment() {
	float shade = 0.30 + 0.42 * (1.0 - smoothstep(0.0, 0.62, UV.x));
	if (has_view) {
		vec2 at = (UV - 0.5) * fit + 0.5;
		vec2 px = 1.0 / vec2(textureSize(view, 0));
		vec3 c = texture(view, at).rgb * 0.20;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.7853982;
			vec2 way = vec2(cos(a), sin(a)) * px;
			c += texture(view, at + way * 0.9).rgb * 0.06 + texture(view, at + way * 2.0).rgb * 0.04;
		}
		c = mix(c, dot(c, vec3(0.30, 0.59, 0.11)) * vec3(0.96, 0.98, 1.06), grey);
		COLOR = vec4(mix(c, tint, shade), amount);
	} else {
		COLOR = vec4(tint, shade * amount);
	}
}
