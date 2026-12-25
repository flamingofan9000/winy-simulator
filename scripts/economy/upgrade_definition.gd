class_name UpgradeDefinition
extends Resource
## One item in the corporate store.

@export var id: String = ""
@export var display_name: String = ""
@export var price: int = 100
@export_multiline var description: String = ""
## Advantage carried into the last shift. Shown only once that shift is known.
@export var later_bonus: String = ""
