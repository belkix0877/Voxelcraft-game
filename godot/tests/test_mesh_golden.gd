extends RefCounted
## Mesher speed-ups must leave every mesh exactly as it was. MESH_GOLDEN is mesh_hash.gd's hash of 50
## chunks' meshes (seed 4242) before 7i (c7f57cf).

const MESH_GOLDEN := 918964478
const MeshHash := preload("res://tests/mesh_hash.gd")


func test_meshes_unchanged() -> String:
	var h: int = MeshHash.mesh_hash(WorldGen.new(4242))
	if h != MESH_GOLDEN:
		return "meshes changed: hash %d, before 7i it was %d" % [h, MESH_GOLDEN]
	return ""
