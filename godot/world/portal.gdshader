shader_type spatial;
// Portal sheets (Ember Portal, Rift): translucent, self-lit and always moving. The block's own atlas tile
// (a swirl) turns slowly in each cell while bright bands roll across the whole sheet and sparks wink in
// and out. Pixel-stepped so it matches the blocks around it. Works on Forward+ and Compatibility
// (no instance uniforms; the portal kind is read from the atlas tile under the UV).
render_mode blend_mix, cull_back, depth_draw_never, unshaded, shadows_disabled;

uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
// set on every terrain material by the world; unused here
uniform float brightness = 0.5;
uniform vec3 sky_ambient : source_color = vec3(0.45, 0.5, 0.6);
uniform float wave_strength = 1.0;

uniform vec3 ember_deep : source_color = vec3(0.55, 0.09, 0.02);
uniform vec3 ember_hot : source_color = vec3(1.0, 0.7, 0.28);
uniform vec3 rift_deep : source_color = vec3(0.14, 0.05, 0.36);
uniform vec3 rift_hot : source_color = vec3(0.86, 0.74, 1.0);
uniform float opacity = 0.8;

const float ATLAS_CELLS = 16.0;      // 1024 px atlas, 64 px cells
const float CELL_PX = 64.0;
const float GUTTER_PX = 16.0;
const float TILE_PX = 32.0;

varying vec3 wpos;
varying vec3 wnorm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 cell = floor(UV * ATLAS_CELLS);
	bool rift = abs(cell.x + cell.y * ATLAS_CELLS - 98.0) < 0.5;
	// coordinates on the sheet's plane, stepped to the 16-per-block pixel grid
	vec2 p = abs(wnorm.x) > 0.5 ? wpos.zy : (abs(wnorm.z) > 0.5 ? wpos.xy : wpos.xz);
	vec2 px = (floor(p * 16.0) + 0.5) / 16.0;
	float dir = rift ? -1.0 : 1.0;
	float t = TIME;
	// the cell's swirl tile, turning (faster near its middle)
	vec2 l = fract(px) - 0.5;
	float r = length(l);
	float a = dir * (t * 0.9 + (0.5 - r) * 2.2);
	vec2 rl = vec2(l.x * cos(a) - l.y * sin(a), l.x * sin(a) + l.y * cos(a)) + 0.5;
	rl = fract(rl);
	vec2 tuv = (cell * CELL_PX + GUTTER_PX + rl * TILE_PX) / (ATLAS_CELLS * CELL_PX);
	vec3 tile = textureLod(atlas, tuv, 0.0).rgb;
	float lum = dot(tile, vec3(0.3, 0.5, 0.2));
	// bands rolling up across the whole sheet, bent by a slow wobble
	float band = sin(px.y * 2.3 - t * 2.1 * dir + sin(px.x * 1.4 + t * 0.7) * 1.6 + sin((px.x + px.y) * 0.8 - t) * 0.8);
	band = band * 0.5 + 0.5;
	vec3 deep = rift ? rift_deep : ember_deep;
	vec3 hot = rift ? rift_hot : ember_hot;
	// the tile's own light and dark swirl, spread over the palette (the two tiles differ in brightness)
	float sw = rift ? smoothstep(0.15, 0.7, lum) : smoothstep(0.5, 0.92, lum);
	vec3 col = mix(deep, hot, clamp(sw * 0.75 + band * 0.4 - 0.12, 0.0, 1.0));
	// sparks
	float spark = step(0.985, hash21(floor(p * 16.0) + floor(t * 5.0) * 0.37));
	col = mix(col, hot * 1.3, spark * 0.8);
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = col * (0.85 + 0.2 * band);
	ALPHA = clamp(opacity - 0.12 * (1.0 - band) + fres * 0.15 + spark * 0.2, 0.0, 1.0);
}
