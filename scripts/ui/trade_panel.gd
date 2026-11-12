class_name TradePanel
extends UiWindow
## La ventana de intercambio (T270): dos mitades («Tú ofreces» y «Lain ofrece»), mi bolsa
## debajo para elegir qué doy, el detalle del objeto que toco y un «Aceptar» para cada uno.
## Si algo cambia cuando alguien ya había aceptado, los dos «Aceptar» se quitan y sale una
## cuenta atrás antes de poder volver a aceptar. Cerrar la ventana cancela el intercambio.
## Aquí solo se enseña: el trato lo lleva el anfitrión (NetTrade, TradeDeal).

const CELL := 46.0
const BAG_COLUMNS := 10
const DETAIL_WIDTH := 300.0

var net: NetTrade
var character: CharacterData
var other_name := ""

var _mine: Array[ItemCell] = []
var _theirs: Array[ItemCell] = []
var _bag: Array[ItemCell] = []
var _their_items: Array = []
var _status: Label
var _accept: Button
var _mine_title: Label
var _their_title: Label
var _detail: RichTextLabel
var _lock := 0.0


func _init(p_net: NetTrade = null, p_character: CharacterData = null, p_other := "") -> void:
	super()
	net = p_net
	character = p_character
	other_name = p_other
	title = "Intercambio con %s" % other_name
	subtitle = "Nada cambia de manos hasta que aceptéis los dos"
	_close.text = "Cancelar"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	set_content(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	box.add_child(top)
	var halves := VBoxContainer.new()
	halves.add_theme_constant_override("separation", 6)
	top.add_child(halves)
	_mine_title = UiStyle.label("Tú ofreces", 15, UiStyle.ACCENT)
	halves.add_child(_mine_title)
	halves.add_child(_grid(_mine, func(cell: ItemCell, _b: MouseButton) -> void: _on_mine_clicked(cell)))
	_their_title = UiStyle.label("%s ofrece" % other_name, 15, UiStyle.WARN)
	halves.add_child(_their_title)
	halves.add_child(_grid(_theirs, func(cell: ItemCell, _b: MouseButton) -> void: _show(cell.item)))
	# Mi bolsa, al lado: elegir qué doy sin desplazar la ventana.
	var bag_col := VBoxContainer.new()
	bag_col.add_theme_constant_override("separation", 6)
	top.add_child(bag_col)
	bag_col.add_child(UiStyle.label("Tu bolsa  ·  toca para ofrecer o quitar", 15, UiStyle.MUTED))
	var grid := GridContainer.new()
	grid.columns = BAG_COLUMNS
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	bag_col.add_child(grid)
	for i in Inventory.BAG_SIZE:
		var cell := _cell(func(c: ItemCell, _b: MouseButton) -> void: _on_bag_clicked(c))
		grid.add_child(cell)
		_bag.append(cell)
	_status = UiStyle.label("", 15, UiStyle.TEXT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status)
	_accept = UiStyle.button("Aceptar", _on_accept, 240)
	_accept.custom_minimum_size.y = UiWindow.TOUCH_BUTTON
	_accept.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	TouchPointer.gold(_accept)
	box.add_child(_accept)
	# El objeto que toco, debajo (si no cabe, la ventana se desplaza).
	var detail_box := PanelContainer.new()
	detail_box.add_theme_stylebox_override("panel", UiStyle.inset_style())
	box.add_child(detail_box)
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.fit_content = true
	_detail.scroll_active = false
	_detail.custom_minimum_size = Vector2(DETAIL_WIDTH, CELL * 1.5)
	_detail.mouse_filter = Control.MOUSE_FILTER_PASS
	_detail.text = "[color=#8b949e]Toca un objeto para ver qué es.[/color]"
	detail_box.add_child(_detail)
	close_requested.connect(func() -> void:
		if net != null:
			net.cancel()
		queue_free())
	if net != null:
		net.updated.connect(_on_updated)
		net.closed.connect(_gone2)
		net.completed.connect(_gone2)
	if character != null:
		character.inventory.changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if net != null:
		if net.updated.is_connected(_on_updated):
			net.updated.disconnect(_on_updated)
		if net.closed.is_connected(_gone2):
			net.closed.disconnect(_gone2)
		if net.completed.is_connected(_gone2):
			net.completed.disconnect(_gone2)
	if character != null and character.inventory.changed.is_connected(refresh):
		character.inventory.changed.disconnect(refresh)


func _gone2(_a: Variant = null, _b: Variant = null) -> void:
	queue_free()


func _cell(on_click: Callable) -> ItemCell:
	var cell := ItemCell.new()
	cell.custom_minimum_size = Vector2(CELL - 2.0, CELL - 2.0)
	cell.clicked.connect(on_click)
	cell.hovered.connect(func(c: ItemCell, inside: bool) -> void:
		if inside and c.item != null:
			_show(c.item))
	return cell


func _grid(into: Array[ItemCell], on_click: Callable) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 2)
	grid.add_theme_constant_override("v_separation", 2)
	for i in TradeDeal.MAX_ITEMS:
		var cell := _cell(on_click)
		grid.add_child(cell)
		into.append(cell)
	return grid


func _show(item: Item) -> void:
	if item != null:
		_detail.text = ItemTooltip.build_text(item, character, character != null and ItemTooltip.wants_compare(item))


func _say(text: String) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", UiStyle.WARN)


func _on_bag_clicked(cell: ItemCell) -> void:
	if cell.item == null or net == null:
		return
	_show(cell.item)
	var problem := net.toggle(cell.item)
	refresh()
	if problem != "":
		_say(problem)


func _on_mine_clicked(cell: ItemCell) -> void:
	if cell.item == null or net == null:
		return
	_show(cell.item)
	net.toggle(cell.item)
	refresh()


func _on_accept() -> void:
	if net != null and net.in_deal():
		net.accept(not i_accepted())


func i_accepted() -> bool:
	return net != null and net.in_deal() and bool(net.deal["accepted"].get(net.session.my_id(), false))


func they_accepted() -> bool:
	return net != null and net.in_deal() and bool(net.deal["accepted"].get(net.partner(), false))


func _on_updated(view: Dictionary) -> void:
	_lock = float(view.get("lock", 0.0))
	_their_items = []
	if net.db != null:
		for d in view["offers"].get(net.partner(), []):
			var item := Item.from_dict(d, net.db)
			if item != null:
				_their_items.append(item)
	refresh()


func refresh() -> void:
	if net == null or character == null:
		return
	# Lo que ya no está en mi bolsa deja de estar ofrecido.
	for it in net.my_offer.duplicate():
		if character.inventory.bag.find(it) == -1:
			net.toggle(it)
	for i in _mine.size():
		_mine[i].set_item(net.my_offer[i] if i < net.my_offer.size() else null)
	for i in _theirs.size():
		_theirs[i].set_item(_their_items[i] if i < _their_items.size() else null)
	for i in _bag.size():
		var it: Item = character.inventory.bag[i]
		_bag[i].set_item(it)
		_bag[i].selected = it != null and net.my_offer.has(it)
		_bag[i].queue_redraw()
	_mine_title.text = "Tú ofreces" + ("   ✔ aceptado" if i_accepted() else "")
	_their_title.text = "%s ofrece" % other_name + ("   ✔ aceptado" if they_accepted() else "")
	_refresh_status()


func _refresh_status() -> void:
	if net == null or not net.in_deal():
		return
	var view := net.deal.duplicate()
	view["lock"] = _lock
	_status.text = TradeDeal.status_text(view, net.session.my_id(), other_name)
	_status.add_theme_color_override("font_color", UiStyle.WARN if _lock > 0.0 and bool(view.get("late", false)) else UiStyle.TEXT)
	_accept.disabled = _lock > 0.0
	_accept.text = "Quitar mi «Aceptar»" if i_accepted() else ("Aceptar · %d" % ceili(_lock) if _lock > 0.0 and bool(view.get("late", false)) else "Aceptar")


func _process(delta: float) -> void:
	super(delta)
	if _lock > 0.0:
		_lock = maxf(0.0, _lock - delta)
		_refresh_status()
