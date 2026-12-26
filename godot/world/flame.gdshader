shader_type spatial;
// A small fire's flames: tongues that climb, split and go out, drawn on a card that turns to face you.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, fog_disabled, shadows_disabled;
global uniform sampler2D cloud_shadows : filter_linear_mipmap, repeat_enable;
uniform float seed = 0.0;
uniform float strength = 1.0;
varying float own;                       // many flames in one draw (world/wildfire.gd) each carry a number of their own

void vertex() {
	own = seed + INSTANCE_CUSTOM.x;
	// upright, and turned about its own middle towards the eye
	vec3 mid = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - mid;
	vec3 side = normalize(vec3(to_eye.z, 0.0, -to_eye.x));
	float size = length(MODEL_MATRIX[0].xyz);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(mid + (side * VERTEX.x + vec3(0.0, VERTEX.y, 0.0)) * size, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 1.0 - UV.y);
	float t = TIME * 0.9 + own;
	// the air it heats rises faster than the flames themselves, so they tear at the top
	float slow = texture(cloud_shadows, vec2(p.x * 0.05 + own * 0.37, p.y * 0.035 - t * 0.055)).r - 0.5;
	float quick = texture(cloud_shadows, vec2(p.x * 0.11 - own * 0.21, p.y * 0.07 - t * 0.13)).g - 0.5;
	float bend = (slow * 0.55 + quick * 0.30) * p.y;
	float half_wide = 0.30 * pow(1.0 - p.y, 0.55) * (0.55 + 0.45 * smoothstep(0.0, 0.18, p.y));
	float body = 1.0 - smoothstep(half_wide * 0.35, half_wide, abs(p.x + bend));
	body *= smoothstep(1.0, 0.45, p.y + (quick + slow) * 0.75);
	body *= smoothstep(0.0, 0.05, p.y);
	float heat = body * (1.25 - p.y * 0.85);
	vec3 c = mix(vec3(0.85, 0.10, 0.01), vec3(1.0, 0.42, 0.06), smoothstep(0.15, 0.6, heat));
	c = mix(c, vec3(1.0, 0.82, 0.36), smoothstep(0.55, 1.05, heat));
	ALBEDO = c * heat * 1.7 * strength;
}
