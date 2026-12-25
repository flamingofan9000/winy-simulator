class_name EventDefinition
extends Resource
## A random workplace event. Every choice leads somewhere survivable.

@export var id: String = ""
@export var title: String = ""
## "common", "uncommon", "rare" or "extreme".
@export var rarity: String = "common"
@export var min_day: int = 1
@export_multiline var body: String = ""
## Each entry: {"label", "effects": PackedStringArray, "result"}.
@export var choices: Array = []
