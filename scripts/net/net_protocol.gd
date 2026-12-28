class_name NetProtocol
extends RefCounted
## Wire rules shared by both transports: versions, limits, message shapes and
## how a visitor is described to a client without giving the answer away.

const PROTOCOL: int = 13
const MAX_PLAYERS: int = 4
const DEFAULT_PORT: int = 24843
const DISCOVERY_PORT: int = 24844
const MAX_NAME: int = 16
const MAX_TEXT: int = 160
const MAX_MESSAGE_BYTES: int = 4096
const MAX_AUTH_BYTES: int = 2048
const MIN_PUBLIC_PASSWORD: int = 6

## Every request a client may send: kind -> {field: type code}. Nothing else is accepted.
## s string, i int, b bool, d dictionary.
const REQUESTS: Dictionary = {
	"pong": {"t": "i"},
	"lobby.ready": {"ready": "b"},
	"lobby.look": {"look": "d"},
	"chat": {"text": "s"},
	"scene.ready": {"screen": "s"},
	"desk.check": {"uid": "s", "method": "s"},
	"desk.asked": {"uid": "s", "question": "s"},
	"desk.stamp": {"uid": "s", "stamp": "s"},
	"desk.next": {},
	"hunt.ready": {},
	"hunt.input": {"x": "i", "z": "i", "yaw": "i", "torch": "b"},
	"desk.choice": {"index": "i"},
	"desk.transfer": {"uid": "s", "to": "i"},
	"desk.restore": {"id": "s"},
	"desk.break": {"on": "b"},
	"lift.go": {"floor": "s"},
	"hq.buy": {"id": "s"},
	"help.request": {"uid": "s"},
	"help.suggest": {"owner": "i", "stamp": "s"},
	"help.close": {},
	"file.request": {"uid": "s"},
	"file.send": {"owner": "i"},
	"board.add": {"kind": "s", "text": "s"},
	"board.remove": {"id": "i"},
	"msg.send": {"to": "i", "text": "s"},
	"store.buy": {"id": "s"},
	"store.approve": {"request": "i", "allow": "b"},
	"cosmetic.buy": {"id": "s"},
	"discovery": {"id": "s"},
	"flag": {"name": "s"},
	"report.ready": {},
	"incident.ready": {},
	"incident.deny": {},
	"incident.record": {"index": "i", "name": "s"},
	"incident.vote": {"index": "i"},
	"boss.attack": {},
	"boss.door": {"id": "s"},
	"boss.term": {"id": "s", "holding": "b"},
	"boss.revive": {"peer": "i", "holding": "b"},
	"boss.desk": {},
	"boss.finale_done": {"checked": "b"},
}

const TYPE_CODES: Dictionary = {"s": TYPE_STRING, "i": TYPE_INT, "b": TYPE_BOOL, "d": TYPE_DICTIONARY}

## Join refusals: code -> [corporate headline, useful explanation].
const REJECTIONS: Dictionary = {
	"version": ["IDENTITY VERIFICATION FAILED.", "The host is running a different version of Winy Simulator. If the host's is newer, press Join again; if not, both players need the same build."],
	"password": ["Unauthorized Riny connection rejected.", "The session password is wrong."],
	"full": ["All desks are occupied.", "This session already has four employees."],
	"banned": ["You have been let go.", "The host removed you from this session."],
	"throttled": ["Please take a number.", "Too many failed sign-in attempts. Wait a minute, then try again."],
	"malformed": ["IDENTITY VERIFICATION FAILED.", "The host could not read the sign-in request."],
}


static func game_version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "1.1.1"))


static func valid_request(kind: Variant, data: Variant) -> bool:
	if not (kind is String) or not REQUESTS.has(kind) or not (data is Dictionary):
		return false
	var shape: Dictionary = REQUESTS[kind]
	var body: Dictionary = data
	if body.size() != shape.size() or var_to_bytes(body).size() > MAX_MESSAGE_BYTES:
		return false
	for field: String in shape:
		if not body.has(field) or typeof(body[field]) != TYPE_CODES[shape[field]]:
			return false
		if body[field] is String and (body[field] as String).length() > 400:
			return false
	return true


## Strips control characters and clamps length; "" when nothing printable remains.
static func clean_text(value: String, limit: int = MAX_TEXT) -> String:
	var out: String = ""
	for i: int in value.length():
		var code: int = value.unicode_at(i)
		if code >= 32 and code != 127:
			out += value[i]
		if out.length() >= limit:
			break
	return out.strip_edges()


static func password_key(password: String) -> PackedByteArray:
	return password.sha256_buffer()


## HMAC of the host's one-time nonce, so the password itself never crosses the wire.
static func proof(password: String, nonce: String) -> String:
	var context: HMACContext = HMACContext.new()
	context.start(HashingContext.HASH_SHA256, password_key(password))
	context.update(("winy:" + nonce).to_utf8_buffer())
	return context.finish().hex_encode()


## What a client learns about a visitor. The correct stamp never leaves the host.
static func pack_visitor(visitor: Encounter) -> Dictionary:
	var photo: String = "riny" if str(visitor.card.get("name", "")) == "Riny" else visitor.character_id
	if visitor.truth in ["riny", "shoot"] and photo != "riny":
		photo = "winy"
	return {
		"uid": visitor.uid, "photo": photo, "claim_id": visitor.claim_id, "claim_name": visitor.claim_name,
		"look": visitor.look, "card": visitor.card, "thumb": visitor.thumb, "signature": visitor.signature,
		"trick": {"event": visitor.trick.get("event", ""), "line": visitor.trick.get("line", ""), "lie": false},
		"answers": visitor.answers, "belongings": visitor.belongings, "history": Array(visitor.history),
		"nervous": visitor.nervous, "patience": visitor.patience, "time_left": visitor.time_left,
		"asked": visitor.asked, "annoyance": visitor.annoyance, "checked": visitor.checked,
		"greeting": visitor.greeting, "hold": visitor.hold,
	}


static func unpack_visitor(data: Dictionary) -> Encounter:
	var visitor: Encounter = Encounter.new()
	visitor.uid = str(data["uid"])
	visitor.character_id = str(data["photo"])
	if not Catalog.CHARACTER_IDS.has(visitor.character_id):
		visitor.character_id = "winy"
	visitor.truth = ""
	visitor.claim_id = str(data["claim_id"])
	visitor.claim_name = str(data["claim_name"])
	visitor.look = data["look"]
	visitor.card = data["card"]
	visitor.thumb = data["thumb"]
	visitor.signature = data["signature"]
	visitor.trick = data["trick"]
	visitor.answers = data["answers"]
	visitor.belongings.assign(data["belongings"])
	visitor.history = PackedStringArray(data["history"])
	visitor.nervous = bool(data["nervous"])
	visitor.patience = float(data["patience"])
	visitor.time_left = float(data["time_left"])
	visitor.asked = data["asked"]
	visitor.annoyance = int(data["annoyance"])
	visitor.checked = data["checked"]
	visitor.greeting = str(data["greeting"])
	visitor.hold = data.get("hold", {})
	return visitor
