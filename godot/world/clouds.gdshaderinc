// The natural sky's clouds (Settings "clouds" with the natural light; numbers from world/cloud_sky.gd). They are part of
// the sky itself, so they are drawn only where sky shows and nothing is drawn twice. A layer of heaps stands on the map
// assets/look/clouds.png: each look-up says how high the cloud is there, and the view ray steps up through the layer until
// it meets one. The land curves away under them, so they come down to the horizon.
uniform int cloud_steps = 0;                      // look-ups along the ray: 0 no clouds, 1 Low (flatter), 4 Medium, more = rounder sides
uniform sampler2D cloud_map : filter_linear_mipmap, repeat_enable;
uniform vec4 cloud_at = vec4(0.0, 100.0, 0.0, 60.0);   // the eye on the map (x, z in blocks) · y the layer's foot above the eye · w how thick it is
uniform float cloud_cover = 0.4;                  // how much of the sky they fill, 0..1
uniform vec3 cloud_front = vec3(0.0);               // xy toward windward · z how much more cloud stands on that side (less: below 0)
uniform float cloud_high = 0.4;                   // the thin streaks far above them, 0..1
uniform vec3 cloud_light = vec3(0.0, 1.0, 0.0);   // toward the sun, or the moon at night
uniform vec3 cloud_sun = vec3(1.0);               // these three are linear on every renderer
uniform vec3 cloud_bright = vec3(0.6);            // what the open sky gives their tops
uniform vec3 cloud_dark = vec3(0.3);              // and what is left under them

const float CLOUD_MAP = 1500.0;                   // blocks across the map
const float CURVE = 26000.0;

// how far out (over the ground) a ray rising by `rise` per block meets a layer `up` blocks above
float layer_reach(float rise, float up) {
	return 2.0 * up / (rise + sqrt(rise * rise + 2.0 * up / CURVE));
}

// how high the cloud stands here: 0 none .. 1 the top of the layer
float cloud_top(vec2 p, float lod) {
	vec2 m = textureLod(cloud_map, p / CLOUD_MAP, lod).rg;
	float cover = clamp(cloud_cover + cloud_front.z * clamp(dot(p - cloud_at.xz, cloud_front.xy) / 700.0, -1.0, 1.0), 0.0, 1.0);
	float c = clamp((m.r - 1.0 + cover) / (0.30 + 0.55 * cover), 0.0, 1.0);
	c = clamp(c - (1.0 - m.g) * (1.0 - c) * 0.30, 0.0, 1.0);
	// rain closes the last gaps: heaps still, but standing on one grey sheet
	float sheet = smoothstep(0.72, 0.95, cover);
	return sqrt(mix(c, 0.22 + 0.78 * m.r * (0.75 + 0.25 * m.g), sheet));
}

// lays the clouds over the sky `behind`, seen along d
// (grain: a value 0..1 that differs from pixel to pixel)
vec3 clouds(vec3 behind, vec3 haze, vec3 d, float grain) {
	float flat_len = max(length(d.xz), 1e-4);
	vec2 way = d.xz / flat_len;
	float rise = d.y / flat_len;
	float ahead = max(dot(d, cloud_light), 0.0);
	float low = smoothstep(0.0, 0.05, d.y);

	// the high streaks
	float far_out = layer_reach(rise, 700.0);
	float streak = textureLod(cloud_map, (cloud_at.xz * 0.35 + way * far_out) / 6200.0, log2(1.0 + far_out * 0.0003)).b;
	streak = streak * streak * cloud_high * low * 0.60;
	vec3 col = mix(behind, cloud_sun * (0.62 + 0.9 * pow(ahead, 8.0)) + cloud_bright * 0.55, streak);

	// the heaps
	float r0 = layer_reach(rise, cloud_at.y);
	float r1 = layer_reach(rise, cloud_at.y + cloud_at.w);
	float lod = max(log2(r0 * 0.0009 / sqrt(clamp(rise, 0.05, 1.0))), 0.0);
	// steps up through the layer, each letting less through where the ray is deeper inside a cloud; what is seen lies at the
	// average of the places that stopped it. The softness covers one step, so the steps don't show
	float n = float(cloud_steps);
	// where the steps are longer than the heaps, look at a blurrier map; and with many steps start each pixel's a little
	// apart, or clouds show them as ribs and combed edges (less so up high, where it would show as a fine hatching)
	bool fine = cloud_steps >= 8;
	float step_lod = max(lod, log2((r1 - r0) / n * (1024.0 / CLOUD_MAP)) - (fine ? 1.2 : 2.0));
	float shift = fine ? (grain - 0.5) * mix(0.45, 0.7, smoothstep(40.0, 130.0, (r1 - r0) / n)) : 0.0;
	float through = 1.0, k = 0.0, top = 0.0;
	if (cloud_steps == 1) {
		// one look, a third of the way up: the same heaps in the same places, without their sides
		float t = cloud_top(cloud_at.xz + way * mix(r0, r1, 0.33), lod + 0.5);
		float stop = smoothstep(0.12, 0.66, t);
		k = stop * 0.62 * t;
		top = stop * t;
		through = 1.0 - stop;
	} else for (int i = 0; i <= cloud_steps; i++) {
		float at = clamp((float(i) + shift) / n, 0.0, 1.0);
		float t = cloud_top(cloud_at.xz + way * mix(r0, r1, at), step_lod);
		// inside a cloud: below its top, and above its foot, which rounds up at the edges
		float f = min(t - at, at - 0.20 * (1.0 - t) * (1.0 - t));
		float stop = smoothstep(-0.45, 1.1, f * n) * smoothstep(0.05, 0.62, t);
		k += through * stop * at;
		top += through * stop * t;
		through *= 1.0 - stop;
		if (through < 0.03) break;
	}
	float body = 1.0 - through;
	if (body <= 0.004) return col;
	k /= body;
	top = max(top / body, k);
	vec2 p = cloud_at.xz + way * mix(r0, r1, k);

	// the light: how much cloud stands between here and the sun, above it and beside it
	float side = max(length(cloud_light.xz), 1e-4);
	vec2 to_sun = cloud_light.xz / side;
	float climb = clamp(cloud_light.y / side, 0.0, 4.0);
	float beside = cloud_top(p + to_sun * 34.0, lod) - k - 34.0 * climb / cloud_at.w;
	float over = (top - k) * (0.30 + 0.80 * clamp(cloud_light.y, 0.0, 1.0));
	float lit = exp(-2.6 * over - 2.4 * max(beside, 0.0));
	float thin = exp(-3.2 * top);
	vec3 shade = mix(cloud_dark, cloud_bright, clamp(0.75 * k + 1.1 * thin, 0.0, 1.0));
	vec3 c = shade + cloud_sun * (lit * 0.76 + thin * (0.25 + 1.6 * pow(ahead, 10.0)));
	c = mix(haze, c, exp(-r0 / mix(1500.0, 480.0, smoothstep(0.72, 0.95, cloud_cover))));
	return mix(col, c, body * low);
}
