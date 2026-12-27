shader_type spatial;
// Blades of grass on the meadows round you (world/meadow.gd). Each instance is one block's worth of blades; they're plain
// triangles, no texture and nothing see-through, which every graphics chip draws fast. They take the ground's own colour
// and light, so where they end the land carries on without a seam.
//   UV.x a number of its own for each blade, UV.y 0 at the root .. 1 at the tip      UV2 where the blade stands in its block
//   COLOR (per block) the grass's tint                                               INSTANCE_CUSTOM sky and block light 0..1,
//   a number of its own for each block, 1 on skymoss
render_mode cull_disabled, diffuse_lambert, specular_disabled, ambient_light_disabled;
#define OWN_VERTEX
#include "res://world/terrain_common.gdshaderinc"
uniform float reach = 26.0;              // blocks: they shrink into the ground over the last third of it
uniform vec4 feet[8];                    // whoever walks through: x y z, w how wide
uniform int feet_n = 0;
varying vec3 blade;                      // the colour of the ground they grow from, before the light
varying float tip;
varying vec3 up_view;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(UV2.x, 0.0, UV2.y, 1.0)).xyz;
	vec3 out_from_root = mat3(MODEL_MATRIX) * (VERTEX - vec3(UV2.x, 0.0, UV2.y));
	tip = UV.y;
	float own = fract(UV.x * 7.31 + INSTANCE_CUSTOM.z * 13.7);
	vec2 tuft = textureLod(cloud_shadows, root.xz / 47.0, 0.0).rg - 0.5;
	float gust = gust_at(root.xz, tuft) * wave_strength;
	clim = climate(root);
	float far = distance(root, CAMERA_POSITION_WORLD);
	// some go early and some late, so there's no line where the meadow ends
	float tall = 1.0 - smoothstep(reach * (0.45 + 0.35 * own), reach * (0.65 + 0.35 * own), far);
	tall *= (0.62 + 0.55 * own) * (1.0 + 0.9 * tuft.y);
	// snow lies over them: the last to go under are the tallest, and here and there one stands out of it
	float snowed = snow_lies(root, INSTANCE_CUSTOM.x);
	if (snowed > 0.0) {
		float out_of_it = fract(own * 91.7) > 0.985 ? 0.45 : 0.0;
		tall *= max(1.0 - snowed * 1.35, out_of_it);
		if (tall <= 0.01) out_from_root = vec3(0.0, -0.05, 0.0);
	}
	// the wind leans them over, most at the tip, and they tremble in it
	float hard = breeze.z;
	vec2 lean = vec2(0.85, 0.53) * (gust * (0.30 + 0.25 * hard) + 0.05 * hard);
	lean += vec2(sin(breeze.w * 2.6 + own * 40.0 + root.x), cos(breeze.w * 2.1 + own * 31.0 + root.z)) * (0.03 + 0.09 * gust) * (0.5 + 0.5 * hard) * wave_strength;
	float down = 1.0;
	for (int i = 0; i < feet_n; i++) {
		vec2 off = root.xz - feet[i].xz;
		float near = 1.0 - smoothstep(feet[i].w * 0.4, feet[i].w * 1.35, length(off));
		near *= 1.0 - smoothstep(0.5, 1.2, abs(root.y - feet[i].y));
		lean += off / max(length(off), 0.05) * near * 0.75;
		down = min(down, 1.0 - 0.65 * near);
	}
	float bend = tip * tip * out_from_root.y * tall;
	vec3 p = root + vec3(out_from_root.x, out_from_root.y * tall * down, out_from_root.z);
	p.xz += lean * bend;
	p.y -= dot(lean, lean) * bend * 0.45;
	world_pos = p;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 1.0, 0.0);
	up_view = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	lightv = INSTANCE_CUSTOM.xy;
	clear_sun = past_clouds(root.xz);
	air_here = air(p, CAMERA_POSITION_WORLD, smoothstep(0.2, 0.8, lightv.x));
	vec2 cell = INSTANCE_CUSTOM.w > 0.5 ? MOSS_CELL : LAWN_CELL;
	vec3 ground = textureLod(atlas, (cell + 0.5) / 16.0, 5.0).rgb;      // the tile's mean colour
	vec3 look_at = normalize(CAMERA_POSITION_WORLD - root);
	vec3 t = COLOR.rgb;
	if (look.x > 0.5) t *= lawn(root, vec3(0.0, 1.0, 0.0), look_at);
	// dark between the blades, light at the tips, and some straws gone dry
	t *= mix(0.42, 1.28, smoothstep(0.0, 0.9, tip)) * (0.84 + 0.30 * own);
	// no two straws the same green, and whole patches lean cool or warm
	float warm = fract(own * 5.7) * 0.6 + smoothstep(-0.2, 0.2, tuft.x) * 0.4;
	t *= mix(vec3(0.84, 0.97, 1.02), vec3(1.16, 1.03, 0.80), warm);
	t *= mix(vec3(1.0), vec3(1.45, 1.12, 0.70), smoothstep(0.86, 1.0, own) * tip);
	ground = plant_year(ground, t);
	blade = surface(ground, t);
}

void fragment() {
	FOG = air_here;
	SPECULAR = sky_sheen();
	ALBEDO = blade;
	EMISSION = block_glow(ALBEDO, vec3(0.0, 1.0, 0.0));
}

void light() {
	float gate = LIGHT_IS_DIRECTIONAL ? smoothstep(0.55, 0.95, lightv.x) * clear_sun : 1.0;
	// lit as the ground is; and the sun shines through the tips when you look towards it
	float lit = clamp(dot(normalize(up_view), LIGHT), 0.0, 1.0) + shine_through(LIGHT, VIEW, 1.0) * tip;
	vec3 s = lit * ATTENUATION * sun_light_colour(LIGHT_COLOR) * gate / PI;
	DIFFUSE_LIGHT += sun_add(s, opengl_srgb ? glow_light(vec3(0.0, 1.0, 0.0)) : vec3(0.0), LIGHT_IS_DIRECTIONAL, ALBEDO);
}
