extends Node
## Cloudflare Quick Tunnel subprocess lifecycle, using a stand-in program.
##   godot --headless --path . res://tests/tunnel_check.tscn -- --testmode --fake=<path to a copy named cloudflared.exe>

var passed: int = 0
var failed: int = 0


func check(ok: bool, text: String) -> void:
	if ok:
		passed += 1
		print("  ok   ", text)
	else:
		failed += 1
		print("  FAIL ", text)


func until(condition: Callable, seconds: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while not condition.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await get_tree().process_frame
	return true


func _ready() -> void:
	var fake: String = ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--fake="):
			fake = argument.trim_prefix("--fake=")
	if fake.is_empty() or not OS.get_cmdline_user_args().has("--testmode"):
		printerr("Needs -- --testmode --fake=<path>.")
		get_tree().quit(2)
		return
	var script: String = ProjectSettings.globalize_path("res://tests/fake_cloudflared.gd")
	var prefix: PackedStringArray = ["--headless", "--script", script, "--"]
	var port: int = 24996

	check(CloudflareTunnel.find_executable(fake) == fake, "a chosen program path is accepted")
	check(CloudflareTunnel.find_executable(fake + ".missing").is_empty(), "a missing program is reported as missing")
	check(CloudflareTunnel.parse_url("see https://api.trycloudflare.com").is_empty(), "the API address is not mistaken for a tunnel")
	check(Net.host("tunnel", port, "abc", "Host").length() > 0 and not Net.active, "a tunnel session refuses a short password")

	check(Net.host("tunnel", port, "teamwork1", "Host").is_empty(), "the WebSocket host starts")
	check(Net.invite.is_empty(), "no invite until the tunnel reports one")
	var failures: Array = []
	Net.tunnel.failed.connect(func(detail: String) -> void: failures.append(detail))
	check(Net.tunnel.start(fake, port, prefix), "the tunnel program is launched")
	var pid: int = Net.tunnel.pid
	check(await until(func() -> bool: return not Net.invite.is_empty(), 30.0), "the public address is read from the log")
	check(Net.invite == "https://fake-winy-test-tunnel.trycloudflare.com", "the invite is that address: %s" % Net.invite)
	var log_text: String = FileAccess.get_file_as_string(Net.data_folder.path_join("tunnel.log"))
	check(log_text.contains("--url http://127.0.0.1:%d" % port), "only the game port on 127.0.0.1 is offered to the tunnel")
	check(Net.websocket_url(Net.invite) == "wss://fake-winy-test-tunnel.trycloudflare.com", "a client turns the link into a secure WebSocket address")
	check(Net.websocket_url("http://example.com").is_empty(), "plain remote addresses are refused")
	check(OS.is_process_running(pid), "the program is running while the session is open")
	Net.leave()
	check(await until(func() -> bool: return not OS.is_process_running(pid), 10.0), "ending the session ends the program")
	check(failures.is_empty(), "ending it on purpose is not reported as a failure")

	check(Net.host("tunnel", port, "teamwork1", "Host").is_empty(), "hosting again")
	Net.tunnel.start(fake, port, PackedStringArray(["--headless", "--script", script, "--", "--die"]))
	check(await until(func() -> bool: return not failures.is_empty(), 30.0), "a tunnel that stops is reported")
	check(Net.invite.is_empty() and Net.active, "the invite is withdrawn and the session stays up")
	Net.leave()

	# A crash leaves the program behind; the next start ends it.
	var first: CloudflareTunnel = CloudflareTunnel.new()
	first.use_folder(Net.data_folder)
	add_child(first)
	first.start(fake, port, prefix)
	var stale: int = first.pid
	first.set_process(false)
	first.pid = -1
	check(OS.is_process_running(stale), "a program is left behind")
	var second: CloudflareTunnel = CloudflareTunnel.new()
	second.use_folder(Net.data_folder)
	add_child(second)
	second.close_stale()
	check(await until(func() -> bool: return not OS.is_process_running(stale), 10.0), "the next run closes it")

	# A recycled process id that belongs to something else is left alone.
	var other: int = OS.create_process(OS.get_executable_path(), ["--headless", "--script", script, "--", "--logfile", ProjectSettings.globalize_path(Net.data_folder.path_join("other.log"))])
	var record: FileAccess = FileAccess.open(Net.data_folder.path_join("tunnel.pid"), FileAccess.WRITE)
	record.store_string("%d\ncloudflared.exe" % other)
	record.close()
	second.close_stale()
	await get_tree().create_timer(1.0).timeout
	check(OS.is_process_running(other), "an unrelated program with that process id is not touched")
	OS.kill(other)

	print("TUNNEL DONE passed=%d failed=%d" % [passed, failed])
	AudioManager.stop_all()
	get_tree().quit(0 if failed == 0 else 1)
