shader_type spatial;
// The Realistic preset's ground: terrain_rich.gdshader, and the textures have real depth.
render_mode cull_back, diffuse_lambert, ambient_light_disabled;
#define DEEP
#include "res://world/terrain_rich.gdshaderinc"
