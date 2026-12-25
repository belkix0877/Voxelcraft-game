extends RefCounted
## Mesher speed-ups must leave every mesh exactly as it was. MESH_GOLDEN is mesh_hash.gd's hash of 50
## chunks' meshes (seed 4242), taken with plain leaves (fancy off) on b5bfd69, before the crowns became round: those are
## test_crowns.gd's.

const MESH_GOLDEN := 1659085802
const MeshHash := preload("res://tests/mesh_hash.gd")


func test_meshes_unchanged() -> String:
	var h: int = MeshHash.mesh_hash(WorldGen.new(4242))
	if h != MESH_GOLDEN:
		return "meshes changed: hash %d, it was %d" % [h, MESH_GOLDEN]
	return ""
