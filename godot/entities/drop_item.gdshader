shader_type spatial;
// Dropped items and blocks: atlas texture, baked face shading in COLOR, and a light level from the world
// (VoxelWorld.approx_light, quantized to 16 shared materials: the OpenGL renderer has no per-instance
// uniforms; a flame or a lantern's glass is marked with alpha 0 and stays bright), so drops darken at night and in caves like the terrain does.
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform float light_level = 1.0;
// true on OpenGL: light goes through the sRGB curve there so it matches Vulkan/DirectX/Metal (see
// world/terrain_common.gdshaderinc)
global uniform bool opengl_srgb;
vec3 light_curve(vec3 l) {
	if (!opengl_srgb) return l;
	return pow(max(l, vec3(0.0)), vec3(1.0 / 2.2));
}

void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) discard;
	ALBEDO = t.rgb * light_curve(COLOR.rgb * mix(1.15, light_level, COLOR.a));   // alpha 0: it gives its own light
}
