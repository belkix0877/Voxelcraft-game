shader_type spatial;
// Water: translucent, rippling surface normal, sky reflection at grazing angles.
render_mode blend_mix, cull_disabled, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx, ambient_light_disabled;
#include "res://world/terrain_common.gdshaderinc"

uniform vec3 deep_color : source_color = vec3(0.12, 0.30, 0.62);
uniform float opacity = 0.78;

void fragment() {
	vec4 t = texture(atlas, UV);
	vec2 p = world_pos.xz;
	float tt = TIME * 0.8;
	vec2 g = vec2(cos(p.x * 1.9 + tt * 1.7) * 0.5 + cos((p.x + p.y) * 3.1 + tt * 2.3) * 0.3,
	              cos(p.y * 1.7 + tt * 1.4) * 0.5 + cos((p.y - p.x) * 2.7 + tt * 2.0) * 0.3) * 0.06;
	vec3 wn = normalize(vec3(g.x, 1.0, g.y));
	if (abs(NORMAL.y) > 0.5) NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	// deep_color is used as a linear value on Vulkan (an unset default isn't converted): sRGB on OpenGL
	ALBEDO = mix(t.rgb, light_curve(deep_color), 0.35);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALPHA = clamp(opacity + fres * 0.2, 0.0, 1.0);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	EMISSION = ALBEDO * light_curve(glow_light(vec3(0.0, 1.0, 0.0)) * 0.8);
}

// the sun and moon light (and glint on) water only where it sees the sky, like the terrain around it: without
// this, water in caves and under trees shone in full sun whenever shadows were off
void light() {
	float gate = smoothstep(0.55, 0.95, lightv.x);
	vec3 s = clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION * sun_light_colour(LIGHT_COLOR) * gate / PI;
	DIFFUSE_LIGHT += sun_add(s, opengl_srgb ? glow_light(vec3(0.0, 1.0, 0.0)) * 0.8 : vec3(0.0));
	vec3 h = normalize(LIGHT + VIEW);
	float spec = pow(clamp(dot(NORMAL, h), 0.0, 1.0), 120.0) * SPECULAR_AMOUNT;
	SPECULAR_LIGHT += spec * ATTENUATION * LIGHT_COLOR * gate * 0.25;
}
