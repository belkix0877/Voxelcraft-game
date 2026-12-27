// The seasons (world/seasons.gd): snow that lies, leaves that turn and fall, grass that fades and comes up fresh.
// `season`: x the snow line: land with a warmth of its own below it lies under snow · y where the year stands for the
// leaves, -1 .. 1 · z 1 while it grows colder, 0 while it grows warmer · w 0: no seasons here.
// Asked once at each corner (climate()); the pixels only pay where there is snow.
global uniform vec4 season;
global uniform sampler2D climate_map : filter_linear, repeat_enable;

// how warm a place is of itself: x · y how far the leaves are, see leaves_now()
vec2 climate(vec3 at) {
	if (season.w < 0.5) return vec2(9.0, 1.0);
	float own = textureLod(climate_map, at.xz / 2048.0, 0.0).r - max(at.y - 70.0, 0.0) * 0.011;
	return vec2(season.x - own, season.y + own * 0.5);
}

// x turned (0 green .. 1 all colours) · y fallen (0 none .. 1) · z fresh and new (spring) · w grass gone to straw
vec4 leaves_now(float at) {
	float cold = 1.0 - smoothstep(-0.8, -0.45, at);
	return vec4(max((1.0 - smoothstep(-0.35, 0.25, at)) * season.z, cold), cold,
		smoothstep(-0.55, -0.2, at) * (1.0 - smoothstep(0.1, 0.55, at)) * (1.0 - season.z), 1.0 - smoothstep(-0.75, 0.05, at));
}

const vec3 LUMA = vec3(0.30, 0.59, 0.11);
