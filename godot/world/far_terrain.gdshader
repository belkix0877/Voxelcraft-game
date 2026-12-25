shader_type spatial;
// Far terrain (world/far_terrain.gd): flat-coloured blocky land beyond the render distance. Lit like the
// terrain (sun Lambert, sky ambient, the brightness floor) so the two match where they meet, but unshaded:
// the sun is worked out per vertex, which is exact on flat faces and skips the engine's light pass. It is cut
// away over every chunk column that has a real mesh (chunk_mask), so it never shows through real terrain.
render_mode cull_back, unshaded;

uniform vec3 sky_ambient : source_color = vec3(0.45, 0.5, 0.6);
uniform float brightness = 0.5;
uniform sampler2D chunk_mask : filter_nearest, repeat_disable;   // 1 = that chunk column has a real mesh
uniform vec2 mask_origin = vec2(-100000.0);   // chunk coordinates of texel (0, 0)
uniform float mask_size = 64.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);   // towards the sun or moon
uniform vec3 sun_color = vec3(0.0);           // its colour × energy (linear)
uniform vec3 horizon : source_color = vec3(0.68, 0.80, 0.95);   // the sky at the horizon, which open water reflects
// true on OpenGL, which works in sRGB end to end (Settings sets it): the tile colours (linear, from
// far_terrain.gd) are turned back into sRGB and the light goes through the sRGB curve, as the real terrain's
// does (world/terrain_common.gdshaderinc); without it the far land drew near-black on the Mac.
global uniform bool opengl_srgb;

vec3 light_curve(vec3 l) {
	return opengl_srgb ? pow(max(l, vec3(0.0)), vec3(1.0 / 2.2)) : l;
}
#include "res://world/natural_light.gdshaderinc"
#include "res://world/seasons.gdshaderinc"

// how you have treated the land (world/care.gd): one dot a region of 64 blocks, 0.5 as it always was
uniform sampler2D care_map : filter_linear, repeat_enable;
uniform float care_on = 0.0;

// grass and leaves (WorldGen.GROWS in their alpha; pines are evergreen) go to straw on worn-out land and deepens where it thrives, as Care.coloured() and dried() have it near by
vec3 cared(vec3 c, float alpha, vec2 at) {
	if (alpha < 0.5 || alpha > 0.8) return c;
	float m = (texture(care_map, at / 4096.0).r * 255.0 - 128.0) / 127.0 * care_on;
	if (m >= 0.0) return c * vec3(1.0 - 0.28 * m, 1.0 + 0.04 * m, 1.0 - 0.3 * m);
	vec3 thin = c * mix(vec3(1.0), vec3(1.9, 0.75, 1.2), -m);
	vec3 straw = dot(c, vec3(0.30, 0.59, 0.11)) * vec3(1.80, 1.48, 0.62);
	return mix(thin, straw, smoothstep(0.45, 1.0, -m));
}

// the seasons as the near land has them (terrain_common.gdshaderinc), in broad strokes. up: whether the face looks up
varying vec2 clim;
vec3 in_season(vec3 c, float alpha, vec3 at, float up) {
	if (season.w < 0.5) return c;
	vec4 l = leaves_now(clim.y);
	float lum = dot(c, LUMA);
	if (alpha > 0.5 && alpha < 0.70) {         // a wood
		vec2 m = textureLod(cloud_shadows, (at.xz + at.y * 0.3) / 230.0, 3.0).rg;
		float own = clamp((m.x - 0.5) * 2.4 + 0.5, 0.0, 1.0);
		float hue = clamp((m.y - 0.5) * 2.6 + 0.5, 0.0, 1.0);
		vec3 gold = mix(mix(vec3(3.30, 2.05, 0.20), vec3(3.30, 1.05, 0.10), smoothstep(0.0, 0.55, hue)), vec3(2.55, 0.32, 0.10), smoothstep(0.5, 1.0, hue));
		c = mix(c, lum * gold, smoothstep(own * 0.45, own * 0.45 + 0.5, l.x));
		c = mix(c, vec3(0.115, 0.088, 0.062), l.y * 0.8);       // bare boughs
		c *= mix(vec3(1.0), vec3(1.10, 1.14, 0.72), l.z);
	} else if (alpha > 0.5 && alpha < 0.8) {
		c = mix(c * mix(vec3(1.0), vec3(1.06, 1.10, 0.80), l.z), lum * vec3(1.7, 1.22, 0.55), l.w * 0.75);
	}
	if (clim.x < -0.10) return c;
	float ragged = textureLod(cloud_shadows, at.xz / 23.0, 1.0).r - 0.5;
	float snow = smoothstep(0.0, 0.10, clim.x + ragged * 0.22);
	if (alpha < 0.5) return mix(c, vec3(0.42, 0.56, 0.68), smoothstep(0.17, 0.23, clim.x + ragged * 0.08));     // (water takes longer: world/frost.gd)
	return mix(c, vec3(0.80, 0.85, 0.92), snow * (alpha < 0.70 ? 0.55 : 1.0) * mix(0.35, 1.0, up));
}

varying vec3 world_pos;
varying vec3 light_term;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	clim = climate(world_pos);
	// tiles are never rotated: NORMAL is a world direction
	vec3 sky = opengl_srgb ? pow(sky_ambient, vec3(2.2)) : sky_ambient;
	light_term = clamp(dot(NORMAL, sun_dir), 0.0, 1.0) * past_clouds(world_pos.xz) * sun_color
		+ (look.x > 0.5 ? open_light(sky, NORMAL) + floor_light(0.035 + brightness * 0.05, 1.0)
			: sky * (0.72 + 0.28 * NORMAL.y) + vec3(0.035 + brightness * 0.05));
}

void fragment() {
	FOG = sun_in_haze(air(world_pos, CAMERA_POSITION_WORLD, 1.0), world_pos, CAMERA_POSITION_WORLD);
	// the chunk column this face belongs to (a wall on a chunk border belongs to the cell behind it)
	vec2 cell = floor((world_pos.xz - world_normal.xz * 0.05) / 16.0) - mask_origin;
	if (cell.x >= 0.0 && cell.y >= 0.0 && cell.x < mask_size && cell.y < mask_size
			&& texture(chunk_mask, (cell + 0.5) / mask_size).r > 0.5) {
		discard;
	}
	vec3 base = cared(COLOR.rgb, COLOR.a, world_pos.xz - world_normal.xz * 0.05);   // linear (far_terrain.gd converts the colours)
	base = in_season(base, COLOR.a, world_pos, max(world_normal.y, 0.0));
	if (opengl_srgb) {
		base = mix(base * 12.92, 1.055 * pow(base, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), base));
	}
	vec3 col = seen(base, 1.0, 0.0) * light_curve(look.x > 0.5 ? light_term * patches(world_pos) : light_term);
	// open water (alpha 0): the sky's reflection at grazing angles, like the real water's, so the far sea
	// doesn't show as a dark band between the loaded water and the horizon
	if (COLOR.a < 0.5 && clim.x < 0.20) {
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		if (look.x > 0.5) {
			// the natural water's deep colour (water_common.gdshaderinc)
			col = light_curve(seen_linear(vec3(0.009, 0.054, 0.093), 1.0, 0.0) * light_term);
			fres = 0.02 + 0.98 * fres * (1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0)) - 0.2;
		}
		col = mix(col, horizon, clamp(0.2 + fres, 0.0, 0.9));
	}
	ALBEDO = col;
}
