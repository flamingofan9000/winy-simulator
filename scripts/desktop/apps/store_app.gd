extends DesktopApp
## The corporate store. Money in, comfort out.

var _column: VBoxContainer
var _money: Label


func _build() -> void:
	_money = text("", 14, UIKit.GOOD)
	add_child(_money)
	var area: Array = UIKit.scroll_column(5)
	add_child(area[0])
	_column = area[1]


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	_money.text = "Your balance: $%d" % GameManager.money()
	for id: String in GameManager.UPGRADE_IDS:
		var item: UpgradeDefinition = GameManager.upgrades[id]
		var card: PanelContainer = UIKit.panel(Color.WHITE, UIKit.INK, 4)
		_column.add_child(card)
		var row: HBoxContainer = UIKit.hbox(6)
		card.add_child(row)
		var column: VBoxContainer = UIKit.vbox(1)
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(column)
		column.add_child(text(item.display_name, 12, UIKit.BLUE))
		column.add_child(text(item.description, 11))
		if GameManager.profile()["day16_reached"]:
			column.add_child(text("Last shift: " + item.later_bonus, 10, UIKit.TEAL))
		var owned: bool = GameManager.has_upgrade(id)
		var button: Button = UIKit.button("Owned" if owned else "$%d" % item.price, buy.bind(id), Vector2(64, 26))
		button.name = "Buy_" + id
		button.disabled = owned or GameManager.money() < item.price
		row.add_child(button)


func buy(id: String) -> void:
	if GameManager.buy_upgrade(id):
		AudioManager.sfx("coin")
		if desktop != null:
			desktop.notify("Corporate Store", "%s delivered. It was already under your desk." % (GameManager.upgrades[id] as UpgradeDefinition).display_name)
	refresh()
