// The natural light (Settings "lighting", world/natural_light.gd). Shared by everything that lights itself: terrain,
// far land, creatures, water, dropped items. `look`: x 1 = natural, 0 = classic (each caller then keeps its old sums) ·
// y the night eye, 0 day .. 1 a moonlit night · z how wet the open ground is, 0..1 · w how hard it rains, 0..1.
// `under`: light from below (the Emberdeep's lava sea): its linear colour, and in w the height it shines from.
global uniform vec4 look;
global uniform vec4 under;
// the clouds' shadows on the land (world/cloud_sky.gd): x, y from a place in the world to the spot on the cloud map that
// stands between it and the sun · z how much of the sky is cloud · w how dark the shadows are, 0 = none
global uniform vec4 cloud_land;
// the wind (world/breeze.gd): xy how far its gusts have come · z how strong, 1 an ordinary day · w what leaves and blades sway to
global uniform vec4 breeze;
global uniform vec2 breeze_way;          // where it blows to over the ground, one long
global uniform sampler2D cloud_shadows : filter_linear_mipmap, repeat_enable;

// how much of the sun the clouds let through to this place. Worked out at the corners of faces, never per pixel: the
// shadows are wide and soft. (1500: CLOUD_MAP in clouds.gdshaderinc)
float past_clouds(vec2 at) {
	if (cloud_land.w <= 0.0) return 1.0;
	float m = textureLod(cloud_shadows, (at + cloud_land.xy) / 1500.0, 2.5).r;
	return 1.0 - cloud_land.w * smoothstep(0.0, 0.16, m - 1.0 + cloud_land.z);
}

// no two patches of land have quite the same colour: a little lighter or darker, a little drier or lusher, over tens of
// blocks. It hides that one tile repeats over a whole hillside, and sets one tree off from the next. A linear multiplier
vec3 patches(vec3 at) {
	vec2 m = texture(cloud_shadows, (at.xz + at.y * vec2(0.61, 0.37)) / 420.0).rg - 0.5;
	return (1.0 + 0.30 * m.y) * (1.0 + m.x * vec3(0.24, 0.04, -0.16));
}

#include "res://world/air.gdshaderinc"

// flame light: near white-gold beside the flame, deep orange where it runs out. b is the block light, 0..1
vec3 flame_light(float b, float flicker) {
	return mix(vec3(1.05, 0.40, 0.11), vec3(1.0, 0.76, 0.47), smoothstep(0.25, 1.0, b)) * (b * b * 1.55 * flicker);
}

// what reaches a surface from the open sky and back up from the ground: tops see all of the sky, walls half of it and
// some light off the ground, undersides only that. East and west walls a little brighter than north and south, so the
// edges of a block still show in the shade.
vec3 open_light(vec3 sky, vec3 n) {
	float up = 0.5 + 0.5 * n.y;
	vec3 ground = dot(sky, vec3(0.30, 0.55, 0.15)) * vec3(0.52, 0.47, 0.34);
	return mix(ground, sky, up) * (1.0 + 0.14 * (abs(n.x) - abs(n.z)));
}

vec3 under_light(vec3 n, float height) {
	return under.rgb * exp(-max(height - under.w, 0.0) / 8.0) * (0.55 - 0.45 * n.y);
}

// the darkest a place gets: a cool grey, and a little more of it away from the sky, or a cave is black and nothing else
vec3 floor_light(float base, float sky) {
	return vec3(0.86, 0.96, 1.18) * base * (1.0 + 1.1 * (1.0 - clamp(sky, 0.0, 1.0)));
}

// how the eye sees a surface: by moonlight colours fade to a cool grey-blue (not beside a flame), and rain darkens
// ground that sees the sky. seen() takes a texture's colour as the renderer works in it; seen_linear() a linear one.
vec3 seen_as(vec3 albedo, float sky, float flame, vec3 moonlit, vec3 wet) {
	float open_sky = smoothstep(0.5, 1.0, sky);
	float night = look.y * open_sky * (1.0 - smoothstep(0.15, 0.6, flame));
	float grey = dot(albedo, vec3(0.30, 0.59, 0.11));
	return mix(albedo, grey * moonlit, night * 0.72) * mix(vec3(1.0), wet, look.z * open_sky);
}
vec3 seen_linear(vec3 albedo, float sky, float flame) {
	return seen_as(albedo, sky, flame, vec3(0.72, 0.92, 1.30), vec3(0.64));
}
vec3 seen(vec3 albedo, float sky, float flame) {
	return seen_as(albedo, sky, flame, light_curve(vec3(0.72, 0.92, 1.30)), light_curve(vec3(0.64)));
}
