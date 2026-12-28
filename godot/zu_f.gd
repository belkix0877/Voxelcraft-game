extends SceneTree
var r
func _initialize() -> void:
	await process_frame
	r = load("res://zt_f.gd").new()
	r.run(self)
