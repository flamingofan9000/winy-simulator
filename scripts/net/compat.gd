class_name Compat
## Compatibility Mode: co-op between different versions of the game. The lowest
## version in the session decides which shared features are switched on, and
## whoever is behind the newest one is marked LOW-VER.
##
## 1.0.0 and 1.1.0 walk away from a host whose version number differs from their
## own, so a newer host has to offer them their own number (see
## Net._on_authenticating) and cannot learn it any other way.

## Released versions this one can play with, newest first. All speak the same
## network protocol.
const OLDER: Array[String] = ["1.1.0", "1.0.0"]
## Shared features: [first version that has it, what to call it]. Things only one
## player sees, such as graphics or the desk layout, do not belong here.
const FEATURES: Dictionary = {"quotas": ["1.1.0", "daily quotas, fines and interest"]}
const TAG: String = " [LOW-VER]"


static func can_talk(version: String) -> bool:
	return version == NetProtocol.game_version() or OLDER.has(version)


static func lowest() -> String:
	var found: String = NetProtocol.game_version()
	for info: Dictionary in Net.players.values():
		var version: String = str(info.get("version", found))
		if Updater.newer(found, version):
			found = version
	return found


static func newest(players: Dictionary) -> String:
	var found: String = NetProtocol.game_version()
	for info: Dictionary in players.values():
		var version: String = str(info.get("version", found))
		if Updater.newer(version, found):
			found = version
	return found


static func has(feature: String) -> bool:
	return not Net.active or not Updater.newer(str(FEATURES[feature][0]), lowest())


## Adds or removes the LOW-VER mark on every name. Safe to repeat.
static func tag(players: Dictionary) -> void:
	var top: String = newest(players)
	for info: Dictionary in players.values():
		var base: String = str(info.get("base", info["name"]))
		info["base"] = base
		info["name"] = base + (TAG if Updater.newer(top, str(info.get("version", top))) else "")


## What the lobby says about a mixed session; "" when everyone matches.
static func note() -> String:
	var low: String = lowest()
	if low == newest(Net.players):
		return ""
	var off: PackedStringArray = []
	for feature: String in FEATURES:
		if not has(feature):
			off.append(str(FEATURES[feature][1]))
	return "Compatibility Mode: someone is on version %s. %s" % [low,
		"Nothing is switched off." if off.is_empty() else "Switched off: %s." % ", ".join(off)]
