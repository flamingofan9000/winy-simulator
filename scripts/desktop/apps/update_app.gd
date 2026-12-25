extends DesktopApp
## Installs fixes. Also installs problems.

var _progress: ProgressBar
var _log: Label
var _running: float = -1.0
var checks: int = 0


func _build() -> void:
	var button: Button = UIKit.button("Check for updates", start, Vector2(150, 26))
	button.name = "Check"
	add_child(button)
	_progress = ProgressBar.new()
	_progress.custom_minimum_size.y = 14
	add_child(_progress)
	_log = text("WinyOS is up to date, probably.")
	add_child(_log)


func start() -> void:
	if _running >= 0.0:
		return
	_running = 0.0
	_log.text = "Contacting Winy servers (the cupboard)..."


func _process(delta: float) -> void:
	if _running < 0.0:
		return
	_running += delta
	_progress.value = minf(100.0, _running * 50.0)
	if _running >= 2.0:
		_running = -1.0
		finish()


func finish() -> void:
	checks += 1
	_progress.value = 100.0
	if desktop.ui_broken:
		desktop.ui_broken = false
		if session() != null:
			session().repair_interface()
		_log.text = "Rolled back KB-WINY-404. Your buttons have been returned."
		AudioManager.sfx("power_up", 1.5)
		return
	var notes: Array[String] = [
		"Installed 1 fix. Introduced 3 features nobody asked for.",
		"Update KB-WINY-11: WinyOS 11 is now officially WinyOS 10 again.",
		"No updates. The update about updates is up to date.",
		"Installed: rounder corners, smaller buttons (not visible), new sadness.",
	]
	_log.text = notes[(checks - 1) % notes.size()]
