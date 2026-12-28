extends SceneTree
var r
func _initialize() -> void:
	await process_frame
	r = load("res://zt_g.gd").new()
	r.run(self)
