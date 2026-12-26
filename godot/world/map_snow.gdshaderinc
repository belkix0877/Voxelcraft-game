// Snow on the maps (world/map_snow.gd). The map keeps its summer colours; this lays the winter over them as it is drawn,
// by the rule the land goes by (Seasons.snow_line, snow_at), but worked out for each place's own latitude: the big map
// shows both sides of the equator at once.
uniform sampler2D own_map : filter_linear, repeat_enable;   // how warm each place is of itself
uniform float own_size = 2048.0;                            // blocks it reaches before it goes round again
uniform vec3 lies = vec3(1.0, 1.0, 0.0);                    // how far the snow came, north and south · 0: no year here
uniform float poles = 1.0;                                  // 0: a world without poles, the same from end to end

vec3 with_snow(vec3 c, vec2 block) {
	if (lies.z < 0.5) return c;
	float s = poles > 0.5 ? sin(radians(35.0 - block.y / 100.0)) : sin(radians(35.0));
	float line = -0.5 - (s >= 0.0 ? lies.x : lies.y) * clamp(abs(s) / sin(radians(35.0)), 0.0, 1.25) * 0.8;
	float k = smoothstep(0.0, 0.16, line - textureLod(own_map, block / own_size, 0.0).r);
	if (k <= 0.0) return c;
	// water stays water, only paler: a map can't promise that the ice holds
	if (c.b > c.r * 1.3 && c.b > c.g * 1.12) return mix(c, vec3(0.55, 0.69, 0.82), 0.4 * k);
	// woods and slopes stay darker than open ground, so you still know the land by its shapes
	float lum = dot(c, vec3(0.30, 0.59, 0.11));
	return mix(c, mix(vec3(lum), vec3(0.90, 0.94, 0.98) * mix(0.66, 1.0, smoothstep(0.12, 0.5, lum)), 0.86), k);
}
