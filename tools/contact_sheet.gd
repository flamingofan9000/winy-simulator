extends SceneTree
## Debug helper: tiles sprites and textures into one large preview image.
## Run: godot --headless --path . -s res://tools/contact_sheet.gd -- <output.png>


func _initialize() -> void:
	var files: Array[String] = []
	for folder: String in ["res://assets/sprites", "res://assets/textures"]:
		for name: String in DirAccess.get_files_at(folder):
			if name.ends_with(".png"):
				files.append(folder.path_join(name))
	var cell: int = 100
	var columns: int = 10
	var sheet: Image = Image.create_empty(columns * cell, ((files.size() + columns - 1) / columns) * cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.35, 0.5, 0.45))
	for i: int in files.size():
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(files[i]))
		img.convert(Image.FORMAT_RGBA8)
		var factor: float = 96.0 / float(maxi(img.get_width(), img.get_height()))
		img.resize(int(img.get_width() * factor), int(img.get_height() * factor), Image.INTERPOLATE_NEAREST)
		sheet.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i((i % columns) * cell + 2, (i / columns) * cell + 2))
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	sheet.save_png(arguments[0] if arguments.size() > 0 else "user://sheet.png")
	print("SHEET_OK ", files.size())
	quit()
