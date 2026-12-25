class_name Encounter
extends RefCounted
## One visitor at the window: the truth, and every piece of evidence about it.

var uid: String = ""
var character_id: String = ""
## Correct stamp: "winy", "riny", "staff" or "reject".
var truth: String = "reject"
## Database id of the identity being claimed, or "" when no record applies.
var claim_id: String = ""
var claim_name: String = ""
var look: Dictionary = {}
## Empty when no card. Keys: name, number, seal_points, screenshot, binary, license.
var card: Dictionary = {}
var thumb: Dictionary = {"available": false, "pattern": "", "residue": false, "excuse": ""}
var signature: Dictionary = {"available": false, "style": "", "traced": false, "excuse": ""}
var trick: Dictionary = {"event": "", "lie": false}
var answers: Dictionary = {}
var belongings: Array[Dictionary] = []
var history: PackedStringArray = []
var nervous: bool = false
var patience: float = 120.0
var greeting: String = ""

# Runtime state while the visitor is at the desk.
var time_left: float = 120.0
var asked: Dictionary = {}
var annoyance: int = 0
var complained: bool = false
var checked: Dictionary = {}
## Security hold: {"phrase": the one on file}. Empty for an ordinary visitor.
var hold: Dictionary = {}


## What must still be done before any stamp will go down, in words.
func missing_checks() -> PackedStringArray:
	var missing: PackedStringArray = []
	if hold.is_empty():
		return missing
	if not checked.has("lookup"):
		missing.append("reveal the pass-phrase on Winy's file (computer)")
	if not asked.has("phrase"):
		missing.append("ask for the pass-phrase (intercom)")
	if thumb["available"] and not checked.has("thumb"):
		missing.append("scan the thumb (thumb pad)")
	return missing


func definition() -> CharacterDefinition:
	return Catalog.character(character_id)
