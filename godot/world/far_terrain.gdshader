shader_type spatial;
// Far terrain (world/far_terrain.gd): flat-coloured blocky land beyond the render distance. Lit like the
// terrain (sun Lambert, sky ambient, the brightness floor) so the two match where they meet, but unshaded:
// the sun is worked out per vertex, which is exact on flat faces and skips the engine's light pass. It is cut
// away over every chunk column that has a real mesh (chunk_mask), so it never shows through real terrain.
render_mode cull_back, unshaded;

uniform vec3 sky_ambient : source_color = vec3(0.45, 0.5, 0.6);
uniform float brightness = 0.5;
uniform sampler2D chunk_mask : filter_nearest, repeat_disable;   // 1 = that chunk column has a real mesh
uniform vec2 mask_origin = vec2(-100000.0);   // chunk coordinates of texel (0, 0)
uniform float mask_size = 64.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);   // towards the sun or moon
uniform vec3 sun_color = vec3(0.0);           // its colour × energy (linear)
uniform vec3 horizon : source_color = vec3(0.68, 0.80, 0.95);   // the sky at the horizon, which open water reflects
// OpenGL (Compatibility) works in sRGB end to end: textures aren't linearised and unshaded output isn't converted
// back, so the real terrain's colours reach the screen as stored. far_terrain.gd sets this there, and the linear
// tile colours are turned back into sRGB to match; without it the far land draws far too dark (Mac, and
// "Start with OpenGL" on Windows). Godot 4.3 has no CURRENT_RENDERER macro, hence a uniform.
uniform bool srgb_space = false;

varying vec3 world_pos;
varying vec3 light_term;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = NORMAL;
	// tiles are never rotated: NORMAL is a world direction
	light_term = clamp(dot(NORMAL, sun_dir), 0.0, 1.0) * sun_color
		+ sky_ambient * (0.72 + 0.28 * NORMAL.y) + vec3(0.035 + brightness * 0.05);
}

void fragment() {
	// the chunk column this face belongs to (a wall on a chunk border belongs to the cell behind it)
	vec2 cell = floor((world_pos.xz - world_normal.xz * 0.05) / 16.0) - mask_origin;
	if (cell.x >= 0.0 && cell.y >= 0.0 && cell.x < mask_size && cell.y < mask_size
			&& texture(chunk_mask, (cell + 0.5) / mask_size).r > 0.5) {
		discard;
	}
	vec3 base = COLOR.rgb;   // linear (far_terrain.gd converts the colours)
	if (srgb_space) {
		base = mix(base * 12.92, 1.055 * pow(base, vec3(1.0 / 2.4)) - 0.055, step(vec3(0.0031308), base));
	}
	vec3 col = base * light_term;
	// open water (alpha 0): the sky's reflection at grazing angles, like the real water's, so the far sea
	// doesn't show as a dark band between the loaded water and the horizon
	if (COLOR.a < 0.5) {
		float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		col = mix(col, horizon, clamp(0.2 + fres, 0.0, 0.9));
	}
	ALBEDO = col;
}
