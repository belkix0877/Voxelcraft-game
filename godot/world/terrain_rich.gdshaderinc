// The body of terrain_rich.gdshader (High, Ultra) and terrain_real.gdshader (Realistic, which defines DEEP first)
#include "res://world/terrain_common.gdshaderinc"
#include "res://world/lava.gdshaderinc"
#include "res://world/rich.gdshaderinc"

void fragment() {
	FOG = air_is_close() ? air(world_pos, CAMERA_POSITION_WORLD, 1.0) : air_here;
	SPECULAR = sky_sheen();
	vec3 n = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 eye = (INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
	gloss = 0.0;
	if (is_cell(UV, LAVA_CELL)) {
		ALBEDO = vec3(0.0);
		EMISSION = light_curve(molten(world_pos, n, CAMERA_POSITION_WORLD, TIME));
	} else {
		vec2 enc = UV;
		bool grass = n.y > 0.5 && (is_cell(UV, LAWN_CELL) || is_cell(UV, MOSS_CELL));
		float far = distance(world_pos, CAMERA_POSITION_WORLD);
		vec2 real = vec2(-1.0, 0.0);
#ifdef DEEP
		real = real_tile(UV);
		enc = sunk(UV, n, world_pos, eye, (real.x >= 0.0 ? real.y : (grass ? 0.03 : 0.06)) * (1.0 - smoothstep(10.0, 22.0, far)), real);
#endif
		vec4 t = solid_texture(enc);
#ifdef DEEP
		// (the slopes of the unshifted place: they don't jump where the relief does)
		vec2 even = UV - floor(UV / 256.0) * 256.0 - 64.0;
		if (real.x >= 0.0) t = vec4(textureGrad(real_blocks, vec3(enc - floor(enc / 256.0) * 256.0 - 64.0, real.x), dFdx(even), dFdy(even)).rgb, 1.0);
#endif
		vec3 tint = COLOR.rgb;   // tint × ambient occlusion
		if (look.x > 0.5 && grass) tint *= lawn(world_pos, n, eye);
		float hollow;
		float close = 1.0 - smoothstep(18.0, 40.0, far);
		vec3 rough = rough_normal(enc, UV, n, world_pos, close * (grass ? 0.5 : 1.0), real, hollow);
		tint *= hollow;
		vec4 year = solid_year(t.rgb, tint, n, UV, COLOR.a);
		if (year.a > 0.0) rough = normalize(mix(rough, n, year.a * 0.7));      // (it fills the cracks)
		// wet ground: open to the sky, tops more than walls; snow only gets darker
		float snowy = smoothstep(0.55, 0.80, dot(year.rgb, vec3(0.333)));
		float open_sky = smoothstep(0.75, 0.97, lightv.x);
		float wet = look.z * open_sky * (0.45 + 0.55 * max(n.y, 0.0)) * (1.0 - snowy);
		float pool = wet > 0.01 ? puddle(world_pos, n, lightv.x, grass ? 0.10 : 0.40, hollow - 1.0) * (1.0 - snowy) : 0.0;
		vec3 face = rough;
		if (pool > 0.0) {
			vec2 rings = close > 0.0 ? drop_rings(world_pos.xz, TIME, look.w * close) : vec2(0.0);
			face = normalize(mix(rough, vec3(rings.x, 1.0, rings.y), pool));
			tint *= mix(1.0, 0.42, pool);           // you look through water at mud
		}
		ALBEDO = surface(year.rgb, tint);
		EMISSION = block_glow(ALBEDO, face);
		if (wet > 0.01) {
			// what the film of water mirrors: the sky, most of it at a low angle
			vec3 film = normalize(mix(n, face, mix(0.35, 1.0, pool)));
			vec3 r = reflect(-eye, film);
			float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(film, eye), 0.0, 1.0), 5.0);
			f = mix((0.03 + f) * wet * 0.8, (grass ? 0.22 : 0.46) + 0.54 * f, pool);
			vec3 sky = sky_air(vec3(r.x, abs(r.y), r.z)) * sky_exposure();
			ALBEDO *= 1.0 - f;
			EMISSION = EMISSION * (1.0 - f) + light_curve(sky) * f;
			gloss = max(pool, wet * 0.45);
		}
		NORMAL = normalize((VIEW_MATRIX * vec4(face, 0.0)).xyz);
	}
}

void light() {
	terrain_light(NORMAL, LIGHT, LIGHT_COLOR, ATTENUATION, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz, LIGHT_IS_DIRECTIONAL, ALBEDO, DIFFUSE_LIGHT);
	if (gloss > 0.0) {
		// the sun, the moon and lamps glint in it
		float gate = LIGHT_IS_DIRECTIONAL ? smoothstep(0.55, 0.95, lightv.x) * clear_sun : 1.0;
		float nh = clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0);
		SPECULAR_LIGHT += (pow(nh, mix(40.0, 700.0, gloss)) * gloss * gloss * 1.2) * ATTENUATION * LIGHT_COLOR * gate;
	}
}
