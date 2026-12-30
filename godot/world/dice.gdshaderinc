// Chance for shaders: the same place always gets the same number, and its neighbours get quite another one. In whole
// numbers, so every graphics card gives the same, near the middle of the world and far from it. The multipliers and the
// grain's steps were found by trying many and measuring (evenly spread, no stripes, no lines): they are this game's own.
#ifndef DICE
#define DICE

uint stirred(uint n, uint by) {
	n *= by;
	return n ^ (n >> 15u);
}

// 0 up to 1 (never quite) for a place, given as whole numbers
float chance(ivec3 at) {
	uint n = stirred(uint(at.x) + 3631732885u, 3239659101u);
	n = stirred(uint(at.y) + n, 1846248573u);
	n = stirred(uint(at.z) + n, 3631732885u);
	return float((n * 3239659101u) >> 8u) / 16777216.0;
}

// three at once that have nothing to do with each other
vec3 chances(ivec3 at) {
	return vec3(chance(at.yzx + 811), chance(at.zxy - 4057), chance(at + 20011));
}

// 0 up to 1 for a pixel (FRAGCOORD.xy). Side by side the numbers lie far apart, and in any small patch of the screen every
// size comes up equally often: 37 levels, so what is left out or shifted by it looks even instead of blotchy
float pixel_grain(vec2 at) {
	ivec2 p = ivec2(at);
	return (float((p.x * 12 + p.y * 17) % 37) + 0.5) / 37.0;
}

#endif
