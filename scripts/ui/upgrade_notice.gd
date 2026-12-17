extends Control
## Aviso «Es mejor» (T290): al recoger una pieza de equipo que mejora lo que llevas, un
## botón pequeño con la flecha verde y lo que cambia; tocarlo la equipa sin abrir el
## inventario y deja la vieja en la mochila. Se va solo a los SHOW_TIME segundos y espera si
## estás rodeado de enemigos. Al lado, «Recogidos»: los últimos RECENT objetos de equipo que
## cogiste, con la misma flecha, a un toque.

## Se equipó algo desde aquí (el tutorial lo cuenta).
signal equipped

const ItemUpgrade := preload("res://scripts/items/item_upgrade.gd")
const SHOW_TIME := 8.0
const RECENT := 10
const UP := Color("6fd36b")
const WIDTH := 330.0

var character: CharacterData
var player: Player
## Dónde anotar «Equipado: …» (el registro de sucesos); opcional.
var log_line: Callable
## true mientras algo tapa el juego (ventana, escena, pausa): el aviso espera.
var hidden_by: Callable = func() -> bool: return false

var _item: Item
var _slot := ""
var _left := 0.0
var _recent: Array[Item] = []
var _button: Button
var _list_button: Button
var _list: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiStyle.make_theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_button = UiStyle.button("", equip_now, WIDTH)
	_button.custom_minimum_size.y = 58.0
	_button.add_theme_font_size_override("font_size", 14)
	_button.add_theme_color_override("font_color", UP.lightened(0.25))
	_button.visible = false
	add_child(_button)
	_list_button = UiStyle.button("Recogidos", toggle_list, 110.0)
	_list_button.custom_minimum_size.y = 58.0
	_list_button.add_theme_font_size_override("font_size", 13)
	_list_button.visible = false
	add_child(_list_button)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 4)
	_list.visible = false
	add_child(_list)
	if character != null:   # vender, tirar o equipar por otro lado también la pone al día
		character.inventory.changed.connect(func() -> void:
			if _list.visible:
				_fill_list())


## Se acaba de recoger `item`: se apunta en «Recogidos» y, si mejora lo puesto, sale el aviso.
func notify(item: Item) -> void:
	if item == null or character == null or not item.is_equipment() or not character.inventory.bag.has(item):
		return
	_recent.erase(item)
	_recent.push_front(item)
	if _recent.size() > RECENT:
		_recent.resize(RECENT)
	var verdict := ItemUpgrade.evaluate(item, character)
	if not bool(verdict["better"]):
		return
	_item = item
	_slot = String(verdict["slot"])
	_left = SHOW_TIME
	_button.text = "▲ Es mejor: %s\n%s  ·  toca para equipar" % [item.display_name(), "  ".join(verdict["lines"])]


## El objeto del aviso que hay a la vista (o null).
func current() -> Item:
	return _item if _left > 0.0 else null


func recent() -> Array[Item]:
	return _recent


func equip_now() -> void:
	if _item != null:
		_equip(_item, _slot)
	_item = null
	_left = 0.0


func _equip(item: Item, slot: String) -> void:
	if ItemUpgrade.equip(item, character, slot):
		_recent.erase(item)
		equipped.emit()
		if log_line.is_valid():
			log_line.call("Equipado: %s" % item.display_name(), Rarity.item_color(item.rarity))
	if _list.visible:
		_fill_list()


func toggle_list() -> void:
	_list.visible = not _list.visible
	if _list.visible:
		_fill_list()


func _fill_list() -> void:
	for c in _list.get_children():
		_list.remove_child(c)   # ya: si no, la cuenta de abajo aún los veía y quedaba la caja vacía (T322)
		c.queue_free()
	for item in _recent:
		if not character.inventory.bag.has(item):
			continue
		var verdict := ItemUpgrade.evaluate(item, character)
		var better := bool(verdict["better"])
		var row := UiStyle.button("%s %s   %s" % ["▲" if better else "=", item.display_name(), "  ".join(verdict["lines"])],
			_equip.bind(item, String(verdict["slot"])), WIDTH + 122.0)
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_theme_font_size_override("font_size", 13)
		row.add_theme_color_override("font_color", UP.lightened(0.25) if better else UiStyle.MUTED)
		row.disabled = not character.can_equip(item)
		_list.add_child(row)
	if _list.get_child_count() == 0:
		_list.add_child(UiStyle.label("Nada de equipo recogido que siga en la mochila.", 13, UiStyle.MUTED))
	_list.reset_size()   # si no, conserva el alto de cuando tenía más


func _process(delta: float) -> void:
	var blocked: bool = hidden_by.call()
	# Rodeado de enemigos (la marca de T285), el aviso espera sin gastar su tiempo.
	var busy := player != null and is_instance_valid(player) and bool(player.get("_crowded"))
	if _left > 0.0 and not blocked and not busy:
		_left -= delta
		if _left <= 0.0 or _item == null or not character.inventory.bag.has(_item):
			_item = null
			_left = 0.0
	_button.visible = _left > 0.0 and not blocked and not busy
	var pending := false
	for item in _recent:
		if character.inventory.bag.has(item):
			pending = true
			break
	_list_button.visible = pending and not blocked and not busy
	if not _list_button.visible:
		_list.visible = false
	# Abajo, centrado encima de las pociones: sin pisar el joystick, el menú ni las habilidades.
	var total_w := WIDTH + 122.0
	var y := size.y - (158.0 if Touch.shown() else 230.0)
	var x := clampf((size.x - total_w) * 0.5 - (36.0 if Touch.shown() else 0.0), 14.0, maxf(14.0, size.x - total_w - 14.0))
	_list_button.position = Vector2(x, y)
	_button.position = Vector2(x + 122.0, y)
	_list.position = Vector2(x, y - 8.0 - _list.size.y)
