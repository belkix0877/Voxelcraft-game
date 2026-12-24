// The water's body, shared by water.gdshader and water_ssr.gdshader (which defines WATER_SSR first).
// Translucent, rippling surface normal; 9b adds reflections, off by default (reflect_mode 0 = the original water).
#define WATER_SWELL
// a Drowned Hollow's water (world.set_murk): centre x, centre z, radius, fading out over 12 blocks; radius 0 = none
uniform vec3 murk = vec3(0.0);
// the Mire Warden's wave: direction x and z, where along it the crest is, its height
uniform vec4 swell = vec4(0.0);
// light running out through a Hollow's water from its lantern: x, z, how far it has got, strength
uniform vec4 pulse = vec4(0.0);
#include "res://world/terrain_common.gdshaderinc"

uniform vec3 deep_color : source_color = vec3(0.12, 0.30, 0.62);
uniform float opacity = 0.78;
const vec3 MURK_COLOR = vec3(0.120, 0.150, 0.050);
// 9b water quality (world.set_water_quality): 0 classic, the original look; 1 reflective, the sky's colours
// (by time of day, rain and dimension) with a Fresnel falloff; 2 mirror, also what's on screen (hills, trees,
// mobs), traced through the depth buffer: only in water_ssr.gdshader, which only Forward+ uses
uniform int reflect_mode = 0;
// the sky's top and horizon colours, as the sky shader has them this frame (world.set_sky_colors)
uniform vec3 sky_top : source_color = vec3(0.32, 0.55, 0.92);
uniform vec3 sky_horizon : source_color = vec3(0.68, 0.80, 0.95);

// natural light (natural_light.gd): the surface, a tile of slopes (red, green) and height (blue) made by tools/make_ripples.py
uniform sampler2D ripples : filter_linear_mipmap, repeat_enable;

// the colour of the water itself, linear: green-blue and clear in the shallows, dark in the deep
vec3 water_body(float blocks) {
	return mix(vec3(0.050, 0.235, 0.225), vec3(0.008, 0.052, 0.090), 1.0 - exp(-blocks * 0.30));
}

#ifdef WATER_SSR
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
const int SSR_STEPS = 32;     // march steps, each 15% longer than the last (about 60 m of reach)
const int SSR_REFINE = 5;     // halvings once the ray has passed behind something
#endif

// the sky's colour in a direction (linear), with the same gradient as sky.gdshader above the horizon; a
// reflection off water never looks below it
vec3 sky_reflection(vec3 dir_world) {
	if (air_mist.w > 0.5) return sky_air(vec3(dir_world.x, max(dir_world.y, 0.0), dir_world.z));
	float up = clamp(dir_world.y, 0.0, 1.0);
	float c = 1.0 - acos(up) / (PI * 0.5);
	return mix(code_colour(sky_horizon), code_colour(sky_top), clamp(1.0 - pow(1.0 - c, 1.0 / 0.15), 0.0, 1.0));
}

#ifdef WATER_SSR
// the view-space depth (negative z) of what's drawn at a screen point. Forward+ only: its depth is already
// the NDC z (OpenGL would need depth * 2 - 1), and the inverse projection undoes the reverse-Z mapping.
float view_depth(vec2 uv, mat4 inv_proj) {
	float d = textureLod(depth_tex, uv, 0.0).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, d, 1.0);
	return v.z / v.w;
}

vec2 to_screen(vec3 p, mat4 proj) {
	vec4 c = proj * vec4(p, 1.0);
	return c.xy / c.w * 0.5 + 0.5;
}

// marches the reflected ray from the water through the depth buffer. Returns the colour it hits and how far to
// trust it (a): faded towards the screen's edges and the end of its reach, 0 when it leaves the screen or
// reaches the sky, so the sky colour shows there instead.
vec4 trace_screen(vec3 origin, vec3 dir, mat4 proj, mat4 inv_proj) {
	float step_len = 0.25;
	vec3 p = origin;
	vec3 last = origin;
	for (int i = 0; i < SSR_STEPS; i++) {
		last = p;
		p += dir * step_len;
		step_len *= 1.15;
		if (p.z > -0.05) break;   // came back past the camera's near plane
		vec2 uv = to_screen(p, proj);
		if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) break;
		float behind = view_depth(uv, inv_proj) - p.z;   // > 0 once the ray is past the surface drawn there
		if (behind > 0.0 && behind < step_len * 2.0 + 0.3) {
			// halve the last step until the hit is exact
			vec3 a = last;
			vec3 b = p;
			for (int j = 0; j < SSR_REFINE; j++) {
				vec3 m = (a + b) * 0.5;
				if (view_depth(to_screen(m, proj), inv_proj) - m.z > 0.0) {
					b = m;
				} else {
					a = m;
				}
			}
			vec2 hit = to_screen(b, proj);
			vec2 edge = smoothstep(vec2(0.0), vec2(0.08), hit) * (1.0 - smoothstep(vec2(0.92), vec2(1.0), hit));
			float reach = 1.0 - float(i) / float(SSR_STEPS);
			return vec4(textureLod(screen_tex, hit, 0.0).rgb, edge.x * edge.y * reach);
		}
		if (behind >= step_len * 2.0 + 0.3) break;   // passed behind a thin edge: nothing to reflect there
	}
	return vec4(0.0);
}
#endif

void fragment() {
	FOG = air_is_close() ? air(world_pos, CAMERA_POSITION_WORLD, 1.0) : air_here;
	vec2 p = world_pos.xz;
	float mk = murk.z > 0.0 ? 1.0 - smoothstep(murk.z, murk.z + 12.0, distance(p, murk.xy)) : 0.0;
	// the face as the mesh has it, before any ripples (NORMAL is a view direction; Godot turns it round for a face seen from behind)
	vec3 up_n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	bool top = up_n.y > 0.5;
	bool natural = look.x > 0.5 && COLOR.b < 0.5 && mk < 0.9 && up_n.y > -0.3;
	if (!natural || mk > 0.0) {
		vec4 t = atlas_texture(UV);
		float tt = TIME * 0.8;
		vec2 g = vec2(cos(p.x * 1.9 + tt * 1.7) * 0.5 + cos((p.x + p.y) * 3.1 + tt * 2.3) * 0.3,
		              cos(p.y * 1.7 + tt * 1.4) * 0.5 + cos((p.y - p.x) * 2.7 + tt * 2.0) * 0.3) * 0.06;
		vec3 wn = normalize(vec3(g.x, 1.0, g.y));
		if (abs(NORMAL.y) > 0.5 || (reflect_mode > 0 && top)) NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
		// deep_color is used as a linear value on Vulkan (an unset default isn't converted): sRGB on OpenGL
		ALBEDO = mix(t.rgb, light_curve(deep_color), 0.35);
		// slow swells show in it, since it mirrors little
		ALBEDO = mix(ALBEDO, light_curve(MURK_COLOR) * (0.7 + 0.6 * dot(t.rgb, vec3(0.333)) + 4.0 * (g.x + g.y)), mk * 0.92);
		float body = mix(opacity, 0.93, mk);
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		ALPHA = clamp(body + fres * 0.2, 0.0, 1.0);
		ROUGHNESS = 0.08;
		METALLIC = 0.0;
		// the engine mirrors the sky in it, so only where the water sees the sky: in caves and flooded halls it shone bright blue
		SPECULAR = 0.6 * clamp(sky_exposure(), 0.0, 1.0) * (1.0 - 0.7 * mk);
		EMISSION = ALBEDO * light_curve(glow_light(vec3(0.0, 1.0, 0.0)) * 0.8);
		if (mk > 0.0) {
			// foam along the wave's crest
			float wd = dot(p, swell.xy) - swell.z;
			float foam = swell.w * exp(-wd * wd * 1.6) * (0.6 + 6.0 * abs(g.x));
			// the pulse: brightest at its running edge, a glow behind it
			float pd = distance(p, pulse.xy);
			float lit = pulse.w * (1.0 - smoothstep(pulse.z - 1.5, pulse.z, pd)) * (0.45 + 0.55 * exp(-pow((pulse.z - pd) * 0.35, 2.0)) + 1.2 * (g.x + g.y));
			EMISSION += (vec3(0.42, 0.46, 0.34) * foam + vec3(0.42, 0.74, 0.30) * max(lit, 0.0)) * mk;
		}
		if (reflect_mode > 0 && top) {
			vec3 r = reflect(-VIEW, NORMAL);
			// the sky only where the water sees it (not in caves or under a roof)
			vec3 refl = sky_reflection((INV_VIEW_MATRIX * vec4(r, 0.0)).xyz) * sky_exposure();
#ifdef WATER_SSR
			if (reflect_mode > 1) {
				vec4 hit = trace_screen(VERTEX, r, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
				refl = mix(refl, hit.rgb, hit.a);
			}
#endif
			// Schlick's Fresnel for water: about 2% straight down, nearly a mirror at a grazing angle
			float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
			f *= 1.0 - 0.6 * mk;
			ALBEDO *= 1.0 - f;
			EMISSION = EMISSION * (1.0 - f) + light_curve(refl) * f;
			ALPHA = clamp(body + f * (1.0 - body), 0.0, 1.0);
		}
	}
	// from above, and the sides of falls: the natural water, giving way to a Hollow's murk
	if (natural) {
		float blocks = COLOR.r * 10.0;
		vec3 a = texture(ripples, p * 0.23 + vec2(0.040, 0.025) * TIME).rgb;
		vec3 b = texture(ripples, vec2(p.y, -p.x) * 0.061 + vec2(-0.014, 0.019) * TIME).rgb;
		vec3 n = up_n;
		if (top) {
			vec2 slope = (a.rg - 0.5) * 0.20 + (b.rg - 0.5) * 0.34;
			slope *= mix(0.45, 1.0, smoothstep(0.0, 4.0, blocks));      // calmer by the shore
			n = normalize(vec3(slope.x, 1.0, slope.y));
			NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
		}
		float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float f = 0.02 + 0.98 * pow(1.0 - nv, 5.0);
		// looking across the water you look through more of it
		float through = blocks / max(nv, 0.30);
		float thick = clamp(1.0 - exp(-through * 0.30), 0.10, 0.97);
		vec3 water = seen_linear(water_body(blocks), lightv.x, lightv.y);
		vec3 glow = glow_light(vec3(0.0, 1.0, 0.0));
		vec3 lit = water * glow;
		vec3 r = reflect(-VIEW, NORMAL);
		vec3 refl = sky_reflection((INV_VIEW_MATRIX * vec4(r, 0.0)).xyz) * sky_exposure();
#ifdef WATER_SSR
		if (reflect_mode > 1) {
			vec4 hit = trace_screen(VERTEX, r, PROJECTION_MATRIX, INV_PROJECTION_MATRIX);
			refl = mix(refl, hit.rgb, hit.a);
		}
#endif
		// a broken line of foam where it laps the shore
		float lap = COLOR.g + 0.05 * sin(TIME * 0.9 + (p.x + p.y) * 0.35);
		float froth = top ? smoothstep(0.34, 0.56, lap + (a.b - 0.5) * 0.9 + (b.b - 0.5) * 0.4) * smoothstep(0.02, 0.20, COLOR.g) * 0.6 : 0.0;
		vec3 foam = vec3(0.72, 0.80, 0.82) * glow;
		float alpha = mix(thick, 1.0, f);
		vec3 col = (lit * thick * (1.0 - f) + refl * f) / max(alpha, 0.01);
		col = mix(col, foam, froth);
		float keep = smoothstep(0.0, 0.9, mk);
		ROUGHNESS = 0.08;
		ALBEDO = mix(light_curve(mix(water * thick * (1.0 - f) / max(alpha, 0.01), vec3(0.72, 0.80, 0.82), froth)), ALBEDO, keep);
		EMISSION = mix(light_curve(col), EMISSION, keep);
		ALPHA = mix(max(alpha, froth), ALPHA, keep);
		SPECULAR = 0.0;
	}
}

// the sun and moon light (and glint on) water only where it sees the sky, like the terrain around it: without
// this, water in caves and under trees shone in full sun whenever shadows were off
void light() {
	float gate = LIGHT_IS_DIRECTIONAL ? smoothstep(0.55, 0.95, lightv.x) * clear_sun : 1.0;
	vec3 s = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * sun_light_colour(LIGHT_COLOR) * gate / PI;
	DIFFUSE_LIGHT += sun_add(s, opengl_srgb ? glow_light(vec3(0.0, 1.0, 0.0)) * 0.8 : vec3(0.0), LIGHT_IS_DIRECTIONAL, ALBEDO);
	vec3 h = normalize(LIGHT + VIEW);
	float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), 120.0) * SPECULAR_AMOUNT * 0.25;
	if (look.x > 0.5 && LIGHT_IS_DIRECTIONAL) {
		// the sun's path on the water: a tight sparkle in a wide soft gleam
		float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
		spec = pow(nh, 900.0) * 1.6 + pow(nh, 90.0) * 0.10;
	}
	SPECULAR_LIGHT += spec * ATTENUATION * LIGHT_COLOR * gate;
}
