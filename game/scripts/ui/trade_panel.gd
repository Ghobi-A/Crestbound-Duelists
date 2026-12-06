extends CanvasLayer
class_name TradePanel
## Gell's counter and the field bag share one catalogue and one save state.

signal closed

const PANEL_RECT := Rect2(49, 18, 222, 144)
const LIST_TOP := 35.0     # panel-relative, under the heading's divider
const ROW_HEIGHT := 13.0
const VISIBLE_ROWS := 4    # the list scrolls past this; the description sits below it

var active := false
var shopping := false
var _shop_title := ""
var cursor := 0
var target := 0
var _panel: UiPanel
var _scrim: ColorRect
var _heading: Label
var _funds: Label
var _rows: Array[Label] = []
var _prices: Array[Label] = []
var _owned: Array[Label] = []
var _icons: Array[TextureRect] = []
var _scroll := 0
var _hints: HintBar
var _band: UiDecor
var _description: Label
var _party: Label
var _message: Label
var _items: Array = []

func _ready() -> void:
	layer = 9
	_scrim = ColorRect.new()
	_scrim.color = Color(0.01, 0.02, 0.04, 0.73)
	_scrim.size = PresentationLayout.CANVAS
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)
	_panel = UiPanel.create(PANEL_RECT.position, PANEL_RECT.size, UiStyle.COMMAND).with_divider(29)
	add_child(_panel)
	_heading = UiStyle.make_label(_panel, Rect2(9, 7, 146, 10), "", 7, UiStyle.GOLD_BRIGHT, UiStyle.SEMIBOLD, 1)
	_funds = UiStyle.make_label(_panel, Rect2(157, 8, 56, 9), "", 5, UiStyle.TEXT_DIM, UiStyle.MEDIUM)
	_funds.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_band = UiDecor.create("selection", Rect2(8, LIST_TOP - 2, 205, ROW_HEIGHT))
	_panel.add_child(_band)
	# Name, price and stock in aligned columns, one row each.
	for i in VISIBLE_ROWS:
		var y := LIST_TOP + i * ROW_HEIGHT
		var icon := TextureRect.new()
		icon.position = Vector2(13, y - 0.5)
		icon.size = Vector2(11, 11)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel.add_child(icon)
		_icons.append(icon)
		_rows.append(UiStyle.make_label(_panel, Rect2(26, y, 108, 10), "", 6, UiStyle.TEXT, UiStyle.MEDIUM))
		var price := UiStyle.make_label(_panel, Rect2(134, y, 34, 10), "", 6, UiStyle.TEXT, UiStyle.MEDIUM)
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_prices.append(price)
		var owned := UiStyle.make_label(_panel, Rect2(170, y, 38, 10), "", 5, UiStyle.TEXT_DIM, UiStyle.MEDIUM)
		owned.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_owned.append(owned)
	var below := LIST_TOP + VISIBLE_ROWS * ROW_HEIGHT + 3
	_panel.add_child(UiDecor.create("rule", Rect2(10, below - 2, 202, 1)))
	_description = UiStyle.make_label(_panel, Rect2(10, below + 1, 202, 16), "", 5, UiStyle.TEXT_DIM)
	_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_party = UiStyle.make_label(_panel, Rect2(10, below + 19, 202, 8), "", 5, UiStyle.GOLD_BRIGHT)
	_message = UiStyle.make_label(_panel, Rect2(10, below + 29, 202, 9), "", 5, UiStyle.TEXT)
	_hints = HintBar.create(_panel, Rect2(8, PANEL_RECT.size.y - 13, 206, 10), [])
	visible = false

func open(as_shop: bool, shop_title := "GELL'S GOODS") -> void:
	shopping = as_shop
	_shop_title = shop_title
	_items = ItemCatalog.all()
	if as_shop:
		# Gear and charms on the rack, after the supplies, cheapest first.
		var gear: Array = GameData.datasets.get("equipment", {}).values().filter(func(p): return str(p.get("source", "")) == "shop")
		gear.sort_custom(func(a, b): return int(a.price) < int(b.price) or (int(a.price) == int(b.price) and str(a.id) < str(b.id)))
		for piece in gear:
			_items.append(piece.merged({"gear": true}))
	cursor = 0
	target = 0
	_message.text = ""
	_scroll = 0
	# Prompts name the buttons on the device in hand (HintBar), never fixed keys.
	_hints.set_items([["move_v", "Choose"], ["interact", "Buy"], ["cancel", "Leave"]] if shopping
		else [["move_v", "Choose"], ["move_h", "Duelist"], ["interact", "Use"], ["cancel", "Leave"]])
	active = true
	visible = true
	AudioRouter.play_sfx("ui", "shop_open" if shopping else "confirm")
	_refresh()

func close() -> void:
	if active:
		AudioRouter.play_sfx("ui", "shop_close" if shopping else "cancel")
	active = false
	visible = false
	closed.emit()

func _refresh() -> void:
	_heading.text = _shop_title if shopping else "FIELD BAG"
	_funds.text = "%d CROWNS" % GameState.crowns
	# Scroll so the cursor's row is always in view.
	_scroll = clampi(_scroll, cursor - VISIBLE_ROWS + 1, cursor)
	_scroll = clampi(_scroll, 0, maxi(0, _items.size() - VISIBLE_ROWS))
	_band.position.y = LIST_TOP - 2 + (cursor - _scroll) * ROW_HEIGHT
	for i in _rows.size():
		var index := _scroll + i
		var shown := index < _items.size()
		_rows[i].visible = shown
		_prices[i].visible = shown and shopping
		_owned[i].visible = shown
		_icons[i].visible = shown
		if shown:
			var item: Dictionary = _items[index]
			var id := str(item.id)
			_icons[i].texture = UiIcons.item_texture(id)
			_rows[i].text = str(item.name)
			_prices[i].text = "%d C" % int(item.price)
			if item.get("gear", false):
				_owned[i].text = "OWNED" if GameState.equipment_owned.has(id) else _gear_tag(item)
			else:
				_owned[i].text = ("OWN %d" if shopping else "x%d") % int(GameState.inventory.get(id, 0))
			var colour := UiStyle.GOLD_BRIGHT if index == cursor else UiStyle.TEXT
			_rows[i].add_theme_color_override("font_color", colour)
			_prices[i].add_theme_color_override("font_color", colour)
	if _items.is_empty():
		_description.text = "No supplies available."
	else:
		_description.text = str(_items[cursor].description)
	var member: Dictionary = GameState.party[target] if target < GameState.party.size() else {}
	var maximum := GameState.member_max_hp(member) if not member.is_empty() else 1
	_party.text = "USE ON  ◀ %s  %d/%d HP ▶" % [str(member.get("name", "")), GameState.member_hp(member) if not member.is_empty() else 0, maximum] if not shopping else ""

static func _gear_tag(piece: Dictionary) -> String:
	## A short slot label for the stock column.
	return {"main_hand": "WEAPON", "off_hand": "OFF HAND", "armour": "ARMOUR"}.get(str(piece.get("slot", "")), "CHARM")


func _unhandled_input(event: InputEvent) -> void:
	if not active or not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("cancel"):
		close()
	elif event.is_action_pressed("move_up"):
		AudioRouter.play_sfx("ui", "move")
		cursor = wrapi(cursor - 1, 0, maxi(1, _items.size()))
	elif event.is_action_pressed("move_down"):
		AudioRouter.play_sfx("ui", "move")
		cursor = wrapi(cursor + 1, 0, maxi(1, _items.size()))
	elif not shopping and (event.is_action_pressed("move_left") or event.is_action_pressed("move_right")):
		AudioRouter.play_sfx("ui", "move")
		target = wrapi(target + (-1 if event.is_action_pressed("move_left") else 1), 0, maxi(1, GameState.party.size()))
	elif event.is_action_pressed("interact") and not _items.is_empty():
		var id := str(_items[cursor].id)
		var is_gear := bool(_items[cursor].get("gear", false))
		var before := GameState.equipment_owned.size() if is_gear else int(GameState.inventory.get(id, 0))
		if is_gear:
			_message.text = GameState.purchase_charm(id)
		else:
			_message.text = GameState.purchase_item(id) if shopping else GameState.use_item(id, target)
		var after := GameState.equipment_owned.size() if is_gear else int(GameState.inventory.get(id, 0))
		if before == after:
			AudioRouter.play_sfx("ui", "denied")
		elif shopping:
			AudioRouter.play_sfx("ui", "shop_buy")
		else:
			AudioRouter.play_sfx("battle", "item")
		SaveManager.save_game()
	_refresh()
	get_viewport().set_input_as_handled()
