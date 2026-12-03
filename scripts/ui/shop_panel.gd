class_name ShopPanel
extends PanelContainer
## Tienda de un comerciante, como escena (T71). Nacho abre la gabardina: las placas,
## la RAM y las pociones cuelgan de ganchos en el forro, la oferta del día va en el
## bolsillo de dentro y el contrabando en un bolsillo secreto que se abre aparte;
## suelta frases sarcásticas al entrar, al mirar, al comprar o vender. Aída
## (vendor "aida") usa el mismo marco con su puesto ordenado, sin gabardina.
## Click en un artículo: comprarlo (va a la bolsa). Filtros por tipo y por
## atributo. Arrastrar un objeto de la bolsa a "Vender" lo vende; los botones de
## lote venden de golpe el equipo normal o mágico; lo último vendido se puede
## recomprar por lo mismo que pagó el comerciante. Se abre junto al inventario.

signal message(text: String)
signal close_requested
signal refresh_requested

const CELL := 54.0
const TOUCH_CELL := 64.0
const COLUMNS := 6


static func cell_size() -> float:
	return TOUCH_CELL if Touch.shown() else CELL
const BUYBACK_SIZE := 5
const FILTERS := ["todo", "str", "dex", "int", "ram", "flask"]
const FILTER_NAMES := {"todo": "Todo", "str": "Placas FUE", "dex": "Placas DES", "int": "Placas INT", "ram": "RAM", "flask": "Pociones"}
## Tono de la voz de cada comerciante (el de npcs.json).
const VOICE_PITCH := {"nacho": 0.95, "aida": 0.9}
const VENDOR_TITLES := {
	"nacho": ["Nacho · La gabardina", "Hardware «original» del nivel de tu personaje  ·  I o Esc para cerrar"],
	"aida": ["Aída · Puesto de equipo", "Equipo revisado del nivel de tu personaje  ·  I o Esc para cerrar"],
}
## Entre dos frases al pasar el ratón, al menos esto (ms): que no hable sin parar.
const HOVER_LINE_GAP_MS := 4000

var character: CharacterData
var stock: Array[Item] = []
## "nacho" (gabardina) o "aida" (puesto de equipo).
var vendor := "nacho"
## Renovaciones hechas desde que entraste a la zona (las pone World: suben el precio).
var refreshes := 0
var filter := "todo"
## El bolsillo del contrabando: cerrado hasta que lo abres (se cierra al volver).
var contraband_open := false
## Lo último vendido, para recomprarlo: [{item, price}] (lo más reciente primero).
var buyback: Array[Dictionary] = []
## Lo último que dijo el comerciante.
var last_line := ""
var _tooltip: ItemTooltip
var _header_holder: VBoxContainer
var _art: ShopVendorArt
var _speech: Label
var _lining: PanelContainer
var _lining_caption: Label
var _grid: GridContainer
var _pockets_box: VBoxContainer
var _special: HBoxContainer
var _buyback_row: HBoxContainer
var _filter_row: HFlowContainer
var _tokens_label: Label
var _hint: Label
var _sell_cell: ItemCell
var _refresh_button: Button
var _bulk_normal: Button
var _bulk_magic: Button
var _bulk_junk: Button
## Barra de confirmación en un toque para móvil (T299): evita depender de arrastrar o comprar por error.
var _touch_bar: PanelContainer
var _touch_bar_label: Label
var _touch_bar_action: Button
var _pending_touch: Dictionary = {}   # {kind: "shop"|"buyback"|"sell", index: int}
## Ayuda bajo «Vender», con el gesto de marcar del control que usas (T213).
var _sell_help: Label
var _scroll: ScrollContainer
var _seen_refreshes := 0
var _shown := false
var _last_hover_ms := -100000


func setup(p_character: CharacterData, tooltip: ItemTooltip) -> void:
	character = p_character
	_tooltip = tooltip
	character.tokens_changed.connect(func(_t: int) -> void: _refresh_header())
	character.inventory.changed.connect(_refresh_header)


func _ready() -> void:
	theme = UiStyle.make_theme()
	UiStyle.decorate_window(self)
	visible = false
	var last: String = String(UiStyle.remembered("shop_filter", "todo"))
	filter = last if last in FILTERS else "todo"   # el último filtro (T82)
	visibility_changed.connect(func() -> void:
		if not visible:
			_check_closed.call_deferred())
	var outer := VBoxContainer.new()
	add_child(outer)
	_header_holder = VBoxContainer.new()
	outer.add_child(_header_holder)
	# El resto, en un desplazamiento que cabe en la pantalla (interfaz al 160 %).
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(_scroll)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_scroll.add_child(box)

	# Arriba: el comerciante con su bocadillo a la izquierda, la mercancía a la derecha.
	var scene := HBoxContainer.new()
	scene.add_theme_constant_override("separation", 10)
	box.add_child(scene)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	scene.add_child(left)
	_art = ShopVendorArt.new()
	left.add_child(_art)
	var bubble := PanelContainer.new()
	bubble.add_theme_stylebox_override("panel", _bubble_style())
	left.add_child(bubble)
	_speech = UiStyle.label("", 12, Color("2a2420"))
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech.custom_minimum_size = Vector2(ShopVendorArt.GRID.x * ShopVendorArt.PX - 16.0, 0)
	bubble.add_child(_speech)

	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	scene.add_child(right)
	_tokens_label = UiStyle.label("", 18, Economy.COLOR)
	right.add_child(_tokens_label)
	_filter_row = HFlowContainer.new()
	_filter_row.add_theme_constant_override("h_separation", 6)
	_filter_row.add_theme_constant_override("v_separation", 6)
	right.add_child(_filter_row)
	for f in FILTERS:
		var b := UiStyle.button(FILTER_NAMES[f], _set_filter.bind(f), 0)
		b.toggle_mode = true
		_filter_row.add_child(b)
	# Barra táctil de acción en un toque (T299): Comprar / Recomprar / Vender sin drag & drop.
	_touch_bar = PanelContainer.new()
	_touch_bar.visible = false
	_touch_bar.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.ACCENT))
	right.add_child(_touch_bar)
	var tb_row := HBoxContainer.new()
	tb_row.add_theme_constant_override("separation", 8)
	_touch_bar.add_child(tb_row)
	_touch_bar_label = UiStyle.label("", 13, UiStyle.TEXT)
	_touch_bar_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_touch_bar_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tb_row.add_child(_touch_bar_label)
	_touch_bar_action = UiStyle.button("Confirmar", _confirm_touch_action, 150)
	_touch_bar_action.custom_minimum_size.y = 46
	tb_row.add_child(_touch_bar_action)
	var tb_cancel := UiStyle.button("✕", _clear_touch_action, 44)
	tb_cancel.custom_minimum_size.y = 46
	tb_row.add_child(tb_cancel)
	_lining = PanelContainer.new()
	right.add_child(_lining)
	var lining_box := VBoxContainer.new()
	lining_box.add_theme_constant_override("separation", 4)
	_lining.add_child(lining_box)
	_lining_caption = UiStyle.label("", 12, UiStyle.MUTED)
	lining_box.add_child(_lining_caption)
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 2)
	lining_box.add_child(_grid)
	_pockets_box = VBoxContainer.new()
	lining_box.add_child(_pockets_box)
	_special = HBoxContainer.new()
	_special.add_theme_constant_override("separation", 14)
	_pockets_box.add_child(_special)

	box.add_child(UiStyle.section_header("Vender"))
	var sell_row := HBoxContainer.new()
	sell_row.add_theme_constant_override("separation", 8)
	box.add_child(sell_row)
	_sell_cell = ItemCell.new()
	_sell_cell.location = {"kind": "sell"}
	_sell_cell.placeholder = "Vender"
	_sell_cell.custom_minimum_size = Vector2(CELL, CELL)
	_sell_cell.dropped.connect(_on_sell_dropped)
	sell_row.add_child(_sell_cell)
	var bulk := VBoxContainer.new()
	bulk.add_theme_constant_override("separation", 6)
	sell_row.add_child(bulk)
	_bulk_junk = UiStyle.button("", sell_junk, 260)
	_bulk_normal = UiStyle.button("", sell_bulk.bind(Rarity.Item.NORMAL), 260)
	_bulk_magic = UiStyle.button("", sell_bulk.bind(Rarity.Item.MAGIC), 260)
	bulk.add_child(_bulk_junk)
	bulk.add_child(_bulk_normal)
	bulk.add_child(_bulk_magic)
	_sell_help = UiStyle.label("", 12, UiStyle.MUTED)
	box.add_child(_sell_help)
	box.add_child(UiStyle.section_header("Recomprar"))
	_buyback_row = HBoxContainer.new()
	_buyback_row.add_theme_constant_override("separation", 6)
	box.add_child(_buyback_row)

	_refresh_button = UiStyle.button("", func() -> void: refresh_requested.emit(), 300)
	_refresh_button.tooltip_text = "Nacho saca otra caja de la bodega. Cada caja cuesta más (hasta que cambies de zona).\nLa mercancía también cambia al subir de nivel."
	box.add_child(_refresh_button)
	_hint = UiStyle.label("Click en un artículo para comprarlo.", 12, UiStyle.MUTED)
	box.add_child(_hint)
	_apply_vendor()


static func refresh_cost(level: int, refreshes_done := 0) -> int:
	return Economy.refresh_cost(level, refreshes_done)


## Abre la tienda de `p_vendor`. Si es la misma de Nacho con una renovación más,
## no vuelve a saludar: comenta la caja nueva.
func open(p_stock: Array[Item], p_vendor := "nacho") -> void:
	var refreshed := p_vendor == vendor and refreshes > _seen_refreshes
	_seen_refreshes = refreshes
	stock = p_stock
	if p_vendor != vendor:
		vendor = p_vendor
		_apply_vendor()
	contraband_open = false
	visible = true
	_shown = true
	_rebuild()
	_art.play_open()
	say("refresh" if refreshed else "enter")


## El comerciante dice una frase del momento `event` (ShopLines): bocadillo, boca y voz.
func say(event: String) -> String:
	var text := ShopLines.pick(vendor, event)
	if text == "":
		return ""
	last_line = text
	if _speech:
		_speech.text = "«%s»" % text
	if _art:
		_art.talk(clampf(text.length() * 0.035, 0.5, 1.6))
	Barks.play(Barks.kind_for(text, event == "enter"), float(VOICE_PITCH.get(vendor, 1.0)))
	return text


## Título, colores del forro (o de la mesa) y lo que solo tiene Nacho.
func _apply_vendor() -> void:
	if _header_holder == null:
		return
	for c in _header_holder.get_children():
		_header_holder.remove_child(c)
		c.queue_free()
	var titles: Array = VENDOR_TITLES.get(vendor, VENDOR_TITLES["nacho"])
	_header_holder.add_child(UiStyle.window_header(titles[0], titles[1], func() -> void: close_requested.emit()))
	var nacho := vendor == "nacho"
	_art.vendor = vendor
	_art.queue_redraw()
	_filter_row.visible = nacho
	_pockets_box.visible = nacho
	_refresh_button.visible = nacho
	_lining.add_theme_stylebox_override("panel", lining_style(vendor))
	_lining_caption.text = "El forro: todo cuelga de un gancho" if nacho else "Sobre la mesa, por orden"
	_lining_caption.add_theme_color_override("font_color", Color("c9a7d0") if nacho else Color("a8c9a0"))


## Forro de la gabardina (morado con el borde del abrigo) o tapete del puesto de Aída.
static func lining_style(p_vendor: String) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	var nacho := p_vendor != "aida"
	sb.bg_color = ShopVendorArt.LINING if nacho else ShopVendorArt.FELT
	sb.border_color = ShopVendorArt.COAT if nacho else ShopVendorArt.WOOD
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(8 if nacho else 2)
	sb.set_content_margin_all(10)
	return sb


static func _pocket_style(open_pocket: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ShopVendorArt.LINING_DARK
	sb.border_color = ShopVendorArt.COAT_LIGHT if open_pocket else ShopVendorArt.COAT_DARK
	sb.set_border_width_all(2)
	sb.border_width_top = 4   # el dobladillo del bolsillo
	sb.corner_radius_bottom_left = 14
	sb.corner_radius_bottom_right = 14
	sb.set_content_margin_all(6)
	return sb


static func _bubble_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("efe6d2")
	sb.border_color = Color("2a2420")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(6)
	return sb


## ¿El artículo pasa el filtro activo?
static func passes_filter(item: Item, f: String) -> bool:
	if item == null:
		return f == "todo"
	match f:
		"str", "dex", "int":
			return item is Motherboard and String((item as Motherboard).skill_def.get("attribute", "")) == f
		"ram":
			return item is RamModule
		"flask":
			return item is Flask
	return true


func _set_filter(f: String) -> void:
	filter = f
	UiStyle.remember("shop_filter", f)   # se abre con el último filtro (T82)
	_rebuild()


## Abre el bolsillo secreto del contrabando.
func open_contraband() -> void:
	if contraband_open:
		return
	contraband_open = true
	ShopVendorArt.play_cloth(true)
	say("pocket")
	_rebuild()


func _rebuild() -> void:
	_clear_touch_action()
	var touch := Touch.shown()
	var side := cell_size()
	if _sell_cell:
		_sell_cell.custom_minimum_size = Vector2(side, side)
	for row in [_grid, _special, _buyback_row]:
		for c in row.get_children():
			row.remove_child(c)
			c.queue_free()
	var f := filter if vendor == "nacho" else "todo"
	for k in _filter_row.get_child_count():
		var fb := _filter_row.get_child(k) as Button
		fb.button_pressed = FILTERS[k] == f
		fb.custom_minimum_size.y = 44.0 if touch else 0.0
	for btn in [_bulk_junk, _bulk_normal, _bulk_magic, _refresh_button]:
		if btn:
			btn.custom_minimum_size.y = 44.0 if touch else 0.0
	for i in stock.size():
		var tag := Economy.shop_tag(stock[i])
		if tag == Economy.TAG_DEAL:
			_special.add_child(_pocket(_stock_cell(i, "Oferta del día", Color("6fd36b")), "Bolsillo de dentro", true))
		elif tag == Economy.TAG_CONTRABAND:
			if contraband_open:
				_special.add_child(_pocket(_stock_cell(i, "Contrabando", Color("e06c6c")), "Bolsillo secreto", true))
			else:
				var b := UiStyle.button("Abrir el bolsillo secreto", open_contraband, 0)
				b.custom_minimum_size.y = 44.0 if touch else 0.0
				b.tooltip_text = "Nacho mira a los lados antes de enseñarlo."
				_special.add_child(_pocket(b, "Bolsillo secreto (cerrado)", false))
		elif passes_filter(stock[i], f) and stock[i] != null:
			_grid.add_child(_stock_cell(i))
	for k in buyback.size():
		var cell := ItemCell.new()
		cell.location = {"kind": "buyback", "index": k}
		cell.custom_minimum_size = Vector2(side, side)
		cell.show_skill_icon = true
		cell.set_item(buyback[k]["item"])
		cell.clicked.connect(_on_buyback_clicked)
		cell.hovered.connect(_on_item_hovered)
		_buyback_row.add_child(cell)
	if buyback.is_empty():
		_buyback_row.add_child(UiStyle.label("Nada todavía.", 12, UiStyle.MUTED))
	_refresh_header()
	_fit_height.call_deferred()


func _pocket(content: Control, caption: String, open_pocket: bool) -> Control:
	var pocket := PanelContainer.new()
	pocket.add_theme_stylebox_override("panel", _pocket_style(open_pocket))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	pocket.add_child(col)
	col.add_child(UiStyle.label(caption, 11, Color("c9a7d0")))
	col.add_child(content)
	return pocket


## Alto del desplazamiento: todo el contenido si cabe; si no, lo que quepa en pantalla.
func _fit_height() -> void:
	if _scroll == null or not is_inside_tree():
		return
	var content := (_scroll.get_child(0) as Control).get_combined_minimum_size()
	var scale_y := get_global_transform().get_scale().y
	var room := get_viewport_rect().size.y / maxf(0.1, scale_y) - position.y - 120.0   # cabecera y márgenes
	_scroll.custom_minimum_size = Vector2(content.x + 12.0, clampf(content.y, 160.0, maxf(160.0, room)))


func _stock_cell(i: int, caption := "", caption_color := UiStyle.MUTED) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	if caption != "":
		col.add_child(UiStyle.label(caption, 11, caption_color))
	elif vendor == "nacho":
		col.add_child(_hook())
	var side := cell_size()
	var cell := ItemCell.new()
	cell.location = {"kind": "shop", "index": i}
	cell.custom_minimum_size = Vector2(side, side)
	cell.show_skill_icon = true
	cell.set_item(stock[i])
	cell.clicked.connect(_on_item_clicked)
	cell.hovered.connect(_on_item_hovered)
	col.add_child(cell)
	var price := UiStyle.label("—" if stock[i] == null else "%d" % Economy.shop_price(stock[i]), 12, Economy.COLOR)
	price.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(price)
	return col


## Un gancho de metal del forro, encima de cada artículo.
static func _hook() -> Control:
	var side := cell_size()
	var c := Control.new()
	c.custom_minimum_size = Vector2(side, 10)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void:
		var x := side * 0.5
		c.draw_line(Vector2(x, 0), Vector2(x, 5), Color("9a9aa8"), 2.0)
		c.draw_arc(Vector2(x - 3, 5), 3.0, 0.0, PI, 6, Color("9a9aa8"), 2.0))
	return c


func _refresh_header() -> void:
	if character == null or _tokens_label == null:
		return
	_tokens_label.text = "%s: %d" % [Economy.CURRENCY, character.tokens]
	_refresh_button.text = "Otra caja de la bodega (%d %s)" % [refresh_cost(character.level, refreshes), Economy.CURRENCY.to_lower()]
	var normal := Economy.bulk_sell(character.inventory, Rarity.Item.NORMAL)
	var magic := Economy.bulk_sell(character.inventory, Rarity.Item.MAGIC)
	_bulk_normal.text = "Vender el equipo normal (%d · %d)" % [normal[0].size(), normal[1]]
	_bulk_magic.text = "Vender normal y mágico (%d · %d)" % [magic[0].size(), magic[1]]
	_bulk_normal.disabled = normal[0].is_empty()
	_bulk_magic.disabled = magic[0].is_empty()
	var junk := Economy.junk_sell(character.inventory)
	_bulk_junk.text = "Vender lo marcado como basura (%d · %d)" % [junk[0].size(), junk[1]]
	_bulk_junk.disabled = junk[0].is_empty()
	# T213: la ayuda dice el gesto de lo que usas (ratón, dedo o mando).
	var gesture := InventoryPanel.mark_gesture()
	_bulk_junk.tooltip_text = "%s en la bolsa: basura → bloqueado → sin marca.\nLo bloqueado no se vende ni se tira (tampoco con los botones de lote)." % gesture
	_sell_help.text = "Arrastra aquí un objeto de la bolsa. Se paga el %d%% de lo que vale.\n%s en la bolsa: basura → bloqueado → sin marca. Lo bloqueado no se vende." % [
		int(Economy.SELL_FRACTION * 100), gesture]


## Si pasas del ratón al mando (o al dedo) con la tienda abierta, la ayuda lo sigue (T213).
func _process(_delta: float) -> void:
	if visible and _sell_help and character and not _sell_help.text.contains("\n%s en la bolsa" % InventoryPanel.mark_gesture()):
		_refresh_header()


## Compra el artículo `i` del puesto. Devuelve si se compró.
func buy(i: int) -> bool:
	var item := stock[i]
	if item == null:
		return false
	var price := Economy.shop_price(item)
	if character.inventory.free_bag_index() == -1:
		message.emit("Inventario lleno. Como tu backlog.")
		say("full")
		return false
	if not character.spend_tokens(price):
		message.emit("Te faltan %d tokens." % (price - character.tokens))
		say("broke")
		return false
	item.remove_meta("shop_tag")
	character.inventory.add_item(item)
	stock[i] = null
	Sfx.play("ui_buy")
	message.emit("Compraste %s por %d tokens." % [item.display_name(), price])
	say("buy")
	if _tooltip:
		_tooltip.hide()
	_rebuild()
	return true


func _on_item_clicked(cell: ItemCell, button: MouseButton) -> void:
	if button != MOUSE_BUTTON_LEFT or cell.item == null:
		return
	var idx := int(cell.location["index"])
	if Touch.shown():
		var price := Economy.shop_price(cell.item)
		_show_touch_action("shop", idx, "%s" % cell.item.display_name(), "Comprar · %d" % price, price > character.tokens)
		_on_item_hovered(cell, true)
		return
	buy(idx)


func _on_buyback_clicked(cell: ItemCell, button: MouseButton) -> void:
	if button != MOUSE_BUTTON_LEFT or cell.item == null:
		return
	var k: int = cell.location["index"]
	if Touch.shown():
		var entry_t: Dictionary = buyback[k]
		var p_t := int(entry_t["price"])
		_show_touch_action("buyback", k, (entry_t["item"] as Item).display_name(), "Recomprar · %d" % p_t, p_t > character.tokens)
		_on_item_hovered(cell, true)
		return
	_buyback_at(k)


func _buyback_at(k: int) -> bool:
	if k < 0 or k >= buyback.size():
		return false
	var entry: Dictionary = buyback[k]
	if character.inventory.free_bag_index() == -1:
		message.emit("Inventario lleno. Como tu backlog.")
		say("full")
		return false
	if not character.spend_tokens(int(entry["price"])):
		message.emit("Para recomprarlo te faltan %d tokens." % (int(entry["price"]) - character.tokens))
		say("broke")
		return false
	character.inventory.add_item(entry["item"])
	buyback.remove_at(k)
	Sfx.play("ui_buy")
	message.emit("Recompraste %s." % (entry["item"] as Item).display_name())
	say("buyback")
	if _tooltip:
		_tooltip.hide()
	_rebuild()
	return true


## Selecciona un objeto de la bolsa para venderlo en un toque desde móvil (T299).
func select_bag_for_sell(bag_index: int) -> void:
	if character == null or bag_index < 0 or bag_index >= character.inventory.bag.size():
		return
	var item: Item = character.inventory.bag[bag_index]
	if item == null:
		return
	if item is KeyItem:
		message.emit("Eso no se vende: lo vas a necesitar.")
		return
	if item.locked:
		message.emit("Está bloqueado. Quítale el candado si de verdad lo quieres vender.")
		return
	var val := Economy.sell_price(item)
	_show_touch_action("sell", bag_index, item.display_name(), "Vender · +%d" % val, false)


func _show_touch_action(kind: String, index: int, item_name: String, btn_text: String, disabled: bool) -> void:
	_pending_touch = {"kind": kind, "index": index}
	if _touch_bar == null:
		return
	_touch_bar_label.text = item_name
	_touch_bar_action.text = btn_text
	_touch_bar_action.disabled = disabled
	_touch_bar.visible = true
	_fit_height.call_deferred()


func _clear_touch_action() -> void:
	_pending_touch = {}
	if _touch_bar:
		_touch_bar.visible = false


func _confirm_touch_action() -> void:
	if _pending_touch.is_empty():
		return
	var kind := String(_pending_touch["kind"])
	var idx := int(_pending_touch["index"])
	_clear_touch_action()
	match kind:
		"shop":
			buy(idx)
		"buyback":
			_buyback_at(idx)
		"sell":
			sell_bag_index(idx)


func _on_item_hovered(cell: ItemCell, inside: bool) -> void:
	if not inside or cell.item == null:
		_tooltip.hide()
		_hint.text = "Click en un artículo para comprarlo."
		return
	_tooltip.show_item(cell.item, character, ItemTooltip.wants_compare(cell.item))
	var price := Economy.shop_price(cell.item) if cell.location.get("kind", "") == "shop" else int(buyback[int(cell.location["index"])]["price"])
	var owned := owned_board_level(character, cell.item)
	_hint.text = "Click: comprar por %d tokens%s%s" % [price, "" if price <= character.tokens else "  (no te alcanza)",
		"  ·  ya la tienes (placa nv %d)" % owned if owned > 0 else ""]
	var now := Time.get_ticks_msec()
	if now - _last_hover_ms >= HOVER_LINE_GAP_MS:
		_last_hover_ms = now
		match Economy.shop_tag(cell.item):
			Economy.TAG_DEAL:
				say("hover_deal")
			Economy.TAG_CONTRABAND:
				say("hover_contraband")
			_:
				if randf() < 0.5:
					say("hover")


## Si ya tienes una placa de la misma habilidad (equipada o en la bolsa), su nivel más alto; 0 si no.
static func owned_board_level(ch: CharacterData, item: Item) -> int:
	var board := item as Motherboard
	if board == null or ch == null:
		return 0
	var best := 0
	for group in [ch.inventory.boards, ch.inventory.bag]:
		for it in group:
			var b := it as Motherboard
			if b and String(b.skill_def.get("id", "")) == String(board.skill_def.get("id", "")):
				best = maxi(best, b.level)
	return best


func _on_sell_dropped(_target: ItemCell, payload: Dictionary) -> void:
	var from: Dictionary = payload.get("from", {})
	if from.get("kind", "") != "bag":
		message.emit("Solo se vende desde la bolsa. Quítatelo primero.")
		return
	sell_bag_index(int(from.get("index", -1)))


## Vende un objeto de la bolsa por índice (usado al arrastrar y en un toque móvil, T299).
func sell_bag_index(bag_index: int) -> bool:
	var from := {"kind": "bag", "index": bag_index}
	var item := ItemTransfer.get_at(character.inventory, from)
	if item == null:
		return false
	if item is KeyItem:
		message.emit("Eso no se vende: lo vas a necesitar.")
		return false
	if item.locked:
		message.emit("Está bloqueado. Quítale el candado (%s en la bolsa) si de verdad lo quieres vender." % InventoryPanel.gesture_in_sentence(InventoryPanel.mark_gesture()))
		return false
	var value := Economy.sell_price(item)
	ItemTransfer.take(character, from)
	character.add_tokens(value)
	_remember_sold(item, value)
	Sfx.play("coin")
	message.emit("Vendiste %s por %d tokens." % [item.display_name(), value])
	say("sell")
	if _tooltip:
		_tooltip.hide()
	_rebuild()
	return true


## Vende de golpe el equipo de la bolsa hasta `max_rarity` (normal o mágico).
func sell_bulk(max_rarity: int) -> int:
	var plan := Economy.bulk_sell(character.inventory, max_rarity)
	var indices: Array = plan[0]
	if indices.is_empty():
		return 0
	indices.sort()
	indices.reverse()   # de atrás adelante: los índices de la bolsa no se mueven
	for i in indices:
		var item: Item = character.inventory.bag[i]
		ItemTransfer.take(character, {"kind": "bag", "index": i})
		_remember_sold(item, Economy.sell_price(item))
	character.add_tokens(int(plan[1]))
	Sfx.play("coin")
	message.emit("Vendiste %d objetos por %d tokens." % [indices.size(), int(plan[1])])
	say("bulk")
	_rebuild()
	return int(plan[1])


## Vende de golpe lo marcado como basura (T79). Devuelve los tokens.
func sell_junk() -> int:
	var plan := Economy.junk_sell(character.inventory)
	var indices: Array = plan[0]
	if indices.is_empty():
		return 0
	indices.sort()
	indices.reverse()
	for i in indices:
		var item: Item = character.inventory.bag[i]
		ItemTransfer.take(character, {"kind": "bag", "index": i})
		item.junk = false   # si lo recompras, vuelve sin la marca
		_remember_sold(item, Economy.sell_price(item))
	character.add_tokens(int(plan[1]))
	Sfx.play("coin")
	message.emit("Vendiste %d objetos marcados por %d tokens." % [indices.size(), int(plan[1])])
	say("bulk")
	_rebuild()
	return int(plan[1])


func _remember_sold(item: Item, value: int) -> void:
	buyback.push_front({"item": item, "price": value})
	if buyback.size() > BUYBACK_SIZE:
		buyback.resize(BUYBACK_SIZE)


## Al cerrar de verdad (no al pasar de una tienda a otra en el mismo cuadro), Nacho se cierra la gabardina.
func _check_closed() -> void:
	if visible or not _shown:
		return
	_shown = false
	if vendor == "nacho":
		ShopVendorArt.play_cloth(false)
