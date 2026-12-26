shader_type spatial;
// the sunlight, and the moonlight, in a Noonwell (world/noonwell_manager.gd): the patch it throws on the walls and the floor, and the beam between
// the eye and there. For every point of the well's inside it asks whether the sun, seen from there, stands in the eye; so it
// is where the light really falls, also on Low, where nothing casts a shadow.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
uniform vec3 foot;              // the middle of the well's floor
uniform float lid = 32.0;       // the roof's underside over it, and
uniform float thick = 2.0;      // how thick the roof is with the eye's rim
uniform float half_well = 3.5;
uniform float half_eye = 1.5;
uniform vec2 slope;             // how far the light has moved aside for each block it comes down: the sun's (x, z) / y
uniform float strength = 0.0;
uniform vec3 tint = vec3(1.0, 0.84, 0.52);   // gold by day, pale by the moon
uniform float wake = 0.0;       // 0 .. 1: the middle stone has seen the sun this long
uniform float open = 0.0;       // the door in the west wall is gone
uniform bool beam = false;
varying vec3 at;

float inside(vec2 q, float edge) {
	vec2 d = vec2(half_eye) - abs(q);
	return smoothstep(0.0, edge, d.x) * smoothstep(0.0, edge, d.y);
}

void vertex() {
	if (beam) {                 // a box of the eye's width, sheared along the light
		VERTEX.xz -= slope * (lid - VERTEX.y);
	}
	at = VERTEX;
}

void fragment() {
	float a;
	if (beam) {
		if (max(abs(at.x), abs(at.z)) > half_well || at.y < 0.0) discard;
		float dust = 0.75 + 0.25 * sin(at.y * 1.7 + TIME * 0.35 + at.x * 2.0) * sin(at.z * 2.3 - TIME * 0.27 + at.y * 0.6);
		a = 0.085 * dust * mix(0.55, 1.0, at.y / lid);
	} else {
		if (at.x > half_well - 0.1 && at.y < 2.0 && at.z > -0.5 && at.z < 1.5) discard;                 // the way in from the stair
		if (open > 0.5 && at.x < 0.1 - half_well && at.y < 3.0 && abs(at.z) < 1.5) discard;
		float up = lid - at.y;
		a = inside(at.xz + slope * up, 0.10) * inside(at.xz + slope * (up + thick), 0.10) * 0.62;
		if (at.y < 0.1) {
			float r = length(at.xz);
			a += wake * (0.55 * smoothstep(0.75, 0.2, r) + 0.35 * smoothstep(0.35, 0.0, abs(r - wake * 3.4)));
		}
	}
	ALBEDO = tint;
	ALPHA = a * strength;
}
