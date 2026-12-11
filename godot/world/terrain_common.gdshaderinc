// Shared by the terrain shaders. Vertex data from chunk_mesher.gd:
//   COLOR.rgb  biome tint × ambient occlusion     COLOR.a  wave amount (0 still, 0.5 leaves, 1 plant tips)
//   UV2.x      sky light 0..1                     UV2.y    block light 0..1
uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform vec3 block_light_color : source_color = vec3(1.0, 0.70, 0.42);
uniform float block_light_strength = 1.35;
uniform float min_light = 0.035;
uniform float wave_strength = 1.0;
uniform float brightness = 0.5;

varying vec2 lightv;
varying vec3 world_pos;

void vertex() {
	lightv = UV2;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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

vec3 block_glow(vec3 albedo) {
	float b = clamp(lightv.y, 0.0, 1.0);
	// torches flicker gently
	float flick = 0.95 + 0.05 * sin(TIME * 9.0 + dot(floor(world_pos), vec3(1.7, 2.3, 1.1)));
	return albedo * block_light_color * (b * b * block_light_strength * flick) + albedo * (min_light + brightness * 0.04);
}

void terrain_light(vec3 normal, vec3 light_dir, vec3 light_color, float attenuation, inout vec3 diffuse) {
	// the sun and moon reach only places that see the sky (shadows refine this near the player)
	float gate = smoothstep(0.55, 0.95, lightv.x);
	diffuse += clamp(dot(normal, light_dir), 0.0, 1.0) * attenuation * light_color * gate;
}
