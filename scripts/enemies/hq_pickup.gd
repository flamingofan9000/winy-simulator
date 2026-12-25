class_name HQPickup
extends Node3D
## Something lying around headquarters: coffee, office supplies or a note.

const TEXTURES: Dictionary = {
	"coffee": "pickup_coffee", "stapler": "pickup_stapler", "ammo": "pickup_stapler",
	"firewall": "pickup_firewall", "overclock": "pickup_overclock",
	"antivirus": "pickup_antivirus", "note": "pickup_note",
}
const NAMES: Dictionary = {
	"coffee": "Break room coffee", "stapler": "Energy stapler", "ammo": "Staple cartridge",
	"firewall": "Firewall shield", "overclock": "Overclock", "antivirus": "Antivirus disc",
	"note": "A note",
}

var kind: String = "coffee"
var note_id: String = ""
var respawn: float = 0.0
var available: bool = true
var through_walls: bool = false

var _sprite: Sprite3D
var _timer: float = 0.0
var _bob: float = 0.0


func setup(pickup_kind: String, respawn_seconds: float = 0.0, note: String = "") -> void:
	kind = pickup_kind
	respawn = respawn_seconds
	note_id = note


func _ready() -> void:
	_sprite = Sprite3D.new()
	_sprite.texture = load("res://assets/sprites/%s.png" % TEXTURES[kind])
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.pixel_size = 0.028
	_sprite.no_depth_test = through_walls
	if kind == "ammo":
		_sprite.modulate = Color(1.0, 0.85, 0.45)
		_sprite.pixel_size = 0.02
	add_child(_sprite)
	_bob = randf() * TAU


func _process(delta: float) -> void:
	_bob += delta * 2.4
	_sprite.position.y = 0.65 + sin(_bob) * 0.08
	if not available and respawn > 0.0:
		_timer -= delta
		if _timer <= 0.0:
			available = true
			visible = true


func take() -> void:
	available = false
	visible = false
	_timer = respawn
