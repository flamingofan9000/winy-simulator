extends Node
## Loads every script, scene and resource and reports the ones that fail.
## Run: godot --headless --path . res://tests/check_project.tscn -- --testmode

var checked: int = 0
var failed: Array[String] = []


func _ready() -> void:
	_walk("res://")
	print("CHECKED %d FAILED %d" % [checked, failed.size()])
	for path: String in failed:
		print("  FAILED ", path)
	get_tree().quit(0 if failed.is_empty() else 1)


func _walk(folder: String) -> void:
	for sub: String in DirAccess.get_directories_at(folder):
		if not sub.begins_with("."):
			_walk(folder.path_join(sub))
	for file: String in DirAccess.get_files_at(folder):
		var path: String = folder.path_join(file)
		if not (file.ends_with(".gd") or file.ends_with(".tscn") or file.ends_with(".tres") or file.ends_with(".gdshader")):
			continue
		if folder.ends_with("tools"):
			continue
		checked += 1
		var resource: Resource = ResourceLoader.load(path)
		if resource == null or (resource is GDScript and not (resource as GDScript).can_instantiate()):
			failed.append(path)
