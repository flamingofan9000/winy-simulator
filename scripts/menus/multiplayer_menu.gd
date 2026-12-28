extends Control
## WinyOS Corporate Networking Department: hosting, joining and diagnostics.

const METHODS: Array = [["lan", "LAN"], ["tailscale", "Tailscale"], ["tunnel", "Cloudflare Quick Tunnel"]]

var overlay: Control
var status: Label

var _name_entry: LineEdit
var _column: VBoxContainer
var _thread: Thread
var _tailscale: Dictionary = {}
var _tailscale_waiters: Array[Callable] = []
var _search_time: float = 0.0
var _found: VBoxContainer
var _join_method: OptionButton
var _join_address: LineEdit
var _join_password: LineEdit


func _ready() -> void:
	if Net.active:
		Net.leave()
	SceneManager.place_subtitles()
	var background: ColorRect = ColorRect.new()
	background.color = Color("#123c4a")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var window: PanelContainer = UIKit.panel(UIKit.CHROME, UIKit.INK, 8)
	UIKit.place(window, Rect2(60, 24, 840, 492))
	add_child(window)
	var page: VBoxContainer = UIKit.vbox(6)
	window.add_child(page)
	var bar: PanelContainer = UIKit.panel(UIKit.BLUE, UIKit.INK, 5)
	page.add_child(bar)
	bar.add_child(UIKit.label("WinyOS — Corporate Networking Department", 18, Color.WHITE))
	page.add_child(UIKit.label("Additional employees are permitted.", 13, UIKit.TEAL))
	var body: HBoxContainer = UIKit.hbox(14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	var menu: VBoxContainer = UIKit.vbox(6)
	menu.custom_minimum_size.x = 250
	body.add_child(menu)
	menu.add_child(UIKit.label("Your name badge:", 12))
	_name_entry = LineEdit.new()
	_name_entry.name = "PlayerName"
	_name_entry.max_length = NetProtocol.MAX_NAME
	_name_entry.text = Net.player_name
	menu.add_child(_name_entry)
	for row: Array in [["Host via Tailscale", "HostTailscale", open_host.bind("tailscale")],
			["Host via Cloudflare Quick Tunnel", "HostTunnel", open_host.bind("tunnel")],
			["Host LAN Session", "HostLan", open_host.bind("lan")],
			["Join Session", "Join", open_join],
			["Connection Diagnostics", "Diagnostics", open_diagnostics],
			["Back", "Back", back]]:
		# A browser cannot host, search a network or run diagnostics.
		if OS.has_feature("web") and not str(row[1]) in ["Join", "Back"]:
			continue
		var button: Button = UIKit.button(row[0], row[2], Vector2(250, 36), 13)
		button.name = row[1]
		menu.add_child(button)
	var frame: PanelContainer = UIKit.panel(UIKit.PAPER, UIKit.INK, 10)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(frame)
	var area: Array = UIKit.scroll_column(5)
	frame.add_child(area[0])
	_column = area[1]
	status = UIKit.label("", 12, UIKit.BAD, true)
	status.name = "Status"
	status.custom_minimum_size.x = 800
	page.add_child(status)
	Net.joined.connect(_on_joined)
	Net.join_failed.connect(_on_join_failed)
	Net.discovery.found.connect(_on_found)
	_show_intro()
	(menu.get_child(2) as Button).grab_focus.call_deferred()
	var error: Array = SceneManager.params.get("error", [])
	if error.size() == 2:
		show_error(str(error[0]), str(error[1]))
		SceneManager.params.erase("error")
	AudioManager.play_music("menu")
	AudioManager.set_tension(0.0)


func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
	Net.joined.disconnect(_on_joined)
	Net.join_failed.disconnect(_on_join_failed)
	Net.discovery.found.disconnect(_on_found)


func back() -> void:
	Net.leave()
	SceneManager.goto("res://scenes/menus/main_menu.tscn")


func show_error(headline: String, detail: String) -> void:
	status.text = "%s  %s" % [headline, detail]
	var box: Modal = Modal.new()
	box.setup(headline, detail, ["OK"], Color("#8c1d2c"))
	if overlay != null:
		overlay.queue_free()
	overlay = box
	add_child(box)
	box.chosen.connect(func(_i: int) -> void:
		box.queue_free()
		overlay = null)


func _line(text: String, color: Color = UIKit.INK, font: int = 12) -> Label:
	var label: Label = UIKit.label(text, font, color, true)
	label.custom_minimum_size.x = 510
	_column.add_child(label)
	return label


func _field(label: String, value: String, node_name: String, secret: bool = false) -> LineEdit:
	var row: HBoxContainer = UIKit.hbox(6)
	_column.add_child(row)
	var caption: Label = UIKit.label(label, 12)
	caption.custom_minimum_size.x = 150
	row.add_child(caption)
	var entry: LineEdit = LineEdit.new()
	entry.name = node_name
	entry.text = value
	entry.secret = secret
	entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(entry)
	return entry


func _action(text: String, node_name: String, action: Callable) -> Button:
	var button: Button = UIKit.button(text, action, Vector2(240, 32), 13)
	button.name = node_name
	button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_column.add_child(button)
	return button


func _clear(title: String) -> void:
	status.text = ""
	_found = null
	_tailscale_waiters.clear()
	UIKit.clear(_column)
	_line(title, UIKit.BLUE, 15)


func _show_intro() -> void:
	_clear("Before you begin")
	if OS.has_feature("web"):
		_line("The browser version can join a shift but not host one. Ask a colleague with the Windows version to Host via Cloudflare Quick Tunnel and send you the link and password.")
		return
	_line("Two to four employees can share one shift. The host's game decides everything, so choose whoever has the most reliable PC.")
	_line("LAN: everyone on the same network. Tailscale: friends on your tailnet, anywhere. Cloudflare Quick Tunnel: a temporary public link, password required. No router port forwarding is needed for either of the last two.")


# ---------------------------------------------------------------- hosting

func open_host(how: String) -> void:
	_clear("Host: %s" % Net.METHOD_NAMES[how])
	match how:
		"lan":
			var addresses: PackedStringArray = Net.local_addresses()
			_line("Colleagues on the same network can find you under Join Session, or type one of these addresses: %s" % (", ".join(addresses) if not addresses.is_empty() else "(no network found)"))
			var port: LineEdit = _field("Port", str(NetProtocol.DEFAULT_PORT), "Port")
			var secret: LineEdit = _field("Password (optional)", "", "Password", true)
			_line("Windows may ask to allow the game through the firewall the first time.", UIKit.TEAL, 11)
			_action("Create session", "Create", func() -> void: create("lan", port.text.to_int(), secret.text))
		"tailscale":
			var info: Label = _line("Checking Tailscale...", UIKit.TEAL)
			var port: LineEdit = _field("Port", str(NetProtocol.DEFAULT_PORT), "Port")
			var secret: LineEdit = _field("Password (optional)", "", "Password", true)
			var make: Button = _action("Create session", "Create", func() -> void: create("tailscale", port.text.to_int(), secret.text))
			make.disabled = true
			_action("Check again", "Recheck", func() -> void: open_host("tailscale"))
			_line("The game only reads Tailscale's status. It never changes your settings, sign-in or access rules.", UIKit.TEAL, 11)
			_check_tailscale(func(result: Dictionary) -> void:
				var addresses: Array = Array(Net.local_addresses()).filter(Net.is_tailscale_address)
				info.text = Tailscale.explain(result)
				if result["running"] or not addresses.is_empty():
					info.text += "\nYour Tailscale address: %s%s" % [
						", ".join(PackedStringArray(addresses if not addresses.is_empty() else result["ips"])),
						("\nMagicDNS name: " + str(result["name"])) if str(result["name"]) != "" else ""]
					make.disabled = false
				else:
					info.text += "\nYou can still play on one network with Host LAN Session.")
		"tunnel":
			var chosen: LineEdit
			var found: String = CloudflareTunnel.find_executable()
			if found.is_empty():
				_line("cloudflared was not found on this PC. The game will not download it. To install it yourself, run  winget install --id Cloudflare.cloudflared  and reopen the game, or paste the full path to cloudflared.exe below.", UIKit.BAD)
			else:
				_line("cloudflared found: " + found, UIKit.GOOD, 11)
			chosen = _field("cloudflared path", found, "Executable")
			var blocking: String = CloudflareTunnel.blocking_config()
			if not blocking.is_empty():
				_line("Quick Tunnels do not start while %s exists. Rename that file temporarily if the tunnel fails." % blocking, UIKit.BAD, 11)
			var port: LineEdit = _field("Local port", str(NetProtocol.DEFAULT_PORT), "Port")
			var secret: LineEdit = _field("Password (%d+ letters)" % NetProtocol.MIN_PUBLIC_PASSWORD, "", "Password", true)
			_line("The tunnel forwards only this game session. The link is temporary and public: the password is what keeps strangers out.", UIKit.TEAL, 11)
			_action("Create session", "Create", func() -> void: confirm_tunnel(chosen.text, port.text.to_int(), secret.text))


## A public tunnel only opens after the host says so.
func confirm_tunnel(executable: String, port: int, secret: String) -> void:
	var path: String = CloudflareTunnel.find_executable(executable.strip_edges())
	if path.is_empty():
		show_error("The networking department is experiencing networking.", "cloudflared was not found at that path. Install it, or choose Tailscale or LAN instead.")
		return
	if secret.length() < NetProtocol.MIN_PUBLIC_PASSWORD:
		show_error("Please invent a better secret.", "A tunnel session needs a password of at least %d characters." % NetProtocol.MIN_PUBLIC_PASSWORD)
		return
	var box: Modal = Modal.new()
	box.setup("Open a public tunnel?", "The game will run:\n%s\n\nIt creates a temporary trycloudflare.com address that reaches only this game session on port %d. It closes when you leave the session." % [path, port], ["Open tunnel", "Cancel"], Color("#8c1d2c"))
	overlay = box
	add_child(box)
	box.chosen.connect(func(index: int) -> void:
		box.queue_free()
		overlay = null
		if index == 0:
			create("tunnel", port, secret, path))


func create(how: String, port: int, secret: String, executable: String = "") -> void:
	var problem: String = Net.host(how, port, secret, _name_entry.text)
	if not problem.is_empty():
		show_error("The networking department is experiencing networking.", problem)
		return
	if how == "tunnel" and not Net.tunnel.start(executable, port):
		Net.leave()
		show_error("The networking department is experiencing networking.", "cloudflared could not be started.")
		return
	SceneManager.goto(Net.LOBBY_SCENE)


# ---------------------------------------------------------------- joining

func open_join() -> void:
	_clear("Join a session")
	var row: HBoxContainer = UIKit.hbox(6)
	_column.add_child(row)
	var caption: Label = UIKit.label("Connect using", 12)
	caption.custom_minimum_size.x = 150
	row.add_child(caption)
	_join_method = OptionButton.new()
	_join_method.name = "Method"
	for entry: Array in join_methods():
		_join_method.add_item(entry[1])
	row.add_child(_join_method)
	var last: Dictionary = Net.last_join
	_join_method.select(0)
	for i: int in join_methods().size():
		if str(join_methods()[i][0]) == str(last.get("method", "lan")):
			_join_method.select(i)
	_join_address = _field("Address or invite link", str(last.get("address", "")), "Address")
	_join_password = _field("Password", str(last.get("password", "")), "Password", true)
	if OS.has_feature("web"):
		_line("Paste the whole https link from the host. Browsers can only join through a tunnel.", UIKit.TEAL, 11)
	else:
		_line("LAN and Tailscale: the host's IP or MagicDNS name, with :port if it is not %d. Tunnel: paste the whole https link. You do not need cloudflared to join." % NetProtocol.DEFAULT_PORT, UIKit.TEAL, 11)
	_action("Connect", "Connect", connect_now)
	if not last.is_empty():
		_action("Reconnect to last session", "Reconnect", func() -> void:
			status.text = "Reconnecting..."
			var problem: String = Net.join(str(last["method"]), str(last["address"]), _join_password.text, _name_entry.text)
			if not problem.is_empty():
				show_error("Your connection has been upgraded to a rumour.", problem))
	_found = UIKit.vbox(3)
	if OS.has_feature("web"):
		_column.add_child(_found)
		return
	_action("Search the local network", "Search", func() -> void:
		_search_time = 3.0
		UIKit.clear(_found)
		status.text = "Searching the local network...")
	_column.add_child(_found)


static func join_methods() -> Array:
	return [METHODS[2]] if OS.has_feature("web") else METHODS


func connect_now() -> void:
	var how: String = join_methods()[_join_method.selected][0]
	var problem: String = Net.join(how, _join_address.text, _join_password.text, _name_entry.text)
	if not problem.is_empty():
		show_error("Please check the memo.", problem)
		return
	status.text = "Presenting your credentials..."


func _on_found(info: Dictionary) -> void:
	if _found == null:
		return
	var port: int = int(info["port"])
	var address: String = "%s:%d" % [info["address"], port]
	var key: String = "Found_" + address.validate_node_name()
	if _found.has_node(NodePath(key)):
		return
	var button: Button = UIKit.button("%s's session  %d/%d  %s%s" % [info["name"], int(info.get("players", 1)), int(info.get("max", 4)),
		address, "  (password)" if bool(info.get("password", false)) else ""], func() -> void:
		_join_method.select(0)
		_join_address.text = address, Vector2(500, 24), 11)
	button.name = key
	_found.add_child(button)


func _on_joined() -> void:
	status.text = "Welcome to the department."
	SceneManager.goto(Net.LOBBY_SCENE)


func _on_join_failed(headline: String, detail: String) -> void:
	show_error(headline, detail)


func _process(delta: float) -> void:
	if _search_time > 0.0:
		var before: float = _search_time
		_search_time -= delta
		if int(before) != int(_search_time) or before == 3.0:
			Net.discovery.search(Net.bind_ip == "127.0.0.1")
		if _search_time <= 0.0 and _found != null:
			status.text = "Nothing found. Ask the host for their address and type it in." if _found.get_child_count() == 0 else ""
			Net.discovery.stop()
	if _thread != null and not _thread.is_alive():
		_tailscale = _thread.wait_to_finish()
		_thread = null
		for waiter: Callable in _tailscale_waiters:
			if waiter.is_valid():
				waiter.call(_tailscale)
		_tailscale_waiters.clear()


## `tailscale status` can take a moment, so it runs off the main thread.
func _check_tailscale(then: Callable) -> void:
	_tailscale_waiters.append(then)
	if _thread == null:
		_thread = Thread.new()
		_thread.start(Tailscale.query)


# ---------------------------------------------------------------- diagnostics

func open_diagnostics() -> void:
	_clear("Connection Diagnostics")
	_line("Game version %s, network protocol %d. Versions %s can also play together (Compatibility Mode)." % [NetProtocol.game_version(), NetProtocol.PROTOCOL, " and ".join(Compat.OLDER)])
	var addresses: PackedStringArray = Net.local_addresses()
	_line("Network addresses: %s" % (", ".join(addresses) if not addresses.is_empty() else "none - this PC is not on a network"))
	_line("LAN and Tailscale port %d (UDP): %s" % [NetProtocol.DEFAULT_PORT, _probe_udp()])
	_line("Tunnel port %d (local TCP): %s" % [NetProtocol.DEFAULT_PORT, _probe_tcp()])
	var discovery: PacketPeerUDP = PacketPeerUDP.new()
	_line("LAN discovery port %d: %s" % [NetProtocol.DISCOVERY_PORT, "free" if discovery.bind(NetProtocol.DISCOVERY_PORT, Net.bind_ip) == OK else "busy (manual address still works)"])
	discovery.close()
	var cloudflared: String = CloudflareTunnel.find_executable()
	_line("cloudflared: %s" % (cloudflared if not cloudflared.is_empty() else "not installed (only needed to host a tunnel)"))
	if not CloudflareTunnel.blocking_config().is_empty():
		_line("A cloudflared config file will block Quick Tunnels: " + CloudflareTunnel.blocking_config(), UIKit.BAD)
	var line: Label = _line("Tailscale: checking...")
	_check_tailscale(func(result: Dictionary) -> void:
		line.text = "Tailscale: %s%s" % [Tailscale.explain(result), " Address: " + ", ".join(PackedStringArray(result["ips"])) if result["running"] else ""])
	_line("These checks look at this PC only. They cannot prove that another computer can reach you: the host's firewall must allow the game, and both PCs must be on the same network or tailnet.", UIKit.TEAL, 11)


func _probe_udp() -> String:
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	peer.set_bind_ip(Net.bind_ip)
	if peer.create_server(NetProtocol.DEFAULT_PORT, 1) != OK:
		return "busy - another program is using it, so pick a different port when hosting"
	peer.close()
	return "free"


func _probe_tcp() -> String:
	var server: TCPServer = TCPServer.new()
	if server.listen(NetProtocol.DEFAULT_PORT, "127.0.0.1") != OK:
		return "busy - another program is using it, so pick a different port when hosting"
	server.stop()
	return "free"
