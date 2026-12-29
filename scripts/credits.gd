extends SceneTree
## Bundle the applicable notices from the same Godot build used for export.


func _initialize() -> void:
	var output := FileAccess.open("res://build/GODOT-NOTICES.txt", FileAccess.WRITE)
	if not output:
		quit(1)
		return
	output.store_line(Engine.get_license_text())
	for component: Dictionary in Engine.get_copyright_info():
		output.store_line("\n" + component.name)
		for part: Dictionary in component.parts:
			output.store_line("License: " + part.license)
			for author: String in part.copyright:
				output.store_line(author)
	var licenses := Engine.get_license_info()
	for key: String in licenses:
		output.store_line("\n---- " + key + " ----\n")
		output.store_line(licenses[key])
	output.flush()
	var error := output.get_error()
	output.close()
	quit(0 if error == OK else 1)
