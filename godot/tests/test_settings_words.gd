extends RefCounted
## What the settings say about themselves: what each one does, never "as in version so-and-so", which tells a new player nothing.
var tree: SceneTree

func setup(t: SceneTree) -> void:
	tree = t

func test_no_setting_is_explained_by_an_old_version() -> String:
	var was: bool = Settings.opengl_srgb
	var err := ""
	for opengl in [true, false]:      # (the water's text differs)
		Settings.opengl_srgb = opengl
		var s: Control = load("res://ui/settings_screen.gd").new()
		tree.root.add_child(s)
		var version := RegEx.create_from_string("\\b1\\.\\d+\\.\\d+\\b")
		var hints := 0
		for l: Label in s.find_children("*", "Label", true, false):
			if l == s.api_note: continue          # (the driver's own version stands there)
			if l.text.length() > 40: hints += 1
			if version.search(l.text) != null: err = "a setting names a version: " + l.text
		if hints < 10: err = "the settings' texts weren't found (%d)" % hints
		s.free()
	Settings.opengl_srgb = was
	return err
