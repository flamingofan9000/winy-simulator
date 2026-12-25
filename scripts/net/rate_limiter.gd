class_name RateLimiter
extends RefCounted
## A token bucket per player and kind of traffic.

## category -> [burst, refill per second]
const RULES: Dictionary = {"chat": [5.0, 0.8], "action": [40.0, 15.0], "move": [60.0, 40.0], "hunt": [40.0, 20.0], "store": [5.0, 1.0]}
const KICK_STRIKES: int = 120

var strikes: Dictionary = {}
var _buckets: Dictionary = {}


static func category(kind: String) -> String:
	if kind in ["chat", "msg.send", "board.add"]:
		return "chat"
	if kind in ["store.buy", "store.approve", "cosmetic.buy", "hq.buy"]:
		return "store"
	# Sent ten times a second while being chased.
	if kind == "hunt.input":
		return "hunt"
	return "action"


func allow(peer: int, kind: String, now_ms: int = -1) -> bool:
	var now: int = Time.get_ticks_msec() if now_ms < 0 else now_ms
	var rule: Array = RULES[kind]
	var key: String = "%d:%s" % [peer, kind]
	var bucket: Array = _buckets.get(key, [rule[0], now])
	var tokens: float = minf(float(rule[0]), float(bucket[0]) + (now - int(bucket[1])) / 1000.0 * float(rule[1]))
	var allowed: bool = tokens >= 1.0
	_buckets[key] = [tokens - 1.0 if allowed else tokens, now]
	if not allowed:
		strike(peer)
	return allowed


func strike(peer: int) -> void:
	strikes[peer] = int(strikes.get(peer, 0)) + 1


func abusive(peer: int) -> bool:
	return int(strikes.get(peer, 0)) >= KICK_STRIKES


func forget(peer: int) -> void:
	strikes.erase(peer)
	for name: String in RULES:
		_buckets.erase("%d:%s" % [peer, name])
