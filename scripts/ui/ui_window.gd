class_name UiWindow
extends CanvasLayer
## Ventana emergente con el estilo del juego (T234; antes, AcceptDialog nativo: marco
## gris del sistema, otra letra y un «Cerrar» pequeño). La usan las ventanas de la pausa
## (logros, récords, controles, deuda técnica, archivos), el atlas, la mesa de crafteo y
## las de comparar y construcciones de la pantalla de habilidades.
## Tarjeta de `UiStyle.decorate_window` con su cabecera y una ✕ grande, fondo oscurecido
## que tapa lo de detrás, contenido con desplazamiento si no cabe y un «Cerrar» a la
## medida del dedo. Sigue el tamaño de interfaz, respeta la muesca y nunca se sale de la
## pantalla. Esc y Atrás de Android la cierran. Va por debajo de los avisos (UiModal).
##
## Para quien la hereda: `title`, `subtitle`, `set_content(control)` y las señales
## `close_requested` (cerrar) y `window_input` (cada tecla, antes que nadie).

signal close_requested
signal window_input(event: InputEvent)

const LAYER := 80
const TOUCH_BUTTON := 52.0
const PC_BUTTON := 40.0
const CLOSE_TOUCH := 48.0
const CLOSE_PC := 34.0
## Lo más que ocupa de la pantalla.
const FIT := 0.94

var title := "":
	set(value):
		title = value
		_build_header()
var subtitle := "":
	set(value):
		subtitle = value
		_build_header()
## Tamaño mínimo del contenido (como el `min_size` de las ventanas de antes).
var min_size := Vector2i.ZERO:
	set(value):
		min_size = value
		if _scroll:
			_fit()
var theme: Theme:
	set(value):
		theme = value
		if _root:
			_root.theme = value

var _root: Control
var _panel: PanelContainer
var _header_holder: VBoxContainer
var _scroll: ScrollContainer
var _content: Control
var _close: Button


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS   # se abren con el juego en pausa
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP   # lo de detrás no recibe toques
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root = Control.new()
	_root.theme = UiStyle.make_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	UiStyle.decorate_window(_panel)
	center.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	_panel.add_child(col)
	_header_holder = VBoxContainer.new()
	col.add_child(_header_holder)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(_scroll)
	var touch := Touch.shown() or GameSettings.is_mobile()
	_close = UiStyle.button("Cerrar", close, 200)
	_close.custom_minimum_size.y = TOUCH_BUTTON if touch else PC_BUTTON
	_close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close.add_theme_font_size_override("font_size", 17)
	col.add_child(_close)
	_build_header()


func _ready() -> void:
	_fit()
	get_viewport().size_changed.connect(_fit)
	# El contenido puede cambiar de tamaño al rellenarse (listas, pestañas).
	if _content and not _content.minimum_size_changed.is_connected(_fit):
		_content.minimum_size_changed.connect(_fit)
	(func() -> void: UiMotion.window_in(_panel)).call_deferred()   # entrada corta, ya con su tamaño


## Lo que va dentro de la ventana (una sola pieza; si no cabe, se desplaza con el dedo).
func set_content(content: Control) -> void:
	if _content:
		_content.queue_free()
	_content = content
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(content)
	if is_inside_tree():
		content.minimum_size_changed.connect(_fit)
		_fit()


func content() -> Control:
	return _content


func _build_header() -> void:
	if _header_holder == null:
		return
	for ch in _header_holder.get_children():
		_header_holder.remove_child(ch)
		ch.queue_free()
	var header := UiStyle.window_header(title, subtitle, close)
	_header_holder.add_child(header)
	# La ✕, a la medida del dedo.
	var touch := Touch.shown() or GameSettings.is_mobile()
	for b in header.find_children("*", "Button", true, false):
		var side := CLOSE_TOUCH if touch else CLOSE_PC
		(b as Button).custom_minimum_size = Vector2(side, side)
		(b as Button).add_theme_font_size_override("font_size", 20)


## Escala y tamaño: la interfaz del jugador fuera de la muesca; si el contenido no cabe
## a esa escala se reduce hasta el 100 %, y lo que aún sobre de alto se desplaza.
func _fit() -> void:
	if not is_inside_tree() or _content == null:
		return
	var vp := get_viewport()
	var m := UiStyle.safe_margins(vp)
	var view := vp.get_visible_rect().size - Vector2(m.x + m.z, m.y + m.w)
	# El teclado del celular tapa la parte de abajo: la ventana se queda en lo que sobra
	# (T239: la casilla en la que se escribe no queda debajo del teclado).
	_keyboard = keyboard_height(vp)
	view.y = maxf(view.y - maxf(0.0, _keyboard - m.w), 160.0)
	var need := _content.get_combined_minimum_size().max(Vector2(min_size))
	_scroll.custom_minimum_size = need
	var full := _panel.get_combined_minimum_size()   # con cabecera, botón y márgenes
	var chrome := full - need
	var s := fit_scale(float(GameSettings.get_value("interface", "scale", 1.0)), view, full)
	var room := (view * FIT / s - chrome).max(Vector2(120, 80))
	_scroll.custom_minimum_size = Vector2(need.x, minf(need.y, room.y))
	_root.position = Vector2(m.x, m.y)
	_root.scale = Vector2(s, s)
	_root.size = view / s


## Hueco que queda para la ventana (sin la muesca ni el teclado), en el lienzo.
func usable_rect() -> Rect2:
	return Rect2(_root.position, _root.size * _root.scale)


## Pruebas y capturas: como si el teclado del celular ocupara estos píxeles de la ventana
## (-1 = el de verdad).
static var test_keyboard := -1

var _keyboard := 0.0


## Alto del teclado en pantalla, en unidades del lienzo (0 si no hay o está cerrado).
static func keyboard_height(vp: Viewport) -> float:
	var px := test_keyboard
	if px < 0:
		px = DisplayServer.virtual_keyboard_get_height() if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD) else 0
	var win := float(DisplayServer.window_get_size().y)
	return float(px) * vp.get_visible_rect().size.y / win if px > 0 and win > 0.0 else 0.0


## El teclado sube y baja sin avisar: se mira cada fotograma y se recoloca al cambiar.
## Lo que tiene el foco se lleva a la vista dentro del desplazamiento.
func _process(_delta: float) -> void:
	if not visible or not is_inside_tree() or _content == null:
		return
	if not is_equal_approx(keyboard_height(get_viewport()), _keyboard):
		_fit()
		var focused := get_viewport().gui_get_focus_owner()
		if focused != null and _scroll.is_ancestor_of(focused):
			_scroll.ensure_control_visible.call_deferred(focused)


## La escala de una ventana que pide `full` en una pantalla `view`: la de la interfaz
## (como mucho la que da el alto, 560 px), bajando hasta 1 si no cabe de alto (el resto
## se desplaza) y lo que haga falta si no cabe de ancho (de lado no hay desplazamiento).
static func fit_scale(chosen: float, view: Vector2, full: Vector2) -> float:
	var s := minf(clampf(chosen, 0.75, 1.6), maxf(1.0, view.y / 560.0))
	if full.y > 0.0:
		s = maxf(minf(s, 1.0), minf(s, view.y * FIT / full.y))
	if full.x > 0.0:
		s = minf(s, view.x * FIT / full.x)
	return s


func panel_rect() -> Rect2:
	return _panel.get_global_rect()


func close() -> void:
	close_requested.emit()


func set_input_as_handled() -> void:
	if is_inside_tree():
		get_viewport().set_input_as_handled()


## Cada tecla pasa primero por `window_input` (Controles la usa para reasignar); Esc
## (y el Atrás de Android, que llega como Esc) cierra. Con un aviso encima, manda él.
func _input(event: InputEvent) -> void:
	if not visible or UiModal.is_open() or not _is_top():
		return
	window_input.emit(event)
	if get_viewport().is_input_handled():
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## Lo que la ventana no usa no llega a lo de detrás (atajos del juego, moverse).
func _unhandled_input(event: InputEvent) -> void:
	if visible and (event is InputEventKey or event is InputEventJoypadButton or event is InputEventMouseButton):
		get_viewport().set_input_as_handled()


## ¿Es la ventana de más arriba? (Comparar sobre Habilidades, p. ej.: Esc cierra solo esa.)
func _is_top() -> bool:
	var top: UiWindow = null
	for w in get_tree().get_nodes_in_group(&"ui_windows"):
		if (w as UiWindow).visible and not w.is_queued_for_deletion():
			top = w
	return top == null or top == self


## Cierra la ventana de más arriba, si hay alguna (para el Atrás de Android en el título).
static func close_top(tree: SceneTree) -> bool:
	var top: UiWindow = null
	for w in tree.get_nodes_in_group(&"ui_windows"):
		if (w as UiWindow).visible and not w.is_queued_for_deletion():
			top = w
	if top == null:
		return false
	top.close()
	return true


## Una ventana abierta desde otra va por encima de ella (T244: «Dos versiones de…» sobre
## «Partida en la nube»), siempre por debajo de los avisos.
func _enter_tree() -> void:
	var open := get_tree().get_nodes_in_group(&"ui_windows").filter(func(w: Node) -> bool: return w != self and not w.is_queued_for_deletion())
	var top := LAYER - 1
	for w in open:
		top = maxi(top, (w as CanvasLayer).layer)
	layer = mini(top + 1, UiModal.LAYER - 1)
	_join_group()


func _join_group() -> void:
	add_to_group(&"ui_windows")
