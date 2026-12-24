extends SceneTree
## starts looks.gd on whatever build this project is (run.sh does it all)
func _initialize() -> void:
	await process_frame
	var here := String(get_script().resource_path).get_base_dir()
	var rig: Node = load(here + "/looks.gd").new()
	root.add_child(rig)
	rig.begin(self, OS.get_environment("SPOTS") if OS.get_environment("SPOTS") != "" else here + "/spots.json")
