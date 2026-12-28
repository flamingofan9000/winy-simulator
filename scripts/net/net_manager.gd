extends Node
## Sessions, both transports, sign-in, the lobby and message routing. One code
## path serves ENet and WebSocket; only the peer object differs. The host decides
## everything; clients send small validated requests.

signal roster_changed
signal chat_received(entry: Dictionary)
signal joined
signal join_failed(headline: String, detail: String)
signal left(headline: String, detail: String)
signal message(kind: String, data: Dictionary)
signal invite_changed

const LOBBY_SCENE: String = "res://scenes/menus/lobby.tscn"
const MENU_SCENE: String = "res://scenes/menus/multiplayer_menu.tscn"
const SCREENS: Dictionary = {
	"lobby": LOBBY_SCENE,
	"office": "res://scenes/office/coop_office.tscn",
	"day16": "res://scenes/headquarters/coop_day16.tscn",
	"ending": "res://scenes/endings/ending_screen.tscn",
}
const METHOD_NAMES: Dictionary = {"lan": "LAN", "tailscale": "Tailscale", "tunnel": "Cloudflare Quick Tunnel"}
const CONNECT_TIMEOUT: Dictionary = {"lan": 10.0, "tailscale": 12.0, "tunnel": 25.0}
const SILENCE_LIMIT: float = 12.0

var active: bool = false
var is_host: bool = false
## Client: signed in. Host: always true while active.
var online: bool = false
var method: String = "lan"
var my_id: int = 1
var port: int = NetProtocol.DEFAULT_PORT
var player_name: String = "Employee"
## Cosmetic choice; see Cosmetics.
var my_choice: Dictionary = {}
var players: Dictionary = {}
var lobby: Dictionary = default_lobby()
var screen: String = "lobby"
var chat_log: Array[Dictionary] = []
var chat_muted: bool = false
## What WinyOS shows about the shared session.
var board: Array = []
var team_log: Array = []
var wallet: Dictionary = {}
var messages: Array = []
var help_requests: Dictionary = {}
var file_requests: Dictionary = {}
var store_requests: Dictionary = {}
var invite: String = ""
## Address the ENet server listens on; tests use loopback so no firewall prompt appears.
var bind_ip: String = "*"
var last_join: Dictionary = {}
var suffix: String = ""
var data_folder: String = "user://multiplayer"
## Host only: the authoritative game.
var game: CoopHost
var tunnel: CloudflareTunnel
var discovery: LanDiscovery
var limiter: RateLimiter = RateLimiter.new()

var _password: String = ""
var _token: String = ""
var _seats: Dictionary = {}
var _pending: Dictionary = {}
var _nonces: Dictionary = {}
## Client: the host's real version. Host: which older version it offers next, and
## what each caller still signing in was offered. See Compat.
var host_version: String = ""
var _probe: int = 0
var _probed: Dictionary = {}
var _banned: Dictionary = {}
var _failures: Array[int] = []
var _deadline: float = 0.0
var _ping_timer: float = 0.0
var _last_heard: Dictionary = {}
var _goto_serial: int = 0


static func default_lobby() -> Dictionary:
	return {"mode": "campaign", "difficulty": 1, "slot": 1, "new_campaign": true,
		"modifiers": {}, "match_minutes": 3, "sync_rate": 20}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--netprofile="):
			suffix = "_" + argument.trim_prefix("--netprofile=").validate_filename()
	if "--testmode" in OS.get_cmdline_user_args():
		data_folder = "user://test_multiplayer" + suffix
		bind_ip = "127.0.0.1"
	DirAccess.make_dir_recursive_absolute(data_folder)
	add_child(AdminHotkey.new())
	tunnel = CloudflareTunnel.new()
	tunnel.use_folder(data_folder)
	add_child(tunnel)
	tunnel.url_ready.connect(_on_tunnel_url)
	tunnel.failed.connect(_on_tunnel_failed)
	discovery = LanDiscovery.new()
	add_child(discovery)
	_load_identity()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)
	var api: SceneMultiplayer = multiplayer as SceneMultiplayer
	api.peer_authenticating.connect(_on_authenticating)
	api.peer_authentication_failed.connect(_on_auth_timeout)


# ---------------------------------------------------------------- identity

func _identity_path() -> String:
	return "user://winy_net%s%s.json" % ["_test" if "--testmode" in OS.get_cmdline_user_args() else "", suffix]


func _load_identity() -> void:
	var parser: JSON = JSON.new()
	var path: String = _identity_path()
	if FileAccess.file_exists(path) and parser.parse(FileAccess.get_file_as_string(path)) == OK and parser.data is Dictionary:
		var stored: Dictionary = parser.data
		_token = str(stored.get("token", ""))
		player_name = NetProtocol.clean_text(str(stored.get("name", "Employee")), NetProtocol.MAX_NAME)
		if stored.get("choice") is Dictionary:
			my_choice = stored["choice"]
		if stored.get("last_join") is Dictionary:
			last_join = stored["last_join"]
	if _token.length() < 32:
		_token = Crypto.new().generate_random_bytes(16).hex_encode()
		save_identity()
	my_choice = Cosmetics.clean(my_choice)


func save_identity() -> void:
	var stored_join: Dictionary = last_join.duplicate()
	stored_join.erase("password")
	var file: FileAccess = FileAccess.open(_identity_path(), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify({"token": _token, "name": player_name, "choice": my_choice, "last_join": stored_join}))


func seat_of(id: int) -> String:
	return str(_seats.get(id, ""))


func my_seat() -> String:
	return _token.sha256_text()


# ---------------------------------------------------------------- host and join

## Returns "" on success, otherwise what went wrong and what to do about it.
func host(how: String, port_number: int, secret: String, name: String) -> String:
	leave()
	if how == "tunnel" and secret.length() < NetProtocol.MIN_PUBLIC_PASSWORD:
		return "A tunnel address is reachable by anyone, so it needs a password of at least %d characters." % NetProtocol.MIN_PUBLIC_PASSWORD
	if port_number < 1024 or port_number > 65535:
		return "Choose a port between 1024 and 65535."
	var peer: MultiplayerPeer
	var error: Error
	if how == "tunnel":
		var socket: WebSocketMultiplayerPeer = _websocket()
		# Loopback only: the sole way in from outside is the tunnel itself.
		error = socket.create_server(port_number, "127.0.0.1")
		peer = socket
	else:
		var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		enet.set_bind_ip(bind_ip)
		# Spare slots so a fifth caller can be told why, not just time out.
		error = enet.create_server(port_number, NetProtocol.MAX_PLAYERS + 2)
		peer = enet
	if error != OK:
		return "Port %d is not available (%s). Another copy of the game or another program may be using it. Try a different port." % [port_number, error_string(error)]
	active = true
	is_host = true
	online = true
	method = how
	my_id = 1
	port = port_number
	_password = secret
	player_name = _name_or_default(name)
	_arm_auth()
	multiplayer.multiplayer_peer = peer
	_seats[1] = my_seat()
	players[1] = {"name": player_name, "base": player_name, "version": NetProtocol.game_version(),
		"choice": my_choice, "ready": false, "ping": 0, "status": ""}
	game = CoopHost.new()
	game.name = "Game"
	add_child(game)
	if how == "lan":
		discovery.advertise(_advert, bind_ip)
	game.send_lobby_wallet(1)
	invite = _default_invite()
	save_identity()
	roster_changed.emit()
	return ""


func join(how: String, address: String, secret: String, name: String) -> String:
	leave()
	var peer: MultiplayerPeer
	var error: Error
	if how == "tunnel":
		var url: String = websocket_url(address)
		if url.is_empty():
			return "That is not a tunnel address. Paste the whole https://....trycloudflare.com link the host copied."
		var socket: WebSocketMultiplayerPeer = _websocket()
		error = socket.create_client(url, TLSOptions.client() if url.begins_with("wss://") else null)
		peer = socket
	else:
		var target: Array = split_address(address)
		if target.is_empty():
			return "Enter the host's address, for example 192.168.1.20 or 100.64.0.5:%d." % NetProtocol.DEFAULT_PORT
		var ip: String = str(target[0])
		if not ip.is_valid_ip_address():
			ip = IP.resolve_hostname(ip, IP.TYPE_IPV4)
			if ip.is_empty():
				return "The name '%s' could not be found. %s" % [target[0],
					"Check that Tailscale is connected and MagicDNS is on, or use the 100.x address." if how == "tailscale" else "Use the host's IP address instead."]
		var enet: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
		error = enet.create_client(ip, int(target[1]))
		peer = enet
	if error != OK:
		return "The connection could not be started (%s). Check the address." % error_string(error)
	active = true
	is_host = false
	online = false
	method = how
	_password = secret
	host_version = ""
	player_name = _name_or_default(name)
	last_join = {"method": how, "address": address, "password": secret, "name": player_name}
	_deadline = float(CONNECT_TIMEOUT[how])
	_arm_auth()
	multiplayer.multiplayer_peer = peer
	save_identity()
	return ""


func reconnect() -> String:
	if last_join.is_empty():
		return "There is no earlier session to return to."
	return join(str(last_join["method"]), str(last_join["address"]), str(last_join.get("password", "")), str(last_join.get("name", player_name)))


func leave() -> void:
	tunnel.stop()
	discovery.stop()
	if game != null:
		game.shutdown()
		game.queue_free()
		game = null
	var was_active: bool = active
	active = false
	is_host = false
	online = false
	if was_active:
		var api: SceneMultiplayer = multiplayer as SceneMultiplayer
		api.auth_callback = Callable()
		if multiplayer.multiplayer_peer != null:
			multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	my_id = 1
	players.clear()
	_seats.clear()
	_pending.clear()
	_nonces.clear()
	_probed.clear()
	_probe = 0
	host_version = ""
	_banned.clear()
	_failures.clear()
	_last_heard.clear()
	limiter = RateLimiter.new()
	lobby = default_lobby()
	screen = "lobby"
	chat_log.clear()
	chat_muted = false
	board = []
	team_log = []
	wallet = {}
	messages = []
	help_requests = {}
	file_requests = {}
	store_requests = {}
	invite = ""
	_goto_serial += 1
	GameManager.end_coop()


func _websocket() -> WebSocketMultiplayerPeer:
	var socket: WebSocketMultiplayerPeer = WebSocketMultiplayerPeer.new()
	socket.inbound_buffer_size = 1 << 19
	socket.outbound_buffer_size = 1 << 19
	socket.handshake_timeout = 8.0
	return socket


static func _name_or_default(name: String) -> String:
	var cleaned: String = NetProtocol.clean_text(name, NetProtocol.MAX_NAME)
	return cleaned if not cleaned.is_empty() else "Employee"


## "host", "host:port" or "[v6]:port" -> [host, port], or [] when unusable.
static func split_address(address: String) -> Array:
	var text: String = address.strip_edges()
	var number: int = NetProtocol.DEFAULT_PORT
	if text.begins_with("["):
		var close: int = text.find("]")
		if close < 0:
			return []
		var rest: String = text.substr(close + 1)
		if rest.begins_with(":") and rest.substr(1).is_valid_int():
			number = rest.substr(1).to_int()
		text = text.substr(1, close - 1)
	elif text.count(":") == 1:
		var tail: String = text.get_slice(":", 1)
		if not tail.is_valid_int():
			return []
		number = tail.to_int()
		text = text.get_slice(":", 0)
	if text.is_empty() or text.contains(" ") or text.contains("/") or number < 1 or number > 65535:
		return []
	return [text, number]


## Accepts the https link from an invite, a bare trycloudflare name, or a local ws:// address.
static func websocket_url(address: String) -> String:
	var text: String = address.strip_edges()
	if text.is_empty() or text.contains(" "):
		return ""
	if text.begins_with("https://"):
		return "wss://" + text.trim_prefix("https://").trim_suffix("/")
	if text.begins_with("wss://"):
		return text
	if text.begins_with("ws://"):
		# Unencrypted sockets are only for this computer.
		return text if text.begins_with("ws://127.0.0.1") or text.begins_with("ws://localhost") else ""
	if text.trim_suffix("/").ends_with(".trycloudflare.com"):
		return "wss://" + text.trim_suffix("/")
	return ""


func local_addresses() -> PackedStringArray:
	var out: PackedStringArray = []
	for address: String in IP.get_local_addresses():
		if address.count(".") == 3 and not address.begins_with("127.") and not address.begins_with("169.254."):
			out.append(address)
	return out


static func is_tailscale_address(address: String) -> bool:
	var parts: PackedStringArray = address.split(".")
	return parts.size() == 4 and parts[0] == "100" and parts[1].to_int() >= 64 and parts[1].to_int() <= 127


func _default_invite() -> String:
	if method == "tunnel":
		return ""
	var addresses: PackedStringArray = local_addresses()
	var chosen: String = ""
	for address: String in addresses:
		if is_tailscale_address(address) == (method == "tailscale"):
			chosen = address
			break
	if chosen.is_empty():
		return ""
	return chosen if port == NetProtocol.DEFAULT_PORT else "%s:%d" % [chosen, port]


func set_invite(address: String) -> void:
	invite = address
	invite_changed.emit()
	if is_host:
		_broadcast_roster()


func _on_tunnel_url(url: String) -> void:
	set_invite(url)
	host_notice("The tunnel is open. Copy the invite and send it to your colleagues.")


func _on_tunnel_failed(detail: String) -> void:
	set_invite("")
	host_notice("The networking department is experiencing networking. " + detail)


func _advert() -> Dictionary:
	return {"name": player_name, "port": port, "players": players.size(), "max": NetProtocol.MAX_PLAYERS,
		"version": NetProtocol.game_version(), "mode": lobby["mode"], "password": not _password.is_empty()}


# ---------------------------------------------------------------- sign-in

func _arm_auth() -> void:
	var api: SceneMultiplayer = multiplayer as SceneMultiplayer
	api.server_relay = false
	api.allow_object_decoding = false
	api.auth_timeout = 8.0
	api.auth_callback = _on_auth_data


func _auth_send(id: int, body: Dictionary) -> void:
	(multiplayer as SceneMultiplayer).send_auth(id, JSON.stringify(body).to_utf8_buffer())


func _on_authenticating(id: int) -> void:
	if not is_host:
		return
	var nonce: String = Crypto.new().generate_random_bytes(16).hex_encode()
	_nonces[id] = nonce
	# Older copies only answer to their own number, so "version" is the one on
	# offer and "real" is ours, which newer copies read instead.
	_probed[id] = Compat.OLDER[_probe]
	_auth_send(id, {"t": "challenge", "nonce": nonce, "protocol": NetProtocol.PROTOCOL, "version": _probed[id],
		"real": NetProtocol.game_version()})


func _on_auth_data(id: int, bytes: PackedByteArray) -> void:
	var body: Dictionary = {}
	if bytes.size() <= NetProtocol.MAX_AUTH_BYTES:
		var parser: JSON = JSON.new()
		if parser.parse(bytes.get_string_from_utf8()) == OK and parser.data is Dictionary:
			body = parser.data
	if is_host:
		_host_check(id, body)
	else:
		_client_reply(id, body)


func _host_check(id: int, body: Dictionary) -> void:
	if not _nonces.has(id):
		return
	var nonce: String = _nonces[id]
	_nonces.erase(id)
	var offered: String = str(_probed.get(id, ""))
	_probed.erase(id)
	var token: String = str(body.get("token", ""))
	if str(body.get("t", "")) != "hello" or token.length() < 32 or token.length() > 64:
		_refuse(id, "malformed")
		return
	var claimed: String = str(body.get("version", ""))
	if int(body.get("protocol", 0)) != NetProtocol.PROTOCOL or (claimed != NetProtocol.game_version() and claimed != offered):
		_refuse(id, "version")
		return
	# Copies too old to send "real" are exactly what they claim to be.
	var version: String = NetProtocol.clean_text(str(body.get("real", claimed)), 16)
	var seat: String = token.sha256_text()
	if _banned.has(seat):
		_refuse(id, "banned")
		return
	var now: int = Time.get_ticks_msec()
	_failures = _failures.filter(func(at: int) -> bool: return now - at < 60000)
	if _failures.size() >= 8:
		_refuse(id, "throttled")
		return
	if not _password.is_empty() and str(body.get("proof", "")) != NetProtocol.proof(_password, nonce):
		_failures.append(now)
		_refuse(id, "password")
		return
	# Coming back while the old connection is still lingering: the new one wins.
	for other: int in _seats.keys():
		if other != 1 and str(_seats[other]) == seat:
			_drop(other)
	if seat == my_seat() or players.size() + _pending.size() >= NetProtocol.MAX_PLAYERS:
		_refuse(id, "full")
		return
	var choice: Variant = body.get("choice")
	_pending[id] = {"seat": seat, "version": version, "name": _unique_name(_name_or_default(str(body.get("name", "")))),
		"choice": Cosmetics.clean(choice as Dictionary if choice is Dictionary else {})}
	_auth_send(id, {"t": "welcome"})
	(multiplayer as SceneMultiplayer).complete_auth(id)


func _unique_name(name: String) -> String:
	var taken: Array = []
	for info: Dictionary in players.values():
		taken.append(info.get("base", info["name"]))
	var candidate: String = name
	var number: int = 2
	while taken.has(candidate):
		candidate = "%s %d" % [name.left(NetProtocol.MAX_NAME - 2), number]
		number += 1
	return candidate


func _refuse(id: int, code: String) -> void:
	_auth_send(id, {"t": "reject", "code": code})
	get_tree().create_timer(0.5).timeout.connect(func() -> void:
		var api: SceneMultiplayer = multiplayer as SceneMultiplayer
		if is_host and api.get_authenticating_peers().has(id):
			api.disconnect_peer(id))


func _client_reply(id: int, body: Dictionary) -> void:
	match str(body.get("t", "")):
		"challenge":
			# An older host is met on its own terms; a newer one has to offer ours.
			var offered: String = str(body.get("version", ""))
			var real: String = str(body.get("real", offered))
			var mine: String = NetProtocol.game_version()
			if int(body.get("protocol", 0)) != NetProtocol.PROTOCOL or not (Compat.can_talk(real) or offered == mine):
				_fail_join.call_deferred("version")
				return
			host_version = real
			_auth_send(id, {"t": "hello", "protocol": NetProtocol.PROTOCOL,
				"version": real if Compat.can_talk(real) else mine, "real": mine,
				"proof": NetProtocol.proof(_password, str(body.get("nonce", ""))), "name": player_name,
				"token": _token, "choice": my_choice})
		"welcome":
			(multiplayer as SceneMultiplayer).complete_auth(id)
		"reject":
			_fail_join.call_deferred(str(body.get("code", "malformed")))


func _fail_join(code: String) -> void:
	if not active or is_host:
		return
	var text: Array = NetProtocol.REJECTIONS.get(code, NetProtocol.REJECTIONS["malformed"])
	leave()
	join_failed.emit(str(text[0]), str(text[1]))


func _on_auth_timeout(id: int) -> void:
	# Left without answering: probably a copy that wants a different number.
	if is_host and _probed.has(id):
		_probed.erase(id)
		_probe = (_probe + 1) % Compat.OLDER.size()
		host_notice("Someone left during sign-in. If a colleague is on an older version, ask them to press Join again.")
	_nonces.erase(id)
	_pending.erase(id)


func _connection_help() -> String:
	match method:
		"tunnel":
			return "No answer through the tunnel. Tunnel links are temporary: ask the host for the current one and check both internet connections."
		"tailscale":
			return "No answer. Check that both PCs show Connected in Tailscale, the host is in the lobby, the address and port match, and Windows Firewall allows the game on the host."
	return "No answer. Check the address and port, that the host is in the lobby on the same network, and that Windows Firewall on the host allows the game."


func _on_connection_failed() -> void:
	if active and not is_host:
		var help: String = _connection_help()
		leave()
		join_failed.emit("Your colleague has become unavailable for comment.", help)


func _on_connected() -> void:
	online = true
	my_id = multiplayer.get_unique_id()
	_last_heard[1] = Time.get_ticks_msec()
	_tune_peer(1)
	joined.emit()


func _on_server_lost() -> void:
	if not active or is_host:
		return
	_abandon("Your connection has been upgraded to a rumour.", "The host closed the session or the connection dropped. You can reconnect from the Join screen.")


func _tune_peer(id: int) -> void:
	var enet: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null and enet.get_peer(id) != null:
		enet.get_peer(id).set_timeout(32, 5000, 12000)


func _on_peer_connected(id: int) -> void:
	if not is_host or not _pending.has(id):
		return
	var info: Dictionary = _pending[id]
	_pending.erase(id)
	_tune_peer(id)
	_seats[id] = info["seat"]
	_last_heard[id] = Time.get_ticks_msec()
	players[id] = {"name": info["name"], "base": info["name"], "version": info["version"],
		"choice": info["choice"], "ready": false, "ping": 0, "status": ""}
	Compat.tag(players)
	to(id, "welcome", {"id": id})
	_broadcast_roster()
	for entry: Dictionary in chat_log.slice(-12):
		to(id, "chat", entry)
	host_notice("%s has clocked in." % players[id]["name"])
	if not Compat.note().is_empty():
		host_notice(Compat.note())
	game.player_joined(id)
	# A feature may just have been switched off for everyone.
	game.publish()


func _on_peer_disconnected(id: int) -> void:
	if is_host:
		_drop(id)


## Forgets a player and hands their unfinished work back to the game.
func _drop(id: int) -> void:
	if id == 1 or not players.has(id):
		return
	var name: String = str(players[id]["name"])
	players.erase(id)
	var seat: String = seat_of(id)
	_seats.erase(id)
	_last_heard.erase(id)
	limiter.forget(id)
	var api: SceneMultiplayer = multiplayer as SceneMultiplayer
	if multiplayer.get_peers().has(id):
		api.disconnect_peer(id)
	if game != null:
		game.player_left(id, seat)
	Compat.tag(players)
	_broadcast_roster()
	if game != null:
		game.publish()
	host_notice("%s has become unavailable for comment." % name)


func kick(id: int) -> void:
	if not is_host or id == 1 or not players.has(id):
		return
	_banned[seat_of(id)] = true
	to(id, "kicked", {})
	get_tree().create_timer(0.4).timeout.connect(func() -> void: _drop(id))


# ---------------------------------------------------------------- messages

## Client or host: ask the host to do something.
func send(kind: String, data: Dictionary = {}) -> void:
	if not active:
		return
	if is_host:
		if NetProtocol.valid_request(kind, data):
			_dispatch.call_deferred(1, kind, data.duplicate(true))
		else:
			push_warning("Bad local request: %s %s" % [kind, str(data)])
	elif online:
		_c2s.rpc_id(1, kind, data)


## Host: tell one player something.
func to(id: int, kind: String, data: Dictionary = {}) -> void:
	if not is_host or not players.has(id):
		return
	if id == 1:
		_deliver.call_deferred(kind, data.duplicate(true))
	elif multiplayer.get_peers().has(id):
		_s2c.rpc_id(id, kind, data)


func broadcast(kind: String, data: Dictionary = {}, except: int = 0) -> void:
	for id: int in players.keys():
		if id != except:
			to(id, kind, data)


func send_pose(pose: PackedFloat32Array) -> void:
	if active and online and not is_host:
		_c2s_fast.rpc_id(1, pose)


func send_snapshot(snapshot: Dictionary) -> void:
	if not is_host:
		return
	for id: int in players.keys():
		if id != 1 and multiplayer.get_peers().has(id):
			_s2c_fast.rpc_id(id, snapshot)


@rpc("any_peer", "call_remote", "reliable")
func _c2s(kind: Variant, data: Variant) -> void:
	if not is_host:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if not players.has(sender):
		return
	_last_heard[sender] = Time.get_ticks_msec()
	if not NetProtocol.valid_request(kind, data):
		limiter.strike(sender)
	elif kind == "pong" or limiter.allow(sender, RateLimiter.category(kind)):
		_dispatch(sender, kind, data)
	if limiter.abusive(sender):
		host_notice("A connection was closed for sending too much nonsense.")
		kick(sender)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _c2s_fast(pose: Variant) -> void:
	if not is_host:
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if not players.has(sender) or not (pose is PackedFloat32Array) or (pose as PackedFloat32Array).size() != 5:
		return
	_last_heard[sender] = Time.get_ticks_msec()
	for value: float in (pose as PackedFloat32Array):
		if not is_finite(value):
			limiter.strike(sender)
			return
	if limiter.allow(sender, "move"):
		game.handle_pose(sender, pose)


@rpc("authority", "call_remote", "reliable")
func _s2c(kind: Variant, data: Variant) -> void:
	if kind is String and data is Dictionary:
		_last_heard[1] = Time.get_ticks_msec()
		_deliver(kind, data)


@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _s2c_fast(snapshot: Variant) -> void:
	if snapshot is Dictionary:
		_last_heard[1] = Time.get_ticks_msec()
		message.emit("snap", snapshot)


func _dispatch(sender: int, kind: String, data: Dictionary) -> void:
	if not is_host or not players.has(sender):
		return
	match kind:
		"pong":
			players[sender]["ping"] = clampi(Time.get_ticks_msec() - int(data["t"]), 0, 9999)
		"lobby.ready":
			players[sender]["ready"] = bool(data["ready"])
			_broadcast_roster()
		"lobby.look":
			players[sender]["choice"] = Cosmetics.clean(data["look"], game.owned_cosmetics(sender))
			_broadcast_roster()
		"chat":
			_host_chat(sender, str(data["text"]))
		_:
			game.handle(sender, kind, data)


func _deliver(kind: String, data: Dictionary) -> void:
	match kind:
		"welcome":
			my_id = int(data["id"])
		"roster":
			if not is_host:
				players.clear()
				for key: Variant in data["players"]:
					players[int(key)] = data["players"][key]
				# Older hosts send no versions and mark nobody.
				if players.has(1) and not (players[1] as Dictionary).has("version"):
					players[1]["version"] = host_version
				Compat.tag(players)
				lobby = data["lobby"]
				invite = str(data["invite"])
				chat_muted = bool(data["muted"])
			roster_changed.emit()
		"chat":
			if not is_host:
				chat_log.append(data)
				while chat_log.size() > 60:
					chat_log.pop_front()
			chat_received.emit(data)
		"ping":
			send("pong", {"t": int(data["t"])})
			return
		"goto":
			help_requests.clear()
			file_requests.clear()
			_goto(str(data["screen"]), data["params"])
		"board":
			board = data["entries"]
		"log":
			team_log = data["entries"]
		"wallet":
			wallet = data
		"msg":
			messages.append(data)
			while messages.size() > 60:
				messages.pop_front()
		"help.open":
			help_requests[int(data["owner"])] = data
		"help.closed":
			help_requests.erase(int(data["owner"]))
		"file.requested":
			file_requests[int(data["owner"])] = data
		"store.request":
			store_requests[int(data["request"])] = data
		"shared":
			if not is_host:
				GameManager.apply_coop_replica(data)
		"kicked":
			var text: Array = NetProtocol.REJECTIONS["banned"]
			_abandon(str(text[0]), str(text[1]))
			return
	message.emit(kind, data)


func _broadcast_roster() -> void:
	broadcast("roster", {"players": players, "lobby": lobby, "invite": invite, "muted": chat_muted})


func update_lobby(changes: Dictionary) -> void:
	if not is_host:
		return
	lobby.merge(changes, true)
	_broadcast_roster()


func refresh_roster() -> void:
	if is_host:
		_broadcast_roster()


# ---------------------------------------------------------------- chat

func _host_chat(sender: int, raw: String) -> void:
	var text: String = NetProtocol.clean_text(raw)
	if text.is_empty() or chat_muted:
		return
	var repeats: int = 0
	for entry: Dictionary in chat_log.slice(-4):
		if int(entry["from"]) == sender and str(entry["text"]) == text:
			repeats += 1
	if repeats >= 2:
		return
	_post({"from": sender, "name": players[sender]["name"], "text": text})


func host_notice(text: String) -> void:
	if is_host:
		_post({"from": 0, "name": "Management", "text": text})


func _post(entry: Dictionary) -> void:
	chat_log.append(entry)
	while chat_log.size() > 60:
		chat_log.pop_front()
	broadcast("chat", entry)


# ---------------------------------------------------------------- scenes

## Host: move everyone to a screen.
func go(screen_name: String, params: Dictionary = {}) -> void:
	if not is_host:
		return
	screen = screen_name
	broadcast("goto", {"screen": screen_name, "params": params})


func _goto(screen_name: String, params: Dictionary) -> void:
	if not SCREENS.has(screen_name):
		return
	screen = screen_name
	_goto_serial += 1
	var serial: int = _goto_serial
	while SceneManager.busy:
		await SceneManager.scene_changed
	# A newer instruction may have arrived while the last fade finished.
	if serial == _goto_serial and active:
		SceneManager.goto(SCREENS[screen_name], params.duplicate(true))


## A client lost its session: go back to the networking screen and say why.
func _abandon(headline: String, detail: String) -> void:
	leave()
	left.emit(headline, detail)
	while SceneManager.busy:
		await SceneManager.scene_changed
	SceneManager.goto(MENU_SCENE, {"error": [headline, detail]})


# ---------------------------------------------------------------- heartbeat

func _process(delta: float) -> void:
	if not active:
		return
	var now: int = Time.get_ticks_msec()
	if is_host:
		_ping_timer -= delta
		if _ping_timer <= 0.0:
			_ping_timer = 1.0
			for id: int in players.keys():
				if id == 1:
					continue
				if now - int(_last_heard.get(id, now)) > SILENCE_LIMIT * 1000.0:
					_drop(id)
				else:
					to(id, "ping", {"t": now})
			if players.size() > 1:
				_broadcast_roster()
	elif not online:
		_deadline -= delta
		if _deadline <= 0.0:
			var help: String = _connection_help()
			leave()
			join_failed.emit("The connection request is still in a meeting.", help)
	elif now - int(_last_heard.get(1, now)) > SILENCE_LIMIT * 1000.0:
		_abandon("Your colleague has become unavailable for comment.", "Nothing has arrived from the host for %d seconds." % int(SILENCE_LIMIT))
