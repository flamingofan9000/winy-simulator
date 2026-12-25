class_name DayDefinition
extends Resource
## Rules for one working day: which tools exist, who may arrive, and the mood.

@export var day: int = 1
@export var title: String = ""
@export var memo: String = ""
@export var visitors: int = 4
@export var features: PackedStringArray = []
## Special visitors guaranteed to appear today, in order of arrival.
@export var guests: PackedStringArray = []
@export var riny_ratio: float = 0.35
@export var corruption: int = 0
@export var event_chance: float = 0.2
@export var two_booths: bool = false
@export var announcements: PackedStringArray = []
@export var tutorial: PackedStringArray = []
