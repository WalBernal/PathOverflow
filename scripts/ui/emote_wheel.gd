class_name EmoteWheel
extends Control
## Rueda de gestos, frases y señales (T252, T271). Ocho botones en círculo —los gestos o
## las frases rápidas, según la página— y, debajo, las tres señales para el suelo; en el
## centro, el botón que cambia de página. Se abre con la tecla G (gestos) o V (frases),
## con los botones «Gestos» y «Frases» del grupo o, con el dedo, manteniendo pulsado
## sobre tu propio personaje. Tocar una opción la hace y cierra; tocar fuera o Esc cierra
## sin hacer nada. Solo existe con una partida abierta.

## Eligió un gesto (índice de Emotes.LIST), una señal (Emotes.PINGS) o una frase (Chat.PHRASES).
signal emote_chosen(index: int)
signal ping_chosen(index: int)
signal phrase_chosen(index: int)

const RADIUS := 168.0
const BUTTON := Vector2(190, 52)
const HOLD_TIME := 0.45
const HOLD_RADIUS := 46.0

## ¿Se puede abrir ahora? (Hay sesión y no hay otra ventana encima.)
var can_open := Callable()
## Dónde está mi personaje en la pantalla: func() -> Vector2 (para el toque mantenido).
var player_screen_pos := Callable()
## La página a la vista: false = gestos, true = frases rápidas.
var phrases := false

var _dim: ColorRect
var _hold := -1.0
var _hold_at := Vector2.ZERO
var _buttons: Array[Button] = []
var _emote_buttons: Array[Button] = []
var _phrase_buttons: Array[Button] = []
var _ping_buttons: Array[Button] = []
var _switch: Button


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
		_emote_buttons.append(_make(String(e["text"]), Color(String(e["color"])), func() -> void: _pick_emote(i)))
	for i in Emotes.PINGS.size():
		var p: Dictionary = Emotes.PINGS[i]
		_ping_buttons.append(_make("Señal: " + String(p["text"]), Color(String(p["color"])), func() -> void: _pick_ping(i)))
	for i in Chat.PHRASES.size():
		var f: Dictionary = Chat.PHRASES[i]
		_phrase_buttons.append(_make(String(f["text"]), Color(String(f["color"])), func() -> void: _pick_phrase(i)))
	_switch = _make("", UiStyle.TEXT, func() -> void: show_page(not phrases))
	show_page(false)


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
	_dim.add_child(b)
	return b


## Enseña los gestos (false) o las frases rápidas (true).
func show_page(p_phrases: bool) -> void:
	phrases = p_phrases
	for b in _emote_buttons:
		b.visible = not phrases
	for b in _phrase_buttons:
		b.visible = phrases
	_switch.text = switch_text(phrases)


## Lo que dice el botón del centro: a qué página lleva.
static func switch_text(showing_phrases: bool) -> String:
	return "Ver gestos" if showing_phrases else "Ver frases"


func is_open() -> bool:
	return _dim.visible


func open(p_phrases := false) -> void:
	if is_open() or (can_open.is_valid() and not can_open.call()):
		return
	show_page(p_phrases)
	_layout()
	_dim.visible = true
	Sfx.play("ui_open", -12.0, 1.3)


func close() -> void:
	_dim.visible = false


## Abre en esa página; si ya está abierta en ella, cierra; si está en la otra, cambia.
func toggle(p_phrases := false) -> void:
	if not is_open():
		open(p_phrases)
	elif phrases == p_phrases:
		close()
	else:
		show_page(p_phrases)


## Las ocho opciones en círculo alrededor del centro (gestos y frases comparten sitio: solo
## se ve una página), el cambio de página en el centro y las señales en una fila debajo.
## Todo dentro de la pantalla aunque sea baja.
func _layout() -> void:
	var view := size if size.x > 0.0 else get_viewport_rect().size
	var r := minf(RADIUS, view.y * 0.5 - BUTTON.y * 1.9)
	var center := Vector2(view.x * 0.5, view.y * 0.5 - BUTTON.y * 0.7)
	for list: Array[Button] in [_emote_buttons, _phrase_buttons]:
		var n := list.size()
		for i in n:
			var angle := -PI / 2.0 + TAU * float(i) / float(n)
			list[i].position = center + Vector2(cos(angle) * r * 1.55, sin(angle) * r) - BUTTON / 2.0
	_switch.position = center - BUTTON / 2.0
	var pings := _ping_buttons.size()
	var total := pings * BUTTON.x + (pings - 1) * 12.0
	for i in pings:
		_ping_buttons[i].position = Vector2(center.x - total / 2.0 + i * (BUTTON.x + 12.0), center.y + r + BUTTON.y * 0.9)


## Dónde quedó cada botón de la página a la vista (para comprobar que caben y no se pisan).
func button_rects() -> Array:
	return _buttons.filter(func(b: Button) -> bool: return b.visible).map(func(b: Button) -> Rect2: return Rect2(b.position, b.size))


func _pick_emote(index: int) -> void:
	close()
	emote_chosen.emit(index)


func _pick_ping(index: int) -> void:
	close()
	ping_chosen.emit(index)


func _pick_phrase(index: int) -> void:
	close()
	phrase_chosen.emit(index)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode in [KEY_G, KEY_V] and not UiStyle.typing():
		toggle(event.physical_keycode == KEY_V)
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
			open(true)   # con el dedo, lo que más se usa: las frases
