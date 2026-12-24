// The natural light (Settings "lighting", world/natural_light.gd). Shared by everything that lights itself: terrain,
// far land, creatures, water, dropped items. `look`: x 1 = natural, 0 = classic (each caller then keeps its old sums) ·
// y the night eye, 0 day .. 1 a moonlit night · z how wet the open ground is, 0..1 · w unused.
// `under`: light from below (the Emberdeep's lava sea): its linear colour, and in w the height it shines from.
global uniform vec4 look;
global uniform vec4 under;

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

// the darkest a cave gets: a cool grey
vec3 floor_light(float base) {
	return vec3(0.86, 0.96, 1.18) * base;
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
