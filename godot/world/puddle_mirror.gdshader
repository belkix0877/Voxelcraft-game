shader_type spatial;
// Realistic, in the wet: a second look at the near ground (terrain_real's next pass) that lays the mirrored land into its
// puddles: trees, houses and hills, followed through the picture already drawn. Forward+ only.
render_mode unshaded, blend_mix, cull_back, depth_draw_never, fog_disabled, shadows_disabled;
#include "res://world/terrain_common.gdshaderinc"
#include "res://world/rich.gdshaderinc"
#include "res://world/screen_trace.gdshaderinc"

void fragment() {
	gloss = 0.0;
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	if (n.y < 0.9 || lightv.x < 0.8 || is_cell(UV, LAVA_CELL)) discard;
	bool grass = is_cell(UV, LAWN_CELL) || is_cell(UV, MOSS_CELL);
	vec2 cell = floor(UV / 256.0);
	float mean = dot(textureLod(atlas_smooth, (cell + 0.5) / 16.0, 5.0).rgb, vec3(0.333));
	float pool = puddle(world_pos, n, lightv.x, grass ? 0.10 : 0.40, 0.0) * (1.0 - smoothstep(0.55, 0.80, mean));
	if (pool < 0.05) discard;
	float far = distance(world_pos, CAMERA_POSITION_WORLD);
	vec2 rings = far < 40.0 ? drop_rings(world_pos.xz, TIME, look.w * (1.0 - smoothstep(18.0, 40.0, far))) : vec2(0.0);
	vec3 face = normalize((VIEW_MATRIX * vec4(normalize(vec3(rings.x, 1.0, rings.y)), 0.0)).xyz);
	vec4 hit = trace_screen(VERTEX, reflect(-VIEW, face), PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
	float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(face, VIEW), 0.0, 1.0), 5.0);
	ALBEDO = hit.rgb;
	ALPHA = hit.a * pool * ((grass ? 0.22 : 0.46) + 0.54 * f) * (1.0 - air_here.a);
}
