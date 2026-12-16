// Shared by the terrain shaders. Vertex data from chunk_mesher.gd:
//   COLOR.rgb  biome tint × ambient occlusion     COLOR.a  wave amount (0 still, 0.5 leaves, 1 plant tips)
//   UV2.x      sky light 0..1                     UV2.y    block light 0..1
uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec3 block_light_color : source_color = vec3(1.0, 0.70, 0.42);
uniform float block_light_strength = 1.35;
uniform float min_light = 0.035;
uniform float wave_strength = 1.0;
uniform float brightness = 0.5;
// sky light that isn't the sun: set every frame from the time of day (main.gd → world.set_ambient).
// Terrain opts out of the engine's ambient light and adds this itself, scaled by sky exposure, so caves
// and nights are dark the same way on every renderer (Forward+ and OpenGL/Compatibility).
uniform vec3 sky_ambient : source_color = vec3(0.45, 0.5, 0.6);
// a light the player holds (a torch, a lava bucket): its level 0..1 (of 15) and where it is
// (world.set_hand_light, every frame). It lights like block light, fading by one level a block.
uniform float hand_light = 0.0;
uniform vec3 hand_pos = vec3(0.0);

// Solid terrain (layer 0) UVs are encoded by chunk_mesher.gd: tile column/row × 256 + 64 + a block coordinate
// that keeps running across a merged face. The tile repeats once per block; the gradient comes from the
// unwrapped coordinate so mip levels don't jump at block edges.
vec4 solid_texture(vec2 enc) {
	vec2 cell = floor(enc / 256.0);
	vec2 local = enc - cell * 256.0 - 64.0;
	vec2 uv = (cell * 64.0 + 16.0 + fract(local) * 32.0) / 1024.0;
	vec2 g = local * (32.0 / 1024.0);
	return textureGrad(atlas, uv, dFdx(g), dFdy(g));
}

varying vec2 lightv;
varying vec3 world_pos;
#ifdef LITE
// the lite shaders (shadows off) are unshaded: the sun is worked out per vertex from these, set every frame
// by main.gd. Block faces are flat, so this matches the per-pixel light exactly.
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color = vec3(0.0);
varying vec3 sun_term;
#endif

void vertex() {
	lightv = UV2;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
#ifdef LITE
	// chunk meshes are never rotated, so NORMAL is already a world direction
	float sun_gate = smoothstep(0.55, 0.95, UV2.x);
	#ifdef LITE_WRAP
	sun_term = clamp(dot(NORMAL, sun_dir) * 0.6 + 0.4, 0.0, 1.0) * sun_color * sun_gate;
	#else
	sun_term = clamp(dot(NORMAL, sun_dir), 0.0, 1.0) * sun_color * sun_gate;
	#endif
#endif
	if (COLOR.a > 0.01 && wave_strength > 0.0) {
		float s = sin(TIME * 1.7 + world_pos.x * 0.7 + world_pos.z * 0.5) + sin(TIME * 2.3 + world_pos.z * 1.1) * 0.5;
		VERTEX.x += s * 0.045 * COLOR.a * wave_strength;
		VERTEX.z += cos(TIME * 1.3 + world_pos.x * 0.6) * 0.035 * COLOR.a * wave_strength;
	}
}

// how much of the sky this point sees, as a light multiplier (1 outdoors, 0 deep underground)
float sky_exposure() {
	return pow(clamp(lightv.x, 0.0, 1.0), 1.6);
}

// light that doesn't come from the sun or moon: sky ambient (outdoors), block light (torches), a floor
vec3 block_glow(vec3 albedo, vec3 normal_world) {
	float b = clamp(lightv.y, 0.0, 1.0);
	if (hand_light > 0.0) {
		b = max(b, clamp((hand_light * 15.0 - distance(world_pos, hand_pos)) / 15.0, 0.0, 1.0));
	}
	// torches flicker gently
	float flick = 0.95 + 0.05 * sin(TIME * 9.0 + dot(floor(world_pos), vec3(1.7, 2.3, 1.1)));
	// the sky lights tops more than sides, sides more than undersides
	float facing = 0.72 + 0.28 * normal_world.y;
	vec3 amb = sky_ambient * sky_exposure() * facing;
	return albedo * (amb + block_light_color * (b * b * block_light_strength * flick) + vec3(min_light + brightness * 0.05));
}

void terrain_light(vec3 normal, vec3 light_dir, vec3 light_color, float attenuation, inout vec3 diffuse) {
	// the sun and moon reach only places that see the sky (shadows refine this near the player)
	float gate = smoothstep(0.55, 0.95, lightv.x);
	// LIGHT_COLOR arrives multiplied by PI (Godot's own Lambert divides it back out)
	diffuse += clamp(dot(normal, light_dir), 0.0, 1.0) * attenuation * light_color * gate / PI;
}
