shader_type spatial;
// The first pass of a blueprint's ghost (world/ghost.gd): only its depth, so that the ink drawn after it (ghost.gdshader) shows
// the front of it and not everything behind that at once.
render_mode unshaded, cull_back, depth_draw_always, shadows_disabled, fog_disabled;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;

void fragment() {
	if (texture(atlas, UV).a < 0.5) discard;
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
