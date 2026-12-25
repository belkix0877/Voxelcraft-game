shader_type spatial;
// A blueprint's ghost (world/ghost.gd): the blocks that are still to come, washed in blue like a drawing, their edges in ink.
// ghost_depth.gdshader goes first.
render_mode unshaded, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform vec4 ink : source_color = vec4(0.72, 0.90, 1.0, 1.0);
uniform vec4 wash : source_color = vec4(0.30, 0.52, 0.72, 1.0);
uniform float strength = 1.0;

void vertex() {
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	VERTEX += (eye - VERTEX) * 0.0008;      // a hair nearer than its own depth
}

void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) discard;
	vec2 e = min(UV2, 1.0 - UV2);
	vec2 w = fwidth(UV2);
	float line = 1.0 - smoothstep(0.012, 0.012 + max(w.x, w.y) * 1.3, min(e.x, e.y));
	float beat = 0.90 + 0.10 * sin(TIME * 2.2);
	ALBEDO = mix(mix(wash.rgb, t.rgb, 0.62) * COLOR.rgb, ink.rgb, line * 0.8);
	ALPHA = (0.66 + 0.24 * line) * beat * strength;
}
