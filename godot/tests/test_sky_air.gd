extends RefCounted
## The natural sky's clouds and the air (world/cloud_sky.gd, world/air.gd): the same for everyone in a world, gentle through
## the day, and told to every shader that draws the world.

var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func _source(path: String) -> String:
	return (load(path) as Shader).code if path.ends_with(".gdshader") else (load(path) as ShaderInclude).code

func test_clouds_follow_the_world() -> String:
	var least := 1.0
	var most := 0.0
	var last := CloudSky.cover(0.0, 42, 0.0)
	for i in range(1, 2000):
		var c := CloudSky.cover(i * 2.0, 42, 0.0)
		if absf(c - last) > 0.01: return "the clouds jump at %d s" % (i * 2)
		last = c; least = minf(least, c); most = maxf(most, c)
	if least < 0.1 or most > 0.7: return "fair weather runs from %.2f to %.2f" % [least, most]
	if most - least < 0.2: return "every fair day looks the same"
	if CloudSky.cover(500.0, 42, 1.0) < 0.95: return "rain falls from an open sky"
	if CloudSky.high(500.0, 42, 1.0) > 0.0: return "high clouds show through a storm"
	if CloudSky.drift(100.0, 42) != CloudSky.drift(100.0, 42) or CloudSky.drift(100.0, 42) == CloudSky.drift(100.0, 43): return "the clouds don't follow the world's seed"
	if CloudSky.drift(100.0, 42).distance_to(CloudSky.drift(101.0, 42)) > 5.0: return "the wind blows too hard"
	if CloudSky.drift(9.0, -12345).x < -100.0: return "a negative seed sends the clouds off"
	return ""

func test_mist_belongs_to_the_morning() -> String:
	var dawn := Air.mist(0.0, true, 3, 0.0)
	if dawn <= 0.0: return "no mist at dawn"
	if Air.mist(1.0, true, 3, 0.0) > 0.0 or Air.mist(-1.0, true, 3, 0.0) > 0.0: return "mist at noon or midnight"
	if Air.mist(0.0, false, 3, 0.0) >= dawn: return "the evening is as misty as the morning"
	if Air.mist(0.6, true, 3, 1.0) <= 0.0: return "no mist after rain"
	for d in 60:
		if Air.mist(0.0, true, d, 0.0) > 0.0241: return "day %d is too misty to play" % d
	return ""

## whatever is drawn into the world's distance must fade into the same sky, or its outline shows
func test_every_shader_shares_the_air() -> String:
	if not _source("res://world/sky.gdshader").contains("sky_air("): return "the sky has colours of its own"
	if not _source("res://world/air.gdshaderinc").contains("sky_air("): return "the fog has colours of its own"
	var seen := 0
	for f in DirAccess.get_files_at("res://world"):
		if not f.ends_with(".gdshader") or not (f.begins_with("terrain") or f.begins_with("far_terrain")): continue
		seen += 1
		var src := _source("res://world/" + f)
		if src.contains("terrain_rich.gdshaderinc"): src += _source("res://world/terrain_rich.gdshaderinc")
		if not src.contains("FOG = "): return "%s uses the engine's fog" % f
	if seen < 6: return "found only %d land shaders" % seen
	if not _source("res://world/water_common.gdshaderinc").contains("FOG = "): return "the water uses the engine's fog"
	if not _source("res://entities/mob.gdshader").contains("FOG = "): return "creatures use the engine's fog"
	return ""

func test_better_presets_draw_rounder_clouds() -> String:
	var last := 0
	for q in ["off", "low", "high", "ultra"]:
		if int(CloudSky.STEPS[q]) <= last: return "%s draws no better clouds than the one below" % q
		last = CloudSky.STEPS[q]
	if load(CloudSky.MAP) == null: return "the cloud map is missing"
	return ""
