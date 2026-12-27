extends SceneTree
## Writes the licences of the Godot engine and of everything inside it to the file named after "--". tools/credits.py runs it.


func _initialize() -> void:
	var out := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	out.store_string("GODOT ENGINE\n\n%s\n\nWHAT THE ENGINE IS MADE WITH\n\n" % Engine.get_license_text().strip_edges())
	for part: Dictionary in Engine.get_copyright_info():
		out.store_string("%s\n" % part.name)
		for piece: Dictionary in part.parts:
			for who: String in piece.copyright: out.store_string("    (c) %s\n" % who)
			out.store_string("    Licence: %s\n" % piece.license)
	var texts := Engine.get_license_info()
	for id: String in texts:
		out.store_string("\n%s\n%s\n%s\n" % ["-".repeat(100), id, "-".repeat(100)] + String(texts[id]).strip_edges() + "\n")
	out.close()
	quit()
