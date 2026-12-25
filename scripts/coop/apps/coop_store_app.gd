extends DesktopApp
## Company funds buy company things. Personal commission buys personal hats.

var _column: VBoxContainer
var _money: Label


func _build() -> void:
	_money = text("", 13, UIKit.GOOD)
	add_child(_money)
	var area: Array = UIKit.scroll_column(4)
	add_child(area[0])
	_column = area[1]


func _row(title: String, detail: String, button_text: String, node_name: String, disabled: bool, action: Callable) -> void:
	var card: PanelContainer = UIKit.panel(Color.WHITE, UIKit.INK, 3)
	_column.add_child(card)
	var row: HBoxContainer = UIKit.hbox(6)
	card.add_child(row)
	var column: VBoxContainer = UIKit.vbox(1)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	column.add_child(text(title, 12, UIKit.BLUE))
	if not detail.is_empty():
		column.add_child(text(detail, 10))
	var button: Button = UIKit.button(button_text, action, Vector2(70, 24), 11)
	button.name = node_name
	button.disabled = disabled
	row.add_child(button)


func refresh() -> void:
	if _column == null:
		return
	UIKit.clear(_column)
	_money.text = "Company funds: $%d     Your commission: $%d" % [GameManager.money(), int(Net.wallet.get("commission", 0))]
	if Net.is_host:
		for serial: int in Net.store_requests:
			var request: Dictionary = Net.store_requests[serial]
			_row("%s wants: %s ($%d)" % [request["name"], CoopData.title(request["item"]), CoopData.price(request["item"])], "",
				"Approve", "Approve%d" % serial, false, answer.bind(serial, true))
			_row("", "", "Deny", "Deny%d" % serial, false, answer.bind(serial, false))
	var items: Array = GameManager.UPGRADE_IDS.duplicate()
	items.append_array(CoopData.UPGRADES.keys())
	for id: String in items:
		var owned: bool = GameManager.has_upgrade(id)
		var locked: bool = GameManager.day() < CoopData.earliest_day(id)
		var detail: String = str(CoopData.UPGRADES[id][2]) if CoopData.UPGRADES.has(id) else (GameManager.upgrades[id] as UpgradeDefinition).description
		var label: String = "Owned" if owned else ("Day %d" % CoopData.earliest_day(id) if locked else "$%d" % CoopData.price(id))
		if not owned and not locked and CoopData.price(id) >= CoopData.APPROVAL_PRICE and not Net.is_host:
			detail += " (needs the host's approval)"
		_row(CoopData.title(id), detail, label, "Buy_" + id, owned or locked or GameManager.money() < CoopData.price(id),
			func() -> void: Net.send("store.buy", {"id": id}))
	_column.add_child(text("PERSONAL SHOP (earn $5 commission per correct verdict)", 12, UIKit.BLUE))
	for key: String in Cosmetics.PREMIUM:
		var owned: bool = (Net.wallet.get("owned", []) as Array).has(key)
		var name: String = {"tie:#c9a227": "Gold tie", "hat:party": "Party hat", "hat:top": "Top hat", "hat:crown": "Crown"}[key]
		_row(name, "Wear it from the lobby." if owned else "", "Owned" if owned else "$%d" % Cosmetics.PREMIUM[key], "Cosmetic_" + key.validate_node_name(),
			owned or int(Net.wallet.get("commission", 0)) < int(Cosmetics.PREMIUM[key]), func() -> void: Net.send("cosmetic.buy", {"id": key}))


func answer(serial: int, allow: bool) -> void:
	Net.send("store.approve", {"request": serial, "allow": allow})
	Net.store_requests.erase(serial)
	refresh()
