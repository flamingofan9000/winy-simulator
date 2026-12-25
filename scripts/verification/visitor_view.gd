class_name VisitorView
extends Control
## The window of the verification booth: the visitor, their words and reactions.

signal inspected(region: String)

const HOME: Vector2 = Vector2(75, 6)
const SCALE: float = 5.0
## Inspection areas in sprite pixels.
const REGIONS: Dictionary = {
	"hair": [Rect2(13, 2, 22, 11), "Inspect hair"],
	"eyes": [Rect2(15, 14, 18, 9), "Inspect eyes"],
	"cheek_left": [Rect2(12, 22, 9, 8), "Inspect left cheek"],
	"cheek_right": [Rect2(27, 22, 9, 8), "Inspect right cheek"],
	"tie": [Rect2(19, 33, 10, 17), "Inspect tie"],
	"body": [Rect2(6, 37, 10, 16), "Judge height"],
}

var visitor: Encounter
var corruption: int = 0

var _bubble: PanelContainer
var _speech: Label
var _full_text: String = ""
var _shown: float = 0.0
var _last_blip: int = 0
var _blink: float = 2.0
var _expression_time: float = 0.0
var _expression: String = "neutral"
var _texture_key: String = ""
var _hotspots: Dictionary = {}
var _target: Button

@onready var _backdrop: Control = $Backdrop
@onready var _portrait: TextureRect = $Portrait
@onready var _animator: AnimationPlayer = $Animator


func _ready() -> void:
	_backdrop.draw.connect(_draw_backdrop)
	var counter: Control = Control.new()
	counter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	counter.draw.connect(func() -> void:
		counter.draw_rect(Rect2(0, 262, 390, 68), Color("#7a5230"))
		counter.draw_rect(Rect2(0, 262, 390, 6), Color("#a9784a"))
		counter.draw_rect(Rect2(0, 324, 390, 6), Color("#4d321c")))
	add_child(counter)
	for region: String in REGIONS:
		var spot: Button = Button.new()
		spot.flat = true
		spot.name = "Spot_" + region
		spot.tooltip_text = REGIONS[region][1]
		spot.focus_mode = Control.FOCUS_ALL
		spot.mouse_default_cursor_shape = Control.CURSOR_HELP
		spot.add_theme_stylebox_override("hover", UIKit.box(Color(1, 1, 0.4, 0.12), Color(1, 1, 0.5, 0.9), 1, 0))
		spot.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		spot.pressed.connect(func() -> void:
			AudioManager.sfx("click", 1.3)
			inspected.emit(region))
		_portrait.add_child(spot)
		_hotspots[region] = spot
	# With the gun out, all of them is one target.
	_target = Button.new()
	_target.flat = true
	_target.name = "Spot_gun"
	_target.mouse_default_cursor_shape = Control.CURSOR_HELP
	_target.position = Vector2.ZERO
	_target.size = Vector2(48, 64) * SCALE
	_target.visible = false
	_target.pressed.connect(func() -> void: inspected.emit("body"))
	_portrait.add_child(_target)
	_bubble = UIKit.panel(Color("#fffdf0"), UIKit.INK, 6)
	_bubble.position = Vector2(12, 270)
	_bubble.custom_minimum_size = Vector2(366, 52)
	_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble.visible = false
	add_child(_bubble)
	_speech = UIKit.label("", 13, UIKit.INK, true)
	_speech.custom_minimum_size = Vector2(350, 0)
	_bubble.add_child(_speech)
	_build_animations()


func _build_animations() -> void:
	var library: AnimationLibrary = AnimationLibrary.new()
	library.add_animation("idle", _motion([[0.0, HOME], [1.0, HOME], [1.05, HOME + Vector2(0, 5)], [2.1, HOME + Vector2(0, 5)]], true))
	var enter: Array = []
	for i: int in 9:
		enter.append([i * 0.09, HOME + Vector2(-330 + i * 41.25, 8 if i % 2 == 1 else 0)])
	library.add_animation("enter", _motion(enter, false))
	for direction: int in [-1, 1]:
		var leave: Array = []
		for i: int in 8:
			leave.append([i * 0.08, HOME + Vector2(direction * i * 52, 8 if i % 2 == 1 else 0)])
		library.add_animation("leave_in" if direction > 0 else "leave_out", _motion(leave, false))
	var shake: Array = []
	for i: int in 9:
		shake.append([i * 0.05, HOME + Vector2((8 - i) * (1 if i % 2 == 0 else -1), 0)])
	library.add_animation("shake", _motion(shake, false))
	_animator.add_animation_library("", library)
	_animator.animation_finished.connect(func(which: StringName) -> void:
		if which == &"enter" or which == &"shake":
			_animator.play("idle"))


func _motion(keys: Array, loop: bool) -> Animation:
	var animation: Animation = Animation.new()
	var track: int = animation.add_track(Animation.TYPE_VALUE)
	animation.track_set_path(track, "Portrait:position")
	animation.value_track_set_update_mode(track, Animation.UPDATE_DISCRETE)
	for key: Array in keys:
		animation.track_insert_key(track, float(key[0]), key[1])
	animation.length = float(keys[keys.size() - 1][0]) + 0.01
	animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	return animation


func present(new_visitor: Encounter, walk_in: bool = true) -> void:
	visitor = new_visitor
	_bubble.visible = false
	_full_text = ""
	_texture_key = ""
	_expression = "neutral"
	_expression_time = 0.0
	_portrait.visible = visitor != null
	if visitor == null:
		return
	_update_texture("neutral")
	_place_hotspots()
	if walk_in:
		_portrait.position = HOME + Vector2(-330, 0)
		_animator.play("enter")
		AudioManager.sfx("door", 1.2, -8.0)
	else:
		_animator.play("idle")


func aim(on: bool) -> void:
	_target.visible = on


func leave(admitted: bool) -> void:
	_bubble.visible = false
	_animator.play("leave_in" if admitted else "leave_out")


func shake() -> void:
	if not SettingsManager.flag("reduced_shake"):
		_animator.play("shake")


## Redraws the face, for one whose look has changed at the window.
func refresh_look() -> void:
	_texture_key = ""


func say(line: String, expression: String = "neutral") -> void:
	if visitor == null:
		return
	_full_text = line
	_shown = 0.0
	_last_blip = 0
	_speech.text = line
	_speech.visible_characters = 0
	_bubble.visible = true
	_bubble.reset_size()
	react(expression, maxf(1.0, line.length() / 30.0))


func react(expression: String, seconds: float = 1.5) -> void:
	_expression = expression
	_expression_time = seconds


func _place_hotspots() -> void:
	var height: float = float(visitor.look.get("height", 1.0))
	var w: float = 48.0
	var h: float = 64.0
	if height < 0.99:
		w = 48.0 * (0.45 + height * 0.55)
		h = 64.0 * height
	for region: String in _hotspots:
		var rect: Rect2 = REGIONS[region][0]
		var spot: Button = _hotspots[region]
		var at: Vector2 = Vector2((48.0 - w) / 2 + rect.position.x * w / 48.0, 64.0 - h + rect.position.y * h / 64.0)
		spot.position = at * SCALE
		spot.size = rect.size * Vector2(w / 48.0, h / 64.0) * SCALE


func _update_texture(expression: String) -> void:
	if expression == _texture_key:
		return
	_texture_key = expression
	_portrait.texture = PortraitPainter.texture(visitor.look, expression)


func _process(delta: float) -> void:
	if visitor == null:
		return
	var talking: bool = false
	if _bubble.visible and _speech.visible_characters < _full_text.length():
		_shown += delta * 42.0 * SettingsManager.number("text_speed")
		_speech.visible_characters = mini(int(_shown), _full_text.length())
		talking = true
		if _speech.visible_characters - _last_blip >= 3:
			_last_blip = _speech.visible_characters
			AudioManager.blip(visitor.definition().voice_pitch)
	_expression_time -= delta
	_blink -= delta
	if _blink < -0.12:
		_blink = randf_range(1.6, 4.5)
	var expression: String = _expression if _expression_time > 0.0 else ("sweat" if visitor.nervous else "neutral")
	if talking and int(_shown / 3.0) % 2 == 0:
		expression = "talk"
	elif _blink < 0.0 and expression == "neutral":
		expression = "blink"
	_update_texture(expression)
	_backdrop.queue_redraw()


func _draw_backdrop() -> void:
	var wall: Color = Color("#cfc3a1")
	if corruption >= 4:
		wall = wall.lerp(Color("#5a2028"), (corruption - 3) * 0.35)
	_backdrop.draw_rect(Rect2(0, 0, 390, 330), wall)
	_backdrop.draw_rect(Rect2(36, 10, 318, 252), Color("#5d7f8c") if corruption < 4 else Color("#2a1a2c"))
	for i: int in 5:
		_backdrop.draw_rect(Rect2(44 + i * 64, 18, 3, 236), Color(1, 1, 1, 0.08))
	_backdrop.draw_rect(Rect2(36, 10, 318, 252), Color("#2b3a6b"), false, 8.0)
	_backdrop.draw_rect(Rect2(36, 196, 318, 5), Color(1, 1, 1, 0.14))
	var font: Font = get_theme_default_font()
	_backdrop.draw_string(font, Vector2(6, 60), "W", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#2b3a6b"))
	_backdrop.draw_string(font, Vector2(362, 60), "R" if corruption >= 5 else "W", HORIZONTAL_ALIGNMENT_LEFT, -1, 30, Color("#2b3a6b"))
	if visitor != null and SettingsManager.flag("color_independent"):
		var pattern: String = str(visitor.look.get("tie_pattern", "none"))
		var tie: String = str(visitor.look.get("tie", "#000000"))
		var names: Dictionary = {"#2f8f4e": "GREEN", "#b0302c": "RED", "#d9822b": "ORANGE", "#6c3fa0": "PURPLE"}
		_backdrop.draw_string(font, Vector2(42, 254), "TIE: %s %s" % [names.get(tie, "OTHER"), pattern.to_upper()], HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color.WHITE)
