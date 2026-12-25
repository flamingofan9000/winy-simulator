extends Node
## "Beautiful" graphics. The classic look is the Compatibility renderer with flat,
## unlit colours. Beautiful restarts the game on Forward+ and, as the 3D world is
## built, swaps in lit materials and real lamps. Nothing here touches any rule.

const RESTARTED: String = "--graphics-restarted"
const LEVELS: Array[String] = ["classic", "beautiful", "insane"]

## What this run is drawn with: "classic", "beautiful" or "insane".
var active: String = "classic"
var painter: Node


func _ready() -> void:
	var wanted: String = level_wanted()
	# Updater may be about to hand over to a newer copy: leave it to that one.
	if wanted == "classic" or DisplayServer.get_name() == "headless" or Updater.leaving:
		return
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		_start(wanted)
	elif not OS.get_cmdline_user_args().has(RESTARTED):
		_restart.call_deferred(true)
	# Otherwise this PC could not do Forward+, so it stays classic.


## Only the Windows build can draw it: browsers have no Forward+.
func supported() -> bool:
	return not OS.has_feature("web")


func level_wanted() -> String:
	var level: String = str(SettingsManager.value("graphics"))
	return level if supported() and LEVELS.has(level) else "classic"


## True if the chosen level needs the game to start again to be seen.
func needs_restart() -> bool:
	return level_wanted() != active


func restart() -> void:
	GameManager.persist()
	_restart(level_wanted() != "classic")


func _restart(forward: bool) -> void:
	if OS.create_process(OS.get_executable_path(), restart_args(forward)) > 0:
		get_tree().quit()


func restart_args(forward: bool) -> PackedStringArray:
	var args: PackedStringArray = []
	# Running from the project folder rather than an exported game.
	var engine: PackedStringArray = OS.get_cmdline_args()
	for i: int in engine.size() - 1:
		if engine[i] == "--path":
			args.append(engine[i])
			args.append(engine[i + 1])
	if forward:
		args.append_array(["--rendering-method", "forward_plus"])
	args.append("--")
	for arg: String in OS.get_cmdline_user_args():
		# Without the updater's own mark it starts the newest copy again.
		if arg != RESTARTED and arg != Updater.LAUNCHED_ARG:
			args.append(arg)
	args.append(RESTARTED)
	return args


func _start(level: String) -> void:
	active = level
	painter = (load("res://scripts/graphics/beauty_painter.gd") as GDScript).new()
	painter.name = "BeautyPainter"
	painter.insane = level == "insane"
	add_child(painter)
