// The sky (every dimension): a gradient from the horizon to the top, and, in the Overworld, the sun with
// a soft glow, a moon the sun lights from wherever it stands, and twinkling stars that turn with the
// night. Set through VoxelSky (world/sky_material.gd).
shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.32, 0.55, 0.92);
uniform vec3 sky_horizon_color : source_color = vec3(0.68, 0.80, 0.95);
uniform vec3 ground_horizon_color : source_color = vec3(0.68, 0.80, 0.95);
uniform vec3 ground_bottom_color : source_color = vec3(0.68, 0.80, 0.95);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);      // toward the sun
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform float sun_alpha = 1.0;                   // 0 hides the sun (rain, other dimensions)
uniform vec3 sun_color : source_color = vec3(1.0, 0.96, 0.78);
uniform float moon_alpha = 1.0;
uniform float star_alpha = 0.0;                  // the night's stars (0 by day and in rain)
uniform float star_spin = 0.0;                   // the sun's angle: stars wheel round with the night
uniform vec3 star_axis = vec3(0.0, 0.0, 1.0);    // round this
uniform sampler2D cover_tex : source_color, filter_linear;
uniform float cover_alpha = 0.0;                 // the Skyreach's fixed starfield

const float SUN_R = 0.045;                       // angular radius (radians)
const float MOON_R = 0.035;
const float STAR_GRID = 110.0;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// stars: one chance per cell of a 3D grid laid over the sphere of directions (t: TIME, which the
// OpenGL renderer only allows in sky() itself)
float stars(vec3 d, float t) {
	vec3 p = d * STAR_GRID;
	vec3 cell = floor(p);
	float pick = hash13(cell);
	if (pick > 0.0075) {
		return 0.0;
	}
	vec3 at = normalize(cell + 0.25 + 0.5 * hash33(cell));
	float dist = length(d - at) * STAR_GRID;
	float bright = 0.5 + 0.5 * fract(pick * 977.0);
	float twinkle = 0.7 + 0.3 * sin(t * (2.0 + mod(floor(pick * 4000.0), 3.0)) + pick * 12989.8);
	return smoothstep(0.24, 0.0, dist) * bright * twinkle * 1.7;
}

// true on OpenGL (Settings sets it): Vulkan/DirectX/Metal linearise the colours set from code and blend the
// gradient in linear space; OpenGL blends the sRGB values, which made dusk and night skies darker and duller on
// the Mac. There the colours are linearised here and the result turned back at the end.
global uniform bool opengl_srgb;

// a colour written here as sRGB, to linear on every renderer (lin() only converts where the renderer needs it,
// but literals are taken as linear on Vulkan/DirectX, so dusk came out pale there: Mike's Forward+ check)
vec3 srgb(vec3 c) { return pow(max(c, vec3(0.0)), vec3(2.2)); }

vec3 lin(vec3 c) {
	return opengl_srgb ? pow(max(c, vec3(0.0)), vec3(2.2)) : c;
}

// the natural light's sky (Settings "lighting"): the blue deepens slowly from the horizon to the top, the air round the sun
// is bright, and clouds stand in it. main.gd then keeps the engine's fog off the sky, which had greyed it.
uniform bool natural = false;
#include "res://world/air.gdshaderinc"
#include "res://world/clouds.gdshaderinc"
uniform vec4 veil = vec4(0.0);                   // snow or dust in the air: sRGB, and how thick
uniform float moon_ring = 0.0;                   // 0 none .. 1: snow on its way (world/storm.gd)
uniform float rainbow = 0.0;                     // 0 none .. 1, opposite the sun as the rain moves off (world/storm.gd)

// the polar winter's lights: curtains that hang in long slow folds, sea green at the foot and violet above
uniform float lights = 0.0;                      // 0 none .. 1 (world/skyglass.gd): nothing of this is worked out at 0

float soft_noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash13(vec3(i, 7.0)), hash13(vec3(i + vec2(1.0, 0.0), 7.0)), f.x),
		mix(hash13(vec3(i + vec2(0.0, 1.0), 7.0)), hash13(vec3(i + vec2(1.0, 1.0), 7.0)), f.x), f.y);
}

vec3 polar_lights(vec3 d, float t, float grain) {
	vec3 sum = vec3(0.0);
	for (int i = 0; i < 18; i++) {
		float up = (float(i) + grain) / 18.0;
		vec2 p = d.xz * (1.0 + 0.60 * up) / (d.y + 0.16);
		float fold = soft_noise(p * 0.7 + vec2(t * 0.013, 0.0));
		float u = p.y * 0.42 + fold * 0.95 + 0.16 * soft_noise(p * 2.3 - vec2(t * 0.021, 0.0));
		float band = exp(-abs(fract(u) - 0.5) * 17.0);
		float ray = 0.45 + 0.55 * soft_noise(vec2(p.x * 5.0 + fold * 6.0, t * 0.09));
		float there = smoothstep(0.30, 0.70, soft_noise(p * 0.33 + vec2(t * 0.006, 3.7)));
		vec3 c = mix(vec3(0.10, 0.95, 0.62), vec3(0.42, 0.16, 0.95), smoothstep(0.10, 0.95, up));
		sum += c * band * ray * there * exp(-up * 1.7);
	}
	return sum * 0.107 * smoothstep(0.02, 0.24, d.y);
}

// the colours of a rainbow, from its inside (0) to its outside (1)
vec3 bow(float at) {
	vec3 c = clamp(vec3(1.5) - abs(vec3(at) * 4.0 - vec3(3.1, 2.0, 0.9)), 0.0, 1.0);
	c.r += 0.35 * smoothstep(0.22, 0.0, at);                                    // the violet edge
	return c * smoothstep(0.0, 0.18, at) * smoothstep(1.0, 0.82, at);
}

void sky() {
	vec3 d = EYEDIR;
	float v = acos(clamp(d.y, -1.0, 1.0));
	vec3 col;
	if (natural) {
		col = sky_air(d);
	} else if (d.y >= 0.0) {
		float c = 1.0 - v / (PI * 0.5);
		col = mix(lin(sky_horizon_color), lin(sky_top_color), clamp(1.0 - pow(1.0 - c, 1.0 / 0.15), 0.0, 1.0));
	} else {
		float c = (v - PI * 0.5) / (PI * 0.5);
		col = mix(lin(ground_horizon_color), lin(ground_bottom_color), clamp(1.0 - pow(1.0 - c, 1.0 / 0.02), 0.0, 1.0));
	}
	if (cover_alpha > 0.0) {
		col += lin(texture(cover_tex, SKY_COORDS).rgb) * cover_alpha;
	}
	// the sun, the moon and the stars stay out of the ambient light the sky gives the world
	if (!AT_CUBEMAP_PASS) {
		// below the horizon they sink behind the far land and the fog
		float above = smoothstep(-0.06, 0.02, d.y);
		if (star_alpha > 0.0) {
			float s = sin(-star_spin), k = cos(-star_spin);
			vec3 r = d * k + cross(star_axis, d) * s + star_axis * dot(star_axis, d) * (1.0 - k);
			col += vec3(0.95, 0.96, 1.0) * stars(r, TIME) * star_alpha * above;
		}
		if (sun_alpha > 0.0) {
			// (sky_air has these bands too, for the natural sky)
			// dawn and dusk: a warm band along the horizon, strongest toward the sun, and a faint pink band on
			// the far side, fading out as the sun climbs past ~h 0.3 or sinks below ~-0.2 (same curve as
			// Weather.dusk_glow, which tints the clouds and the fog to match). Noon and night are unchanged.
			float low = smoothstep(-0.2, -0.02, sun_dir.y) * (1.0 - smoothstep(0.06, 0.32, sun_dir.y));
			if (low > 0.0 && !natural) {
				vec2 sh = normalize(sun_dir.xz + vec2(1e-5, 0.0));
				vec2 dh = normalize(d.xz + vec2(1e-5, 0.0));
				float az = dot(dh, sh);
				float band = exp(-max(d.y, 0.0) * 5.0) * smoothstep(-0.12, 0.0, d.y);
				float toward = pow(0.5 + 0.5 * az, 3.0);
				float away = pow(0.5 - 0.5 * az, 3.0);
				vec3 warm = mix(vec3(1.0, 0.42, 0.16), vec3(1.0, 0.62, 0.38), clamp(d.y * 4.0, 0.0, 1.0));
				col += srgb(warm) * band * toward * low * 0.55 * sun_alpha;
				col += srgb(vec3(0.85, 0.55, 0.65)) * band * away * low * 0.12 * sun_alpha;
			}
			float a = acos(clamp(dot(d, sun_dir), -1.0, 1.0));
			float disc = smoothstep(SUN_R, SUN_R * 0.86, a);
			float halo = pow(max(1.0 - a / (SUN_R * 4.0), 0.0), 2.2) * 0.35;
			col = mix(col, lin(sun_color) * 1.25, clamp(disc + halo, 0.0, 1.0) * sun_alpha * above);
		}
		if (lights > 0.0 && d.y > 0.02) col += polar_lights(d, TIME, fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))))) * lights;
		vec3 m = moon_dir;
		float facing = dot(d, m);
		if (moon_ring > 0.0 && facing > 0.90) {
			// light bent in high ice: a pale ring well clear of the moon, its inner edge sharp and a little red, the sky inside it darker
			float o = (acos(min(facing, 1.0)) - 0.30) / 0.035;
			float ring = smoothstep(-0.7, 0.1, o) * exp(-max(o, 0.0) * 1.3);
			col *= 1.0 - 0.07 * moon_ring * moon_alpha * (1.0 - smoothstep(-1.2, 0.0, o));
			col += mix(vec3(0.62, 0.55, 0.52), vec3(0.50, 0.62, 0.85), smoothstep(0.0, 0.5, o)) * ring * 0.075 * moon_ring * moon_alpha * above;
		}
		if (moon_alpha > 0.0 && facing > 0.99) {
			// the disc in its own 2D frame: x across the sky's path, y up the path
			vec3 right = normalize(cross(m, vec3(0.0, 0.02, 1.0)));
			vec3 up = cross(right, m);
			vec2 uv = vec2(dot(d, right), dot(d, up)) / MOON_R;
			float r = length(uv);
			float disc = smoothstep(1.0, 0.9, r);
			// a ball, lit by the sun from where the sun is
			vec3 ball = right * uv.x + up * uv.y - m * sqrt(max(1.0 - r * r, 0.0));
			float lit = smoothstep(-0.06, 0.12, dot(ball, sun_dir));
			float full = 0.5 - 0.5 * dot(m, sun_dir);
			float day = smoothstep(-0.12, 0.15, sun_dir.y);
			float grain = 0.92 + 0.08 * sin(uv.x * 11.5) * sin(uv.y * 9.5);
			vec3 moon = vec3(1.25, 1.3, 1.4) * mix(0.1, 1.0, lit) * grain;
			float glow = pow(max(1.0 - r / 4.0, 0.0), 2.2) * 0.12;
			// by day only its lit side shows, pale before the blue
			col = mix(col, mix(moon, max(col * 1.25, vec3(0.80, 0.86, 0.94)), day), disc * mix(mix(0.3, 0.0, day), mix(1.0, 0.62, day), lit) * moon_alpha * above);
			col += vec3(0.7, 0.8, 1.0) * glow * moon_alpha * above * full * (1.0 - day);
		}
		if (natural && cloud_steps > 0 && d.y > 0.0) {
			col = clouds(col, sky_air(normalize(vec3(d.x, 0.02, d.z))), d, fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))));
		}
		if (rainbow > 0.0 && d.y > -0.05) {
			// 42 degrees round the point opposite the sun; a second, fainter and turned about, at 51
			float a = degrees(acos(clamp(dot(d, -sun_dir), -1.0, 1.0)));
			vec3 c = bow((a - 40.2) / 2.6) + 0.28 * bow((54.0 - a) / 3.6);
			c += 0.05 * smoothstep(41.0, 30.0, a) * step(a, 41.0);                 // the sky inside it is a little lighter
			float band = clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0) * rainbow * smoothstep(-0.03, 0.10, d.y);
			col *= 1.0 - 0.28 * band;                                               // (so it shows before a white cloud too)
			col += c * rainbow * 0.34 * smoothstep(-0.03, 0.10, d.y) * (0.35 + 0.65 * smoothstep(0.0, 0.5, dot(col, vec3(0.33))));
		}
	}
	if (veil.a > 0.0) col = mix(col, lin(veil.rgb) * (1.0 + 0.10 * clamp(d.y, 0.0, 1.0)), veil.a * (1.0 - 0.10 * clamp(d.y, 0.0, 1.0)));
	COLOR = opengl_srgb ? pow(max(col, vec3(0.0)), vec3(1.0 / 2.2)) : col;
}
