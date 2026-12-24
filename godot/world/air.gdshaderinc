// The air between you and the land: one set of sums for everything that is drawn far away (terrain, far land, water,
// creatures) and, with the natural light, for the sky itself, so far land melts into exactly the sky that stands behind
// it. It takes the place of the engine's fog. Near land has it worked out at the corners of faces, which costs next to nothing.
// Far land has faces hundreds of blocks long, and under water the fog closes in within one face, so there it's done per
// pixel. Set by world/air.gd every frame; all colours linear.
global uniform vec4 air_reach;      // x where the fog that hides the edge of the world starts · y where it's full · z its strength · w the blue haze's reach, 0 = none
global uniform vec4 air_mist;       // ground mist: x thickness per block · y the height it lies on · z how fast it thins going up · w 1 = the natural sky
global uniform vec4 air_horizon;    // rgb · w how far dawn or dusk has got, 0..1
global uniform vec4 air_top;        // rgb · w the classic fog's glow toward the sun
global uniform vec4 air_sun;        // rgb the light round the sun
global uniform vec4 air_sun_dir;    // toward the sun (xyz)

// the natural sky without sun, stars or clouds, seen along d
vec3 sky_air(vec3 d) {
	float up = max(d.y, 0.0);
	vec3 col = mix(air_horizon.rgb, air_top.rgb, 1.0 - exp(-up * (4.2 + 2.0 * up)));
	float near_sun = max(dot(d, air_sun_dir.xyz), 0.0);
	float n2 = near_sun * near_sun;
	col += air_sun.rgb * (0.10 * n2 * n2 * n2 + 0.16 * pow(near_sun, 48.0));
	if (air_horizon.w > 0.0) {
		// dawn and dusk: a warm band along the horizon, strongest toward the sun, and a faint pink one on the far side
		float az = dot(normalize(d.xz + vec2(1e-5, 0.0)), normalize(air_sun_dir.xz + vec2(1e-5, 0.0)));
		float toward = 0.5 + 0.5 * az;
		float away = 0.5 - 0.5 * az;
		float band = exp(-up * 5.0) * air_horizon.w;
		vec3 warm = mix(vec3(1.0, 0.148, 0.018), vec3(1.0, 0.349, 0.119), clamp(up * 4.0, 0.0, 1.0));
		col += warm * (band * toward * toward * toward * 0.55) + vec3(0.699, 0.268, 0.387) * (band * away * away * away * 0.12);
	}
	return col;
}

// what the air does to a place `at`, seen from `eye`: rgb its colour, a how much of it there is (for the FOG output).
// open: how much sky the place sees, 0..1: no mist and no blue in caves, where there is no daylight to scatter. (Further
// than a cave goes on, a dark spot is a cave seen from outside, through air that is lit)
vec4 air(vec3 at, vec3 eye, float open) {
	vec3 to = at - eye;
	float dist = length(to);
	vec3 d = to / max(dist, 1e-3);
	float edge = pow(smoothstep(air_reach.x, air_reach.y, dist), 1.6) * air_reach.z;
	if (air_mist.w < 0.5) {
		vec3 c = air_horizon.rgb;
		if (air_top.w > 0.0) c += air_sun.rgb * pow(max(dot(d, air_sun_dir.xyz), 0.0), 8.0) * air_top.w;
		return vec4(c, edge);
	}
	float lit = max(open, smoothstep(90.0, 150.0, dist));
	vec3 behind = mix(vec3(0.004, 0.005, 0.007), sky_air(d), lit);
	// the blue of far hills: a little of the sky's own depth, more with every hill behind another
	float blue = (1.0 - exp(-dist / air_reach.w)) * air_reach.z * lit;
	vec3 haze = mix(behind, air_top.rgb, 0.35);
	// mist lies in low ground and thins going up: what the line of sight passes through
	float mist = 0.0;
	if (air_mist.x > 0.0) {
		float a = max(eye.y - air_mist.y, 0.0) / air_mist.z;
		float b = max(at.y - air_mist.y, 0.0) / air_mist.z;
		float mean = abs(b - a) < 0.01 ? exp(-a) : (exp(-a) - exp(-b)) / (b - a);
		mist = (1.0 - exp(-mean * air_mist.x * max(dist - 9.0, 0.0))) * open * 0.92;
	}
	vec3 white = mix(air_horizon.rgb, behind, 0.5) * 1.06;
	// one behind the other: haze, then mist, then the edge
	float a1 = blue + (1.0 - blue) * mist;
	vec3 c1 = (haze * blue * (1.0 - mist) + white * mist) / max(a1, 1e-4);
	float a2 = a1 + (1.0 - a1) * edge;
	return vec4((c1 * a1 * (1.0 - edge) + behind * edge) / max(a2, 1e-4), a2);
}

// a hill that has gone into the haze altogether must not cut the sun behind it: the disc shines through there too
const float SUN_DISC = 0.045;             // radians, SUN_R in sky.gdshader
vec4 sun_in_haze(vec4 fog, vec3 at, vec3 eye) {
	if (air_mist.w < 0.5 || fog.a < 0.9 || air_sun.r < 0.001) return fog;
	vec3 d = normalize(at - eye);
	float a = acos(clamp(dot(d, air_sun_dir.xyz), -1.0, 1.0));
	float disc = smoothstep(SUN_DISC, SUN_DISC * 0.86, a) + pow(max(1.0 - a / (SUN_DISC * 4.0), 0.0), 2.2) * 0.35;
	disc = clamp(disc, 0.0, 1.0) * air_sun_dir.w * smoothstep(0.92, 0.995, fog.a) * smoothstep(-0.06, 0.02, d.y);
	return vec4(mix(fog.rgb, air_sun.rgb / air_sun.r * 1.25, disc), fog.a);
}

// per pixel when what's seen ends within a face or two (under water), else what the corners gave
bool air_is_close() { return air_reach.y < 48.0; }
