class_name CharacterDefinition
extends Resource
## A visitor type: how they look, what the database knows, and what admits them.

@export var id: String = ""
@export var display_name: String = ""
@export var role_title: String = ""
## First day this person can appear; the Manual lists their rule from then.
@export var first_day: int = 1
## Correct stamp when genuine: "winy", "riny", "staff" or "reject".
@export var verdict: String = "reject"
@export var look: Dictionary = {}
@export var voice_pitch: float = 1.0
@export var personality: String = ""
## Database facts. Empty for people the company has never registered.
@export var record: Dictionary = {}
## Extra proof needed: "", "binary", "license", "sticker", "tpm", "cert", "permit".
@export var requirement: String = ""
@export var rule_text: String = ""
@export var dialogue: DialogueSet
