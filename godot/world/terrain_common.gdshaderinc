// Shared by the terrain shaders. Vertex data from chunk_mesher.gd:
//   COLOR.rgb  biome tint × ambient occlusion     COLOR.a  wave amount (0 still, 0.5 leaves, 1 plant tips); on solid
//              blocks the height of an edge that snow hangs over (chunk_mesher.gd, rims)
//   UV2.x      sky light 0..1                     UV2.y    block light 0..1
uniform sampler2D atlas : source_color, filter_nearest_mipmap, repeat_disable;
const float ATLAS_PX = 2048.0;      // 16 cells of 128: a 64 px tile and a gutter of 32 round it (Blocks.ATLAS)
const float GUTTER_PX = 32.0;
// Texture filtering (8b, Settings "texture_filter", set by world.set_texture_filter): 0 Crisp (the original look:
// every block shows its sharpest texels at any distance, and shimmers), 1 Balanced (texels stay sharp
// up close, distant blocks use mip levels so they stop shimmering), 2 Smooth (as Balanced, and texel edges are
// blended over one screen pixel). All three read the same texture; the samplers of the last two are anisotropic, at
// the level Settings "anisotropy" sets.
uniform int texture_filter = 0;
uniform sampler2D atlas_mip : source_color, filter_nearest_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_smooth : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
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
// true on OpenGL (Settings sets it). Vulkan, DirectX and Metal light in linear space: the texture is linearised,
// multiplied by the tint and the light, and the result turned back into sRGB. OpenGL multiplies the sRGB
// texture by them directly (and leaves colours set from code in sRGB), so anything dim (dusk, night, caves,
// shaded sides, ambient occlusion) came out 3–5× darker on the Mac than on Windows. On OpenGL every multiplier
// goes through the sRGB curve instead, which gives the same picture: srgb(t × linear(c)) = curve(t) × c.
// (Measured: both renderers then show the same brightness at noon, dusk and night.)
global uniform bool opengl_srgb;

vec3 light_curve(vec3 l) {
	if (!opengl_srgb) return l;
	return pow(max(l, vec3(0.0)), vec3(1.0 / 2.2));
}

#include "res://world/natural_light.gdshaderinc"
#include "res://world/seasons.gdshaderinc"

// a colour set from code (Vulkan linearises those itself; OpenGL doesn't)
vec3 code_colour(vec3 c) {
	if (!opengl_srgb) return c;
	return pow(max(c, vec3(0.0)), vec3(2.2));
}

// the sun's or moon's LIGHT_COLOR (colour × energy × PI): OpenGL leaves the colour in sRGB, so its hue is
// linearised here, keeping the intensity (the brightest channel) as it is
vec3 sun_light_colour(vec3 lc) {
	if (!opengl_srgb) return lc;
	float m = max(max(lc.r, lc.g), max(lc.b, 1e-4));
	return m * pow(lc / m, vec3(2.2));
}

// a gradient (atlas units per pixel) shortened to at most the gutter: the footprint then stays inside it, so no
// neighbouring tile bleeds in, and the deepest mip level used is 5 (a 64-texel tile as 2 × 2)
vec2 clamp_grad(vec2 d) {
	float len = length(d) * ATLAS_PX;
	return len > GUTTER_PX ? d * (GUTTER_PX / len) : d;
}

// Balanced and Smooth (texture_filter 1 and 2): uv in the atlas, gx and gy its change per screen pixel
vec4 filtered_texture(vec2 uv, vec2 gx, vec2 gy) {
	// texels per screen pixel along u and v (before the clamp), for Smooth
	vec2 px = clamp((abs(gx) + abs(gy)) * ATLAS_PX, vec2(1e-4), vec2(1.0));
	gx = clamp_grad(gx);
	gy = clamp_grad(gy);
	if (texture_filter == 1) {
		return textureGrad(atlas_mip, uv, gx, gy);
	}
	// Smooth: snap to the texel centre except within one screen pixel of a texel edge, where the linear filter
	// blends the two texels. Close up this looks like Crisp without the stair-stepped edges; once a texel is a
	// pixel or smaller (px = 1) it is a plain linear filter over the mip levels.
	vec2 t = uv * ATLAS_PX;
	vec2 seam = floor(t + 0.5);
	t = seam + clamp((t - seam) / px, -0.5, 0.5);
	return textureGrad(atlas_smooth, t / ATLAS_PX, gx, gy);
}

// what a face shows can be told from its tile, so the shader treats some of them in a way of their own
const vec2 LAVA_CELL = vec2(7.0, 4.0);       // (Blocks.LAVA's tile, 71; test_ground.gd keeps these in step)
const vec2 LAWN_CELL = vec2(0.0, 0.0);       // the top of grass
const vec2 MOSS_CELL = vec2(13.0, 5.0);       // the top of skymoss
const vec2 LAWN_SIDE = vec2(1.0, 0.0);
const vec2 SNOW_CELL = vec2(1.0, 1.0);        // snowy grass, its top and its side
const vec2 SNOW_SIDE = vec2(2.0, 1.0);
bool is_cell(vec2 enc, vec2 cell) {
	return floor(enc / 256.0) == cell;
}

// Solid terrain (layer 0) UVs are encoded by chunk_mesher.gd: tile column/row × 256 + 64 + a block coordinate
// that keeps running across a merged face. The tile repeats once per block; the gradient comes from the
// unwrapped coordinate so mip levels don't jump at block edges.
vec4 solid_texture(vec2 enc) {
	vec2 cell = floor(enc / 256.0);
	vec2 local = enc - cell * 256.0 - 64.0;
	vec2 uv = (cell + 0.25 + fract(local) * 0.5) / 16.0;
	vec2 g = local * 0.03125;       // half of a sixteenth: one tile
	if (texture_filter == 0) {
		return textureLod(atlas, uv, 0.0);
	}
	return filtered_texture(uv, dFdx(g), dFdy(g));
}

// the cut-out layer (leaves, plants, glass, torches) and other plain atlas lookups. Crisp is the original
// texture(atlas, uv). Balanced and Smooth filter the colour but keep the alpha of the sharp level-0 texel, so
// leaves and plants keep their shape far away instead of thinning out as mip levels average their holes.
vec4 atlas_texture(vec2 uv) {
	if (texture_filter == 0) {
		return textureLod(atlas, uv, 0.0);
	}
	vec4 c = filtered_texture(uv, dFdx(uv), dFdy(uv));
	c.a = textureLod(atlas, uv, 0.0).a;
	return c;
}

// the same for the cut-out layer, where leaves (wave 0.5) take their holes from the smaller copies too as they get far:
// a crown closes up into one soft shape instead of a flicker of single pixels
vec4 cutout_texture(vec2 uv, float wave) {
	vec4 c = atlas_texture(uv);
	if (texture_filter != 0 && wave > 0.4 && wave < 0.6) {
		vec2 gx = dFdx(uv) * ATLAS_PX;
		vec2 gy = dFdy(uv) * ATLAS_PX;
		float lod = 0.5 * log2(max(max(dot(gx, gx), dot(gy, gy)), 1.0));
		if (lod > 1.2) c.a = mix(c.a, textureLod(atlas_smooth, uv, min(lod - 0.5, 3.0)).a * 1.25, smoothstep(1.2, 2.5, lod));
	}
	return c;
}

// the sun behind leaves shines through them, yellow-green, brightest when you look towards it (natural light only).
// view: towards the eye; both in the same space
float shine_through(vec3 light, vec3 view, float wave) {
	if (look.x < 0.5 || wave < 0.4) return 0.0;
	float k = clamp(-dot(light, view), 0.0, 1.0);
	return k * k * k * 0.55;
}

// The sun's shadow map is drawn with these shaders too, up to four times a frame, and only wants to know where a leaf has
// holes: colour, light and air are skipped there (they made shadows in a forest cost more than twice what they do now).
// Godot 4.3 doesn't tell a shader which pass it's in, but the sun looks through a lens without perspective, and you never do
bool for_shadow(mat4 lens) { return lens[3][3] > 0.5; }

varying vec2 lightv;
varying vec3 world_pos;
varying vec2 clim;             // the season here (climate() in seasons.gdshaderinc)
varying vec4 air_here;         // the air between here and the eye (air.gdshaderinc)
varying float clear_sun;       // 1 in the open sun, less in a cloud's shadow
#ifdef LITE
// the lite shaders (shadows off) are unshaded: the sun is worked out per vertex from these, set every frame
// by main.gd. Block faces are flat, so this matches the per-pixel light exactly.
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_color = vec3(0.0);
varying vec3 sun_term;
#endif

#ifndef OWN_VERTEX
void vertex() {
	lightv = UV2;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	clear_sun = 1.0;
	air_here = vec4(0.0);
	clim = climate(world_pos);
	bool shadow = for_shadow(PROJECTION_MATRIX);
	if (!shadow) {
		clear_sun = past_clouds(world_pos.xz);
		air_here = air(world_pos, CAMERA_POSITION_WORLD, smoothstep(0.2, 0.8, UV2.x));
	}
#ifdef LITE
	// chunk meshes are never rotated, so NORMAL is already a world direction
	float sun_gate = smoothstep(0.55, 0.95, UV2.x) * clear_sun;
	#ifdef LITE_WRAP
	sun_term = clamp(dot(NORMAL, sun_dir) * 0.6 + 0.4, 0.0, 1.0) * sun_color * sun_gate;
	#else
	sun_term = clamp(dot(NORMAL, sun_dir), 0.0, 1.0) * sun_color * sun_gate;
	#endif
#endif
#ifdef WAVING
	// only the cut-out shaders wave (leaves and plants are layer 1; solid blocks never do). A shader that writes
	// VERTEX can't use Godot's shared depth/shadow material on OpenGL, so the solid terrain leaves this out and
	// its depth pre-pass and shadow-map draws use the engine's plain depth shader.
	// The loose sprigs round a crown (chunk_mesher.gd _tuft) are large and lie one over the other: they cost the shadow map
	// as much as all the rest of the tree, and in the soft shadow of a crown nobody misses them. Their tile fills its whole
	// cell, so their corners lie on the atlas's sixteenths, where no other corner does
	if (shadow && fract(UV.x * 16.0 + 0.01) < 0.02) VERTEX = vec3(0.0);
	else {
	// under snow the grass and the flowers lie down, all but their tips
	if (COLOR.a > 0.9 && clim.x > 0.0) VERTEX.y -= 0.62 * smoothstep(0.0, 0.12, clim.x) * smoothstep(0.80, 0.95, UV2.x);
	if (COLOR.a > 0.01 && wave_strength > 0.0) {
		float s = sin(breeze.w * 1.7 + world_pos.x * 0.7 + world_pos.z * 0.5) + sin(breeze.w * 2.3 + world_pos.z * 1.1) * 0.5;
		float hard = COLOR.a * wave_strength * breeze.z;
		VERTEX.x += s * 0.045 * hard;
		VERTEX.z += cos(breeze.w * 1.3 + world_pos.x * 0.6) * 0.035 * hard;
		VERTEX.xz += breeze_way * (0.7 + 0.2 * s) * 0.05 * hard * smoothstep(0.8, 2.2, breeze.z);      // (a strong wind holds them over)
	}
	}
#endif
#ifdef WATER_SWELL
	// the Mire Warden's wave (world.set_swell): only upward faces near the crest, only in a Hollow
	if (swell.w > 0.0 && murk.z > 0.0 && distance(world_pos.xz, murk.xy) < murk.z) {
		float wd = dot(world_pos.xz, swell.xy) - swell.z;
		VERTEX.y += swell.w * exp(-wd * wd * 0.9);
	}
#endif
}

#endif

// how much of the sky this point sees, as a light multiplier (1 outdoors, 0 deep underground)
float sky_exposure() {
	return pow(clamp(lightv.x, 0.0, 1.0), 1.6);
}

// The engine mirrors the sky a little in everything that's lit (SPECULAR, 0.5 unless a shader says otherwise), and knows
// nothing of roofs: deep in a cave it laid a blue veil over the rock, so stone lost its grain and ore was hard to see.
// Only what sees the sky mirrors it.
float sky_sheen() {
	return 0.5 * sky_exposure();
}

// light that doesn't come from the sun or moon: sky ambient (outdoors), block light (torches), a floor
// (a multiplier for the albedo, before light_curve)
vec3 glow_light(vec3 normal_world) {
	float b = clamp(lightv.y, 0.0, 1.0);
	if (hand_light > 0.0) {
		b = max(b, clamp((hand_light * 15.0 - distance(world_pos, hand_pos)) / 15.0, 0.0, 1.0));
	}
	// torches flicker gently
	float flick = 0.95 + 0.05 * sin(TIME * 9.0 + dot(floor(world_pos), vec3(1.7, 2.3, 1.1)));
	if (look.x > 0.5) {
		return open_light(code_colour(sky_ambient), normal_world) * sky_exposure()
			+ under_light(normal_world, world_pos.y) * max(sky_exposure(), smoothstep(0.0, 0.45, lightv.y))
			+ flame_light(b, flick) + floor_light(min_light + brightness * 0.05, sky_exposure());
	}
	// the sky lights tops more than sides, sides more than undersides
	float facing = 0.72 + 0.28 * normal_world.y;
	vec3 amb = code_colour(sky_ambient) * sky_exposure() * facing;
	return amb + block_light_color * (b * b * block_light_strength * flick) + vec3(min_light + brightness * 0.05);
}

// worn-out land (world/care.gd): the green in a picture gone to straw, its earth and stone as they are
vec3 dried(vec3 tex) {
	float green = clamp((tex.g - tex.r) * 9.0, 0.0, 1.0);
	return mix(tex, dot(tex, vec3(0.30, 0.59, 0.11)) * light_curve(vec3(1.44, 1.15, 0.52)), green);
}

// Which leaves a season has taken, and the colour of each, go by the place it grew at. A tree coming down (world/felling.gd)
// is the one thing drawn here that's turned: where this bit of it stood while it still did, and n as it was then. Its hinge
// is at a whole height, and it sinks less than one block from it, so the height it had can be told from where it is
vec3 grew_at(mat4 m, inout vec3 n) {
	if (abs(m[1].x) + abs(m[1].z) < 0.000001) return world_pos;
	mat3 back = transpose(mat3(m));
	n = back * n;
	return back * (world_pos - m[3].xyz) + vec3(m[3].x, ceil(m[3].y - 0.0005), m[3].z);
}

// ── the seasons (seasons.gdshaderinc) ──
// how much snow lies on what faces up here, 0 .. 1: it comes and goes in patches, and lies thin under trees and eaves
float snow_lies(vec3 at, float sky) {
	if (clim.x < -0.10) return 0.0;
	float ragged = textureLod(cloud_shadows, at.xz / 23.0, 0.0).r + 0.5 * textureLod(cloud_shadows, at.xz / 5.0, 0.0).g - 0.75;
	return smoothstep(0.0, 0.10, clim.x + ragged * 0.22) * smoothstep(0.80, 0.96, sky);
}

// the green of a plant through the year: fresh in spring, fading in autumn, straw in winter. What is a plant shows by its
// tint, which has a colour, and its picture, which is green
vec3 plant_year(vec3 tex, inout vec3 tint) {
	vec4 l = leaves_now(clim.y);
	if (l.z + l.w < 0.01) return tex;
	float plant = smoothstep(0.05, 0.14, (tint.g - tint.b) / max(tint.g, 0.01)) * clamp((tex.g - tex.r) * 9.0, 0.0, 1.0);
	tint *= mix(vec3(1.0), vec3(1.06, 1.10, 0.80), l.z * plant);
	return mix(tex, dot(tex, LUMA) * light_curve(vec3(1.95, 1.22, 0.80)), plant * l.w * 0.80);
}

// solid blocks: t their picture, tint, n which way the face looks, enc where in the atlas. Returns the picture as the
// season has it, and in a how much snow lies on it. edge: how high in its block this side ends that snow hangs over, or 0
vec4 solid_year(vec3 tex, inout vec3 tint, vec3 n, vec2 enc, float edge) {
	if (season.w < 0.5) return vec4(tex, 0.0);
	bool turf = is_cell(enc, LAWN_CELL) || is_cell(enc, LAWN_SIDE);
	if (turf) tex = plant_year(tex, tint);
	bool side = is_cell(enc, LAWN_SIDE);
	if (n.y < 0.5 && !side && edge < 0.01) return vec4(tex, 0.0);
	float snow = snow_lies(world_pos - n * 0.02, lightv.x);
	if (snow <= 0.0) return vec4(tex, 0.0);
	// the picture of snowy ground, laid over whatever is there
	vec2 on = enc - floor(enc / 256.0) * 256.0;
	bool hangs = n.y < 0.5 && !side;
	if (hangs) on.y += edge - 1.0;             // (a slab's side begins half way down)
	vec3 white = solid_texture(on + (side || hangs ? SNOW_SIDE : SNOW_CELL) * 256.0).rgb;
	if (hangs) snow *= smoothstep(0.30, 0.50, white.b);       // only the snow of that picture, not its earth
	tint = mix(tint, vec3(max(tint.r, max(tint.g, tint.b))) * vec3(0.93, 0.98, 1.05), snow);
	return vec4(mix(tex, white, snow), snow);
}

const vec2 OAK = vec2(9.0, 0.0);             // leaves, and the sprigs round a crown
const vec2 OAK_TUFT = vec2(5.0, 7.0);
const vec2 BIRCH = vec2(3.0, 2.0);
const vec2 BIRCH_TUFT = vec2(6.0, 7.0);

float on_line(vec2 p, vec2 a, vec2 b) {
	vec2 d = b - a;
	return distance(p, a + d * clamp(dot(p - a, d) / dot(d, d), 0.0, 1.0));
}

// what a pixel of a crown is: 0 a leaf as ever · 1 nothing, the leaf fell · 2 a twig, which shows where leaves are gone.
// Whole sprigs go, not single dots, and no two blocks lose the same
int bough(vec2 uv, vec3 n, vec3 grew) {
	if (clim.y > -0.4 || season.w < 0.5) return 0;
	vec2 cell = floor(uv * 16.0);
	bool tuft = cell == OAK_TUFT || cell == BIRCH_TUFT;
	if (cell != OAK && cell != BIRCH && !tuft) return 0;
	vec3 at = floor(grew - n * 0.5);
	vec3 bit = at + vec3(floor(uv * ATLAS_PX / 9.0), 0.0) * 1.7;
	if (fract(sin(dot(bit, vec3(12.9898, 78.233, 37.719))) * 43758.5453) >= leaves_now(clim.y).y * 1.02) return 0;
	// drawn in the picture's own dots, turned about from block to block
	vec2 p = fract(uv * 16.0);
	if (!tuft) p = p * 2.0 - 0.5;
	p = (floor(p * 32.0) + 0.5) / 32.0;
	float turn = fract(sin(dot(at, vec3(3.17, 7.31, 5.23))) * 917.31);
	if (turn > 0.5) p.x = 1.0 - p.x;
	if (fract(turn * 2.0) > 0.6) p = p.yx;
	float d = on_line(p, vec2(0.0, 0.10), vec2(1.0, 0.86));
	d = min(d, on_line(p, vec2(0.30, 0.33), vec2(0.42, 1.0)) + 0.004);
	d = min(d, on_line(p, vec2(0.62, 0.57), vec2(1.0, 0.36)) + 0.008);
	d = min(d, on_line(p, vec2(0.36, 0.66), vec2(0.08, 0.86)) + 0.010);
	return d < 0.026 ? 2 : 1;
}

// leaves and plants: as solid_year(), and the crowns of oaks and birches turn. wave: 0.5 on leaves
vec3 cutout_year(vec3 tex, inout vec3 tint, vec3 n, vec3 grew, vec2 uv, float wave, int what) {
	if (season.w < 0.5 || wave < 0.4) return tex;
	vec2 cell = floor(uv * 16.0);
	bool oak = cell == OAK || cell == OAK_TUFT;
	bool birch = cell == BIRCH || cell == BIRCH_TUFT;
	if (what == 2) {
		tint = vec3(max(tint.r, max(tint.g, tint.b)));
		tex = light_curve(birch ? vec3(0.30, 0.25, 0.22) : vec3(0.150, 0.098, 0.062));
	} else if (oak || birch) {
		vec4 l = leaves_now(clim.y);
		if (l.x > 0.0) {
			// every tree has a time and a colour of its own: birches go gold, oaks anything from gold to deep red
			// (a block or two in every crown is a little ahead of the rest)
			vec2 m = textureLod(cloud_shadows, (grew.xz + grew.y * 0.3) / 230.0, 3.0).rg;
			vec3 block = floor(grew - n * 0.5);
			m += (fract(sin(vec2(dot(block, vec3(12.9898, 78.233, 37.719)), dot(block, vec3(39.346, 11.135, 83.155)))) * 43758.5453) - 0.5) * 0.09;
			float own = clamp((m.x - 0.5) * 2.4 + 0.5, 0.0, 1.0);
			float turned = smoothstep(own * 0.45, own * 0.45 + 0.5, l.x);
			float hue = clamp((m.y - 0.5) * 2.6 + 0.5, 0.0, 1.0) * (birch ? 0.30 : 1.0);
			vec3 gold = mix(vec3(3.30, 2.05, 0.20), vec3(3.30, 1.05, 0.10), smoothstep(0.0, 0.55, hue));
			gold = mix(gold, vec3(2.55, 0.32, 0.10), smoothstep(0.5, 1.0, hue));
			gold = mix(gold, vec3(1.50, 0.80, 0.36), l.y * 0.7);                           // brown at the end
			tex = mix(tex, dot(tex, LUMA) * light_curve(gold), turned);
			tint = mix(tint, vec3(max(tint.r, max(tint.g, tint.b))), turned);
		}
		tint *= mix(vec3(1.0), vec3(1.10, 1.14, 0.72), l.z);
	} else tex = plant_year(tex, tint);
	float snow = snow_lies(grew, lightv.x);
	if (snow > 0.0) {
		// it lies on top of a crown and is caught among the leaves
		snow *= wave < 0.6 ? clamp(0.30 + 0.75 * n.y, 0.12, 0.95) : 0.45;
		tint = mix(tint, vec3(max(tint.r, max(tint.g, tint.b))), snow);
		tex = mix(tex, light_curve(vec3(0.74, 0.80, 0.88)), snow);
	}
	return tex;
}

// a surface's own colour: texture × tint and ambient occlusion, as the eye sees it by night and in rain
vec3 surface(vec3 tex, vec3 tint) {
	vec3 a = tex * light_curve(look.x > 0.5 ? tint * patches(world_pos) : tint);
	// no land is born with a tint this red: it says how dry the grass is
	float dry = smoothstep(1.22, 1.72, tint.r / max(tint.g, 0.004));
	if (dry > 0.0) a = mix(a, dried(tex) * light_curve(vec3(tint.r)), dry);
	return look.y + look.z > 0.0 ? seen(a, lightv.x, lightv.y) : a;
}

// the wind crossing the land in gusts, 0 .. 1 here and now. tuft: see lawn()
float gust_at(vec2 at, vec2 tuft) {
	float g = textureLod(cloud_shadows, at / 190.0 - breeze.xy + tuft * 0.012, 0.0).r;
	float low = 0.55 - 0.25 * (breeze.z - 1.0);          // in a storm the lulls between them all but go
	return smoothstep(low, low + 0.4, g) * (0.55 + 0.9 * tuft.y);
}

// A meadow, not a carpet: tufts a little darker or drier than their neighbours, and the wind running over them in gusts
// that bend the blades and let their pale side show. Looked along rather than down on, grass is lighter too: you see the
// tips and not the ground between. A linear multiplier (natural light only)
vec3 lawn(vec3 at, vec3 n, vec3 view_world) {
	vec2 tuft = textureLod(cloud_shadows, at.xz / 47.0, 0.0).rg - 0.5;
	float gust = gust_at(at.xz, tuft);
	float along = 1.0 - clamp(dot(n, view_world), 0.0, 1.0);
	float pale = gust * 0.34 * wave_strength + along * along * along * 0.22;
	return (1.0 + 0.34 * tuft.y) * (1.0 + tuft.x * vec3(0.30, 0.06, -0.10)) * (1.0 + pale * vec3(1.10, 1.0, 0.75));
}

vec3 block_glow(vec3 albedo, vec3 normal_world) {
	return albedo * light_curve(glow_light(normal_world));
}

// true on OpenGL while the sun casts shadows (main.gd sets it with the shadows setting). Compatibility then draws
// the sun in a pass of its own that turns its light into sRGB by itself and adds it on top of the finished
// picture, so the difference below would go through the curve a second time: half-shadowed sides came out
// nearly fully lit and shadows hardly darkened anything (Mike's sunset glow). In that pass the difference is
// converted first (sun_pass_light), so the two passes add up to what the base pass gave. Only the sun (the one
// directional light) is drawn that way: the muzzle flash and lightning bolt cast no shadows and stay in the
// base pass, so callers pass LIGHT_IS_DIRECTIONAL as `directional`.
global uniform bool sun_additive;

// Godot 4.3's own OpenGL colour conversions (drivers/gles3/shaders/tonemap_inc.glsl), so the sun pass can
// work out exactly what the engine will do with its light
vec3 gl_linear_to_srgb(vec3 c) {
	return max(vec3(1.055) * pow(max(c, vec3(0.0)), vec3(0.416666667)) - vec3(0.055), vec3(0.0));
}
vec3 gl_srgb_to_linear(vec3 c) {
	return c * (c * (c * 0.305306011 + 0.682171111) + 0.012522878);
}
// the exact inverse of gl_linear_to_srgb (0 stays 0)
vec3 gl_srgb_undo(vec3 v) {
	return pow((max(v, vec3(0.0)) + vec3(0.055)) / 1.055, vec3(2.4)) * step(vec3(1e-7), v);
}
// What DIFFUSE_LIGHT must be in Compatibility's separate sun pass so the picture matches the base pass, where
// the sun adds `d` and the engine writes srgb(albedo * d + emission). The sun pass writes srgb(albedo * D) on
// top of srgb(emission) (the base pass, sun left out), so D = undo(srgb(albedo * d + e) - srgb(e)) / albedo.
// `albedo` is ALBEDO as light() sees it (already linearised); e is the base pass's linear emission for this
// glow (the terrain's block_glow). A plain pow(d, 2.2) was right at noon but several times too dark in moonlight
// and at dusk, where sRGB's toe lives (Mike's night numbers).
vec3 sun_pass_light(vec3 d, vec3 glow, vec3 albedo) {
	vec3 e = gl_srgb_to_linear(gl_linear_to_srgb(albedo) * light_curve(glow));
	vec3 add = gl_linear_to_srgb(albedo * d + e) - gl_linear_to_srgb(e);
	return gl_srgb_undo(add) / max(albedo, vec3(1e-4));
}

// what a sun/moon contribution `s` (already divided by PI) adds to DIFFUSE_LIGHT. On OpenGL the curve has to
// take the glow and the sun together (curve(a + b) is not curve(a) + curve(b)), so the glow is worked out
// again here and only the difference is added.
vec3 sun_add(vec3 s, vec3 glow, bool directional, vec3 albedo) {
	if (!opengl_srgb) return s;
	vec3 d = light_curve(glow + s) - light_curve(glow);
	return (sun_additive && directional) ? sun_pass_light(d, glow, albedo) : d;
}

void terrain_light(vec3 normal, vec3 light_dir, vec3 light_color, float attenuation, vec3 normal_world, bool directional, vec3 albedo, inout vec3 diffuse) {
	// the sun and moon reach only places that see the sky (shadows refine this near the player); a lamp, a
	// fireball or the Warden's lantern lights a cave as well
	float gate = directional ? smoothstep(0.55, 0.95, lightv.x) * clear_sun : 1.0;
	// LIGHT_COLOR arrives multiplied by PI (Godot's own Lambert divides it back out)
	vec3 s = clamp(dot(normal, light_dir), 0.0, 1.0) * attenuation * sun_light_colour(light_color) * gate / PI;
	diffuse += sun_add(s, opengl_srgb ? glow_light(normal_world) : vec3(0.0), directional, albedo);
}
