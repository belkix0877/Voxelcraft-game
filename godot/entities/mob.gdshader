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
uniform float crumble = 9.0;        // what stands higher than this has gone to dust (entities/knight_fall.gd)
uniform vec3 dust_color : source_color = vec3(0.58, 0.55, 0.50);
uniform vec2 outlasts = vec2(99.0); // but for what stands here (x, z): that counts as 2.5 lower, so it goes last
uniform float self_glow = 0.0;      // the brightest parts of the skin glow (imps' bellies, the Tyrant's magma)
uniform float cooled = 0.0;         // 0..1 those parts go dark and cold, their edges first (the Tyrant's plates shut)
uniform float green_glow = 0.0;     // only what is bright and green does (the Mire Warden's lantern and eyes)
uniform float cold_glow = 0.0;      // only what is bluer than it is red does (the light deep in a skeleton's eyes)
uniform float scar = 0.0;           // a named beast's (entities/beast.gd): 1 a scar, 2 a second across it, 3 they glow
uniform vec4 gathers = vec4(0.0);   // a named beast about to make its move: the light that rises in it, and how far (0 none .. 1 to the top)
uniform float tall = 1.8;           // how high it stands, for that
uniform vec4 scar_face = vec4(0.0); // where its face is in the skin, in texels (left, top, right, bottom)
// true on OpenGL: light goes through the sRGB curve there so it matches Vulkan/DirectX/Metal (see
// world/terrain_common.gdshaderinc)
global uniform bool opengl_srgb;
// OpenGL with the sun casting shadows: see terrain_common.gdshaderinc's sun_add
global uniform bool sun_additive;

vec3 light_curve(vec3 l) {
	if (!opengl_srgb) return l;
	return pow(max(l, vec3(0.0)), vec3(1.0 / 2.2));
}

#include "res://world/natural_light.gdshaderinc"

// Godot 4.3's own OpenGL colour conversions (drivers/gles3/shaders/tonemap_inc.glsl), so the sun pass can
// work out exactly what the engine will do with its light
vec3 gl_linear_to_srgb(vec3 c) {
	return max(vec3(1.055) * pow(max(c, vec3(0.0)), vec3(0.416666667)) - vec3(0.055), vec3(0.0));
}
vec3 gl_srgb_to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}
// the exact inverse of gl_linear_to_srgb (0 stays 0)
vec3 gl_srgb_undo(vec3 v) {
	return pow((max(v, vec3(0.0)) + vec3(0.055)) / 1.055, vec3(2.4)) * step(vec3(1e-7), v);
}
// What DIFFUSE_LIGHT must be in Compatibility's separate sun pass so the picture matches the base pass, where
// the sun adds `d` and the engine writes srgb(albedo * d + emission). The sun pass writes srgb(albedo * D) on
// top of srgb(emission) (the base pass, sun left out), so D = undo(srgb(albedo * d + e) - srgb(e)) / albedo.
// `albedo` is ALBEDO as light() sees it (already linearised); e is the base pass's linear emission for this
// glow (the terrain's block_glow). A plain pow(d, 2.2) was right at noon but several times too dark in moonlight
// and at dusk, where sRGB's toe lives (Mike's night numbers).
vec3 sun_pass_light(vec3 d, vec3 glow, vec3 albedo) {
	vec3 e = gl_srgb_to_linear(gl_linear_to_srgb(albedo) * light_curve(glow));
	vec3 add = gl_linear_to_srgb(albedo * d + e) - gl_linear_to_srgb(e);
	return gl_srgb_undo(add) / max(albedo, vec3(1e-4));
}
// light that isn't the sun or moon, as a multiplier for the albedo (before light_curve)
vec3 glow_light(vec3 nw) {
	float facing = 0.62 + 0.38 * nw.y;
	float sky_exp = pow(clamp(sky_light, 0.0, 1.0), 1.6);
	float b = clamp(block_light, 0.0, 1.0);
	vec3 amb = opengl_srgb ? pow(sky_ambient, vec3(2.2)) : sky_ambient;   // Vulkan linearises colours set from code
	if (look.x > 0.5) return open_light(amb, nw) * sky_exp + flame_light(b, 1.0) + floor_light(min_light + brightness * 0.05, sky_exp);
	return amb * sky_exp * facing + block_light_color * (b * b * block_light_strength) + vec3(min_light + brightness * 0.05);
}

// screen-space dither threshold (interleaved gradient noise)
float dither(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

// how much of a scar this texel of the skin is: 1 the pale line, below 0 the dark edge beside it
float scar_at(vec2 px) {
	vec2 wide = scar_face.zw - scar_face.xy;
	vec2 p = floor(px - scar_face.xy);
	if (p.x < 0.0 || p.y < 0.0 || p.x >= wide.x || p.y >= wide.y) return 0.0;
	float down = (p.y + 0.5) / wide.y;
	float jag = step(0.55, fract(sin(p.y * 12.9898 + 4.1) * 43758.5453));
	float a = p.x - floor(mix(0.82, 0.5, down) * wide.x + jag);
	if (a == 0.0 && p.y < wide.y - 1.0) return 1.0;
	if (scar > 1.5) {
		float b = p.x - floor(mix(0.52, 0.94, down) * wide.x);
		if (b == 0.0 && down > 0.2 && down < 0.8) return 1.0;
	}
	return a == 1.0 && p.y < wide.y - 1.0 ? -1.0 : 0.0;
}

varying vec4 air_here;
varying float clear_sun;       // 1 in the open sun, less in a cloud's shadow
varying vec3 stands;           // where on the creature, for crumble
void vertex() {
	clear_sun = past_clouds(MODEL_MATRIX[3].xz);
	stands = VERTEX;
	air_here = air((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, CAMERA_POSITION_WORLD, sky_light);
}

void fragment() {
	vec4 t = texture(skin, UV);
	if (t.a < 0.5) discard;
	FOG = air_here;
	SPECULAR = 0.5 * pow(clamp(sky_light, 0.0, 1.0), 1.6);      // the terrain's sky_sheen()
	if (fade < 0.999 && fade < dither(FRAGCOORD.xy)) discard;
	float ash = 0.0;
	if (crumble < 8.0) {
		// texel by texel, the ones about to go pale first
		vec2 bit = floor(UV * vec2(textureSize(skin, 0)));
		float left = crumble + fract(sin(dot(bit, vec2(12.9898, 78.233))) * 43758.5453) * 0.3 - stands.y;
		if (stands.y < 1.33 && distance(stands.xz, outlasts) < 0.18) left += 2.5;
		if (left < 0.0) discard;
		ash = 1.0 - smoothstep(0.0, 0.25, left);
	}
	if (cooled > 0.0) {
		float hot = max(t.r, max(t.g, t.b));
		t.rgb = mix(t.rgb, vec3(dot(t.rgb, vec3(0.3, 0.5, 0.2))) * vec3(0.42, 0.34, 0.33), smoothstep(0.0, 0.25, cooled * 1.3 - hot) * smoothstep(0.22, 0.4, hot - min(t.g, t.b) * 0.5));
	}
	float mark = scar > 0.5 ? scar_at(UV * vec2(textureSize(skin, 0))) : 0.0;
	t.rgb = mark > 0.5 ? (scar > 2.5 ? vec3(1.0, 0.45, 0.22) : vec3(0.90, 0.74, 0.68)) : t.rgb * (1.0 + mark * 0.55);
	vec3 alb = mix(seen(t.rgb, sky_light, block_light), vec3(1.0, 0.22, 0.16), hurt * 0.55);
	alb = mix(alb, dust_color, ash * 0.8);
	if (cooled > 0.0) alb *= mix(1.0, 1.7 + 0.9 * NORMAL.y + 0.9 * NORMAL.x, cooled);      // (else folded arms can't be told from the chest)
	ALBEDO = alb;
	vec3 nw = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	EMISSION = alb * light_curve(glow_light(nw)) + vec3(0.45, 0.04, 0.02) * hurt * 0.35 + vec3(1.0, 0.42, 0.1) * burn * 0.3;
	EMISSION += t.rgb * smoothstep(0.5, 0.85, max(t.r, max(t.g, t.b))) * self_glow;
	EMISSION += t.rgb * smoothstep(0.55, 0.85, t.g) * smoothstep(1.02, 1.08, t.g / max(t.r, 0.01)) * green_glow;
	EMISSION += t.rgb * smoothstep(1.6, 2.6, t.b / max(t.r, 0.01)) * smoothstep(0.3, 0.6, t.b) * cold_glow;
	if (gathers.a > 0.0) {
		// texel by texel from the feet up, brightest where it has just got to
		vec2 bit = floor(UV * vec2(textureSize(skin, 0)));
		float up = gathers.a * 1.35 - stands.y / tall - fract(sin(dot(bit, vec2(41.17, 289.31))) * 43758.5453) * 0.3;
		float edge = smoothstep(0.0, 0.04, up) * (1.0 - smoothstep(0.04, 0.35, up));
		EMISSION += light_curve(gathers.rgb) * (smoothstep(0.0, 0.08, up) * (0.045 + 0.30 * max(t.r, max(t.g, t.b))) + edge * 0.42);
	}
	if (scar > 2.5 && mark > 0.5) EMISSION += vec3(1.0, 0.28, 0.10) * 0.5;
}

void light() {
	float gate = LIGHT_IS_DIRECTIONAL ? smoothstep(0.55, 0.95, sky_light) * clear_sun : 1.0;
	// LIGHT_COLOR arrives multiplied by PI (same as the terrain shader)
	vec3 s = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * LIGHT_COLOR * gate / PI;
	if (opengl_srgb) {
		// OpenGL leaves the light's colour in sRGB: linearise its hue, keep its intensity
		float m = max(max(s.r, s.g), max(s.b, 1e-6));
		s = m * pow(s / m, vec3(2.2));
		// the curve takes the glow and the sun together (see terrain_common's sun_add)
		vec3 g = glow_light((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		s = light_curve(g + s) - light_curve(g);
		if (sun_additive && LIGHT_IS_DIRECTIONAL) s = sun_pass_light(s, g, ALBEDO);
	}
	DIFFUSE_LIGHT += s;
}
