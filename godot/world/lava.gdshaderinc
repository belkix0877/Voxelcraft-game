// Lava: plates of dark crust that drift and slowly crack, with the melt glowing in the seams between them. Worked out from
// the cloud map (natural_light.gdshaderinc), so it never repeats; only lava's own pixels pay for it.
// A linear colour, brighter than 1 in the hottest seams
vec3 molten(vec3 at, vec3 n, vec3 eye, float time) {
	// on a wall it runs down, on top it creeps along
	vec2 p = abs(n.y) > 0.5 ? at.xz + vec2(time * 0.035, time * 0.02) : vec2(at.x + at.z, at.y * 0.45 + time * 0.28);
	float far = distance(at, eye);
	if (far < 40.0) p = (floor(p * 32.0) + 0.5) / 32.0;      // the same fine squares as the blocks round it
	float lod = log2(max(far * 0.035, 1.0));
	vec2 wide = textureLod(cloud_shadows, p / 61.0 + time * 0.0004, lod).rg;
	vec2 bend = (wide - 0.5) * 0.030;
	vec2 fine = textureLod(cloud_shadows, p / 23.0 + bend - time * 0.0007, lod + 0.5).rg;
	float grain = textureLod(cloud_shadows, p / 3.1, lod + 1.0).g;
	// the edges between plates lie where the fine map crosses its middle
	float seam = 1.0 - smoothstep(0.0, 0.17, abs(fine.x - 0.5) + (grain - 0.5) * 0.10);
	float open_melt = smoothstep(0.58, 0.95, wide.x * 0.7 + fine.y * 0.3);
	float heat = clamp(max(seam * (0.55 + 0.6 * wide.y), open_melt) + (grain - 0.5) * 0.22, 0.0, 1.0);
	heat *= 0.92 + 0.08 * sin(time * 0.9 + wide.x * 21.0);
	vec3 crust = vec3(0.040, 0.012, 0.008) * (0.5 + grain) + vec3(0.10, 0.010, 0.002) * wide.y;
	vec3 c = mix(crust, vec3(0.80, 0.075, 0.006), smoothstep(0.10, 0.45, heat));
	c = mix(c, vec3(1.35, 0.36, 0.025), smoothstep(0.42, 0.74, heat));
	return mix(c, vec3(1.7, 0.95, 0.28), smoothstep(0.80, 1.05, heat));
}
