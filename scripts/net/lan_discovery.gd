class_name LanDiscovery
extends Node
## Finds sessions on the local network with a small UDP question and answer.

signal found(info: Dictionary)

const QUESTION: String = "WINY?11"

var describe: Callable

var _server: PacketPeerUDP
var _client: PacketPeerUDP


## Host side. Fails quietly when another host on this PC already answers.
func advertise(info: Callable, bind_ip: String = "*") -> bool:
	describe = info
	_server = PacketPeerUDP.new()
	if _server.bind(NetProtocol.DISCOVERY_PORT, bind_ip) != OK:
		_server = null
		return false
	return true


func search(loopback_only: bool = false) -> void:
	if _client == null:
		_client = PacketPeerUDP.new()
		if _client.bind(0, "127.0.0.1" if loopback_only else "0.0.0.0") != OK:
			_client = null
			return
		_client.set_broadcast_enabled(true)
	var targets: Array[String] = ["127.0.0.1"]
	if not loopback_only:
		targets.append("255.255.255.255")
		for address: String in IP.get_local_addresses():
			var parts: PackedStringArray = address.split(".")
			if parts.size() == 4 and not address.begins_with("127.") and not address.begins_with("169.254."):
				targets.append("%s.%s.%s.255" % [parts[0], parts[1], parts[2]])
	for target: String in targets:
		_client.set_dest_address(target, NetProtocol.DISCOVERY_PORT)
		_client.put_packet(QUESTION.to_utf8_buffer())


func stop() -> void:
	if _server != null:
		_server.close()
		_server = null
	if _client != null:
		_client.close()
		_client = null


func _process(_delta: float) -> void:
	if _server != null:
		var budget: int = 16
		while _server.get_available_packet_count() > 0 and budget > 0:
			budget -= 1
			var packet: PackedByteArray = _server.get_packet()
			if packet.get_string_from_utf8() == QUESTION:
				_server.set_dest_address(_server.get_packet_ip(), _server.get_packet_port())
				_server.put_packet(JSON.stringify(describe.call()).to_utf8_buffer())
	if _client != null:
		while _client.get_available_packet_count() > 0:
			var reply: PackedByteArray = _client.get_packet()
			var parser: JSON = JSON.new()
			if reply.size() > 600 or parser.parse(reply.get_string_from_utf8()) != OK or not (parser.data is Dictionary):
				continue
			var info: Dictionary = parser.data
			if not info.has("port") or not info.has("name"):
				continue
			info["address"] = _client.get_packet_ip()
			info["name"] = NetProtocol.clean_text(str(info["name"]), NetProtocol.MAX_NAME)
			found.emit(info)
