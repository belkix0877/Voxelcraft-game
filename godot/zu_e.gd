extends SceneTree
var r
func _initialize() -> void:
	await process_frame
	r = load("res://zt_e.gd").new()
	r.run(self)
