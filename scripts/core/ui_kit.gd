class_name UIKit
extends RefCounted
## Shared retro-corporate theme and small widget factories.

const INK: Color = Color(0.09, 0.1, 0.16)
const PAPER: Color = Color(0.95, 0.93, 0.85)
const CHROME: Color = Color(0.76, 0.78, 0.8)
const TEAL: Color = Color(0.13, 0.45, 0.5)
const BLUE: Color = Color(0.13, 0.24, 0.55)
const GOOD: Color = Color(0.18, 0.55, 0.25)
const BAD: Color = Color(0.72, 0.18, 0.18)
const GOLD: Color = Color(0.95, 0.75, 0.2)

static var scale: float = 1.0


static func box(bg: Color, border: Color = INK, width: int = 1, margin: int = 4) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(width)
	style.set_content_margin_all(margin)
	style.anti_aliasing = false
	return style


static func bevel(bg: Color, pressed: bool = false) -> StyleBoxFlat:
	var style: StyleBoxFlat = box(bg, bg.lightened(0.55) if not pressed else bg.darkened(0.55), 2, 4)
	style.border_blend = true
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 0 if pressed else 1
	style.shadow_offset = Vector2(1, 1)
	return style


static func build_theme(ui_scale: float) -> Theme:
	scale = clampf(ui_scale, 0.8, 1.35)
	var theme: Theme = Theme.new()
	var font: SystemFont = SystemFont.new()
	font.font_names = PackedStringArray(["Tahoma", "Verdana", "Arial"])
	font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	font.hinting = TextServer.HINTING_NORMAL
	theme.default_font = font
	theme.default_font_size = int(round(13.0 * scale))
	for type: String in ["Button", "OptionButton", "MenuButton"]:
		theme.set_stylebox("normal", type, bevel(CHROME))
		theme.set_stylebox("hover", type, bevel(CHROME.lightened(0.18)))
		theme.set_stylebox("pressed", type, bevel(CHROME.darkened(0.12), true))
		theme.set_stylebox("disabled", type, box(CHROME.darkened(0.05), CHROME.darkened(0.3), 1, 4))
		theme.set_stylebox("focus", type, box(Color(0, 0, 0, 0), GOLD, 2, 0))
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			theme.set_color(state, type, INK)
		theme.set_color("font_disabled_color", type, Color(0.45, 0.45, 0.48))
	for type: String in ["CheckBox", "CheckButton"]:
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			theme.set_color(state, type, INK)
		theme.set_stylebox("focus", type, box(Color(0, 0, 0, 0), GOLD, 2, 0))
	theme.set_stylebox("panel", "PanelContainer", box(CHROME, INK, 1, 6))
	theme.set_stylebox("panel", "Panel", box(CHROME, INK, 1, 6))
	theme.set_color("font_color", "Label", INK)
	theme.set_color("default_color", "RichTextLabel", INK)
	theme.set_stylebox("normal", "LineEdit", box(Color.WHITE, INK, 1, 4))
	theme.set_color("font_color", "LineEdit", INK)
	theme.set_stylebox("background", "ProgressBar", box(Color(0.2, 0.2, 0.25), INK, 1, 0))
	theme.set_stylebox("fill", "ProgressBar", box(GOOD, GOOD, 0, 0))
	theme.set_stylebox("panel", "PopupMenu", box(CHROME, INK, 1, 4))
	theme.set_color("font_color", "PopupMenu", INK)
	theme.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	theme.set_stylebox("hover", "PopupMenu", box(BLUE, BLUE, 0, 2))
	return theme


static func label(text: String, size: int = 13, color: Color = INK, wrap: bool = false) -> Label:
	var node: Label = Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", int(round(size * scale)))
	node.add_theme_color_override("font_color", color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func button(text: String, action: Callable, min_size: Vector2 = Vector2.ZERO, size: int = 13) -> Button:
	var node: Button = Button.new()
	node.text = text
	node.custom_minimum_size = min_size
	node.add_theme_font_size_override("font_size", int(round(size * scale)))
	node.pressed.connect(func() -> void:
		AudioManager.sfx("click")
		action.call())
	return node


static func panel(bg: Color, border: Color = INK, margin: int = 6) -> PanelContainer:
	var node: PanelContainer = PanelContainer.new()
	node.add_theme_stylebox_override("panel", box(bg, border, 1, margin))
	return node


static func vbox(separation: int = 4) -> VBoxContainer:
	var node: VBoxContainer = VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func hbox(separation: int = 4) -> HBoxContainer:
	var node: HBoxContainer = HBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


## Vertical scroll area whose content column follows the available width.
static func scroll_column(separation: int = 4) -> Array:
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var column: VBoxContainer = vbox(separation)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	return [scroll, column]


static func place(node: Control, rect: Rect2) -> Control:
	node.position = rect.position
	node.size = rect.size
	return node


static func clear(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


static func picture(texture: Texture2D, min_size: Vector2) -> TextureRect:
	var node: TextureRect = TextureRect.new()
	node.texture = texture
	node.custom_minimum_size = min_size
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node


## Focus on the next frame, unless the window has already closed by then.
static func focus(control: Control) -> void:
	var held: WeakRef = weakref(control)
	(func() -> void:
		var target: Control = held.get_ref() as Control
		if target != null and target.is_inside_tree():
			target.grab_focus()).call_deferred()
