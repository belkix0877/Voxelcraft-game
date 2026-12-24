// What High and above add to solid ground (Settings "surfaces", terrain_rich.gdshader): light that catches the grain of
// stone, bark and planks, ground that shines when it's wet, and puddles that mirror the sky. Only near chunks use it, and
// Medium and Low never load it. Shared by whatever wants a wet, rough surface.
varying float gloss;            // how much this spot shines, 0 dry .. 1 standing water

// how high the texture stands here: its light parts stand out, its dark ones are cracks
float grain(vec2 cell, vec2 local, float lod) {
	return sqrt(dot(textureLod(atlas_smooth, (cell + 0.25 + fract(local) * 0.5) / 16.0, lod).rgb, vec3(0.30, 0.55, 0.15)));
}

#ifdef DEEP
// Realistic only: the texture has real depth. The line of sight goes on into the block until it meets the grain, so
// stones stand out, joints lie deep, and they shift against each other as you walk past. Returns the shifted UV.
// deep: how far down the cracks go, in blocks
vec2 sunk(vec2 enc, vec3 n, vec3 at, vec3 eye, float deep) {
	vec2 cell = floor(enc / 256.0);
	vec2 local = enc - cell * 256.0 - 64.0;
	vec3 px = dFdx(at);
	vec3 py = dFdy(at);
	vec2 lx = dFdx(local);
	vec2 ly = dFdy(local);
	if (deep <= 0.001) return enc;
	vec3 a = cross(py, n);
	vec3 b = cross(n, px);
	float way = sign(dot(px, a));
	vec3 along = normalize((a * lx.x + b * ly.x) * way + vec3(1e-7));
	vec3 down = normalize((a * lx.y + b * ly.y) * way + vec3(1e-7));
	float lod = clamp(log2(max(length(lx), length(ly)) * 64.0), 0.0, 4.0);
	float mean = grain(cell, vec2(0.5), 5.0);
	vec2 slide = vec2(dot(eye, along), dot(eye, down)) / max(dot(eye, n), 0.25) * deep;
	const int LAYERS = 14;
	float was = 0.0;
	vec2 p = local;
	for (int i = 1; i <= LAYERS; i++) {
		float k = float(i) / float(LAYERS);
		vec2 q = local - slide * k;
		// how deep the surface lies here: 0 the highest grain .. 1 the bottom of a crack
		float d = clamp(0.40 - (grain(cell, q, lod) - mean) * 2.4, 0.0, 1.0);
		if (d <= k) {
			// between the last two looks
			float over = k - d;
			p = mix(q, p, over / max(over + was, 1e-4));
			break;
		}
		was = d - k;
		p = q;
	}
	return cell * 256.0 + 64.0 + p;
}
#endif

// the surface's own direction with the grain in it. n: the face's, in the world · hollow: below 1 in the cracks
vec3 rough_normal(vec2 enc, vec3 n, vec3 at, float strength, out float hollow) {
	hollow = 1.0;
	vec2 cell = floor(enc / 256.0);
	vec2 local = enc - cell * 256.0 - 64.0;
	vec3 px = dFdx(at);
	vec3 py = dFdy(at);
	vec2 lx = dFdx(local);
	vec2 ly = dFdy(local);
	if (strength <= 0.01) return n;
	// which way the tile's own two axes run in the world
	vec3 a = cross(py, n);
	vec3 b = cross(n, px);
	float way = sign(dot(px, a));
	vec3 along = normalize((a * lx.x + b * ly.x) * way + vec3(1e-7));
	vec3 down = normalize((a * lx.y + b * ly.y) * way + vec3(1e-7));
	const float STEP = 1.0 / 64.0;
	float lod = clamp(log2(max(length(lx), length(ly)) * 64.0), 0.0, 4.0);
	float h = grain(cell, local, lod);
	vec2 rise = vec2(grain(cell, local + vec2(STEP, 0.0), lod), grain(cell, local + vec2(0.0, STEP), lod)) - h;
	float mean = grain(cell, vec2(0.5), 5.0);
	hollow = 1.0 + clamp((h - mean) * 2.2, -0.45, 0.25) * strength;
	return normalize(n - (along * rise.x + down * rise.y) * 10.0 * strength);
}

// rings where drops land on standing water, as slopes. hard: how hard it rains
vec2 drop_rings(vec2 p, float time, float hard) {
	vec2 slope = vec2(0.0);
	for (int i = 0; i < 2; i++) {
		vec2 q = p * 1.9 + float(i) * vec2(0.37, 0.71);
		vec2 c = floor(q);
		float own = fract(sin(dot(c, vec2(127.1, 311.7)) + float(i) * 5.3) * 43758.5453);
		float t = fract(time * 1.1 + own);
		vec2 o = fract(q) - 0.5 - (vec2(fract(own * 13.7), fract(own * 71.3)) - 0.5) * 0.4;
		float d = length(o);
		float edge = d - t * 0.42;
		slope += o / max(d, 0.01) * sin(edge * 60.0) * smoothstep(0.09, 0.0, abs(edge)) * (1.0 - t);
	}
	return slope * 0.16 * hard;
}

// how much of this spot is under a puddle, 0..1: they gather in the same dips every time it rains, and grow with it.
// stands: how far the grain rises out of it (hollow - 1)
float puddle(vec3 at, vec3 n, float sky, float share, float stands) {
	if (n.y < 0.9 || look.z < 0.02) return 0.0;
	float dip = textureLod(cloud_shadows, at.xz / 83.0, 0.0).r + (textureLod(cloud_shadows, at.zx / 31.0, 1.0).g - 0.5) * 0.10 - stands * 0.5;
	float edge = 1.0 - look.z * share;
	return smoothstep(edge, edge + 0.06, dip) * smoothstep(0.80, 0.97, sky);
}
