extends SceneTree
## Stands in for cloudflared in tests: logs an address like a Quick Tunnel does,
## then waits to be shut down. It opens no connection of any kind.

func _initialize() -> void:
	var arguments: PackedStringArray = OS.get_cmdline_user_args()
	var log_path: String = arguments[arguments.find("--logfile") + 1]
	var file: FileAccess = FileAccess.open(log_path, FileAccess.WRITE)
	file.store_line("ERR failed to reach https://api.trycloudflare.com once")
	if arguments.has("--die"):
		file.store_line("ERR the fake tunnel is giving up")
		file.close()
		quit(1)
		return
	file.store_line("INF |  https://fake-winy-test-tunnel.trycloudflare.com  |")
	file.store_line("ARGS " + " ".join(arguments))
	file.close()
	create_timer(60.0).timeout.connect(quit)
