shader_type spatial;
// Dropped items and blocks: atlas texture, baked face shading in COLOR, and a light level from the world
// (VoxelWorld.approx_light, quantized to 16 shared materials: the OpenGL renderer has no per-instance
// uniforms), so drops darken at night and in caves like the terrain does.
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform float light_level = 1.0;

void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) discard;
	ALBEDO = t.rgb * COLOR.rgb * light_level;
}
