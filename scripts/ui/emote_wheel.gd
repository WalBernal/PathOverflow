class_name EmoteWheel
extends Control
## Rueda de gestos y señales (T252). Ocho gestos en círculo y, debajo, las tres señales
## para el suelo. Se abre con la tecla G, con el botón «Gestos» del grupo o, con el dedo,
## manteniendo pulsado sobre tu propio personaje. Tocar un gesto lo hace y cierra; tocar
## fuera o Esc cierra sin hacer nada. Solo existe con una partida abierta.

## Eligió un gesto (índice de Emotes.LIST) o una señal (índice de Emotes.PINGS).
signal emote_chosen(index: int)
signal ping_chosen(index: int)

const RADIUS := 168.0
const BUTTON := Vector2(190, 52)
const HOLD_TIME := 0.45
const HOLD_RADIUS := 46.0

## ¿Se puede abrir ahora? (Hay sesión y no hay otra ventana encima.)
var can_open := Callable()
## Dónde está mi personaje en la pantalla: func() -> Vector2 (para el toque mantenido).
var player_screen_pos := Callable()

var _dim: ColorRect
var _hold := -1.0
var _hold_at := Vector2.ZERO
var _buttons: Array[Button] = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.45)
	_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dim.visible = false
	_dim.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			close())
	add_child(_dim)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in Emotes.LIST.size():
		var e: Dictionary = Emotes.LIST[i]
		_dim.add_child(_make(String(e["text"]), Color(String(e["color"])), func() -> void: _pick_emote(i)))
	for i in Emotes.PINGS.size():
		var p: Dictionary = Emotes.PINGS[i]
		_dim.add_child(_make("Señal: " + String(p["text"]), Color(String(p["color"])), func() -> void: _pick_ping(i)))


func _make(text: String, color: Color, callback: Callable) -> Button:
	var b := UiStyle.button(text, callback, 0)
	b.custom_minimum_size = BUTTON
	b.size = BUTTON
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_color_override("font_color", color.lightened(0.35))
	b.clip_text = true
	# Fondo opaco y borde del color del gesto: se lee encima del mundo.
	for state in ["normal", "hover", "pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color(UiStyle.PANEL, 0.96) if state == "normal" else Color(UiStyle.PANEL.lightened(0.12), 0.98)
		style.border_color = Color(color, 0.85 if state == "normal" else 1.0)
		style.set_border_width_all(2)
		style.set_corner_radius_all(8)
		b.add_theme_stylebox_override(state, style)
	_buttons.append(b)
	return b


func is_open() -> bool:
	return _dim.visible


func open() -> void:
	if is_open() or (can_open.is_valid() and not can_open.call()):
		return
	_layout()
	_dim.visible = true
	Sfx.play("ui_open", -12.0, 1.3)


func close() -> void:
	_dim.visible = false


func toggle() -> void:
	if is_open():
		close()
	else:
		open()


## Los gestos en círculo alrededor del centro; las señales en una fila debajo. Todo
## dentro de la pantalla aunque sea baja.
func _layout() -> void:
	var view := size if size.x > 0.0 else get_viewport_rect().size
	var r := minf(RADIUS, view.y * 0.5 - BUTTON.y * 1.9)
	var center := Vector2(view.x * 0.5, view.y * 0.5 - BUTTON.y * 0.7)
	var n := Emotes.LIST.size()
	for i in n:
		var angle := -PI / 2.0 + TAU * float(i) / float(n)
		_buttons[i].position = center + Vector2(cos(angle) * r * 1.55, sin(angle) * r) - BUTTON / 2.0
	var pings := Emotes.PINGS.size()
	var total := pings * BUTTON.x + (pings - 1) * 12.0
	for i in pings:
		_buttons[n + i].position = Vector2(center.x - total / 2.0 + i * (BUTTON.x + 12.0), center.y + r + BUTTON.y * 0.9)


## Dónde quedó cada botón (para comprobar que caben y no se pisan).
func button_rects() -> Array:
	return _buttons.map(func(b: Button) -> Rect2: return Rect2(b.position, b.size))


func _pick_emote(index: int) -> void:
	close()
	emote_chosen.emit(index)


func _pick_ping(index: int) -> void:
	close()
	ping_chosen.emit(index)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G and not UiStyle.typing():
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open() and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


## Con el dedo: mantener pulsado sobre tu personaje abre la rueda.
func _input(event: InputEvent) -> void:
	if is_open() or not player_screen_pos.is_valid():
		return
	var touch := event as InputEventScreenTouch
	if touch != null:
		if touch.pressed and touch.position.distance_to(player_screen_pos.call()) <= HOLD_RADIUS:
			_hold = 0.0
			_hold_at = touch.position
		else:
			_hold = -1.0
	var drag := event as InputEventScreenDrag
	if drag != null and _hold >= 0.0 and drag.position.distance_to(_hold_at) > 18.0:
		_hold = -1.0


func _process(delta: float) -> void:
	if _hold >= 0.0:
		_hold += delta
		if _hold >= HOLD_TIME:
			_hold = -1.0
			open()
