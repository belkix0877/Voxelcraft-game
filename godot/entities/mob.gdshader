shader_type spatial;
// Creatures: the characters.png skin, lit the same way as the terrain (world/terrain_common.gdshaderinc):
// the engine's ambient is off; sky ambient × how much sky the mob sees + warm block light are added as
// emission, and the sun/moon only reaches mobs that see the sky. Light levels are per mob (set by
// MobModel from MobLight), so a zombie in a cave is as dark as the cave.
render_mode cull_disabled, diffuse_lambert, specular_disabled, ambient_light_disabled;

uniform sampler2D skin : source_color, filter_nearest, repeat_disable;
uniform vec3 sky_ambient : source_color = vec3(0.33, 0.37, 0.45);
uniform float brightness = 0.5;
uniform vec3 block_light_color : source_color = vec3(1.0, 0.70, 0.42);
uniform float block_light_strength = 1.35;
uniform float min_light = 0.035;
// per mob
uniform float sky_light = 1.0;      // 0..1
uniform float block_light = 0.0;    // 0..1
uniform float hurt = 0.0;           // red flash 0..1
uniform float burn = 0.0;           // on fire 0..1
uniform float fade = 1.0;           // 1 solid .. 0 gone (dithered, stays in the opaque pass)
uniform float self_glow = 0.0;      // the brightest parts of the skin glow (imps' bellies, the Tyrant's magma)

// screen-space dither threshold (interleaved gradient noise)
float dither(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void fragment() {
	vec4 t = texture(skin, UV);
	if (t.a < 0.5) discard;
	if (fade < 0.999 && fade < dither(FRAGCOORD.xy)) discard;
	vec3 alb = mix(t.rgb, vec3(1.0, 0.22, 0.16), hurt * 0.55);
	ALBEDO = alb;
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float facing = 0.62 + 0.38 * nw.y;
	float sky_exp = pow(clamp(sky_light, 0.0, 1.0), 1.6);
	float b = clamp(block_light, 0.0, 1.0);
	vec3 glow = sky_ambient * sky_exp * facing + block_light_color * (b * b * block_light_strength) + vec3(min_light + brightness * 0.05);
	EMISSION = alb * glow + vec3(0.45, 0.04, 0.02) * hurt * 0.35 + vec3(1.0, 0.42, 0.1) * burn * 0.3;
	EMISSION += t.rgb * smoothstep(0.5, 0.85, max(t.r, max(t.g, t.b))) * self_glow;
}

void light() {
	float gate = smoothstep(0.55, 0.95, sky_light);
	// LIGHT_COLOR arrives multiplied by PI (same as the terrain shader)
	DIFFUSE_LIGHT += clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * gate / PI;
}
