shader_type spatial;
// What swims just under the top of the water, drawn once more over it. The water's own thickness goes by how deep its bed
// lies, so a fish near the top would be as dim as the bottom: this gives it back what only so much water would leave.
// (The second pass of the fishes' materials, entities/fishes.gd; the first is entities/drop_item.gdshader.)
render_mode unshaded, cull_back, depth_draw_never;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform float light_level = 1.0;
uniform float top = 46.9;
global uniform bool opengl_srgb;
varying float under;

void vertex() { under = max(top - (MODEL_MATRIX * vec4(VERTEX, 1.0)).y, 0.0); }

void fragment() {
	vec4 t = texture(atlas, UV);
	vec3 l = COLOR.rgb * mix(1.0, light_level, COLOR.a);
	if (opengl_srgb) l = pow(max(l, vec3(0.0)), vec3(1.0 / 2.2));
	// red goes first in water
	ALBEDO = t.rgb * l * mix(vec3(1.0), vec3(0.62, 0.92, 0.95), clamp(under * 0.6, 0.0, 1.0));
	ALPHA = 0.78 * exp(-under * 0.5);
}
