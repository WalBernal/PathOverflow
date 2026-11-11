class_name UiModal
extends CanvasLayer
## Aviso de confirmación con el estilo del juego (T233; antes, ConfirmationDialog nativo:
## gris, pequeño y con otra letra encima de la interfaz ampliada). Tarjeta como las
## ventanas (`UiStyle.window_style`), fondo oscurecido que tapa lo de detrás y botones
## grandes para el dedo: la opción segura, dorada y con el foco; la que destruye, en rojo.
## Sigue el tamaño de interfaz, respeta la muesca y nunca se sale de la pantalla.
## Esc, Atrás de Android y tocar fuera = la opción segura.
##
##   UiModal.open(self, {"title": "Salir", "text": "¿Salir del juego?", "ok": "Salir",
##       "cancel": "Seguir", "danger": false, "content": un_control_opcional}, al_aceptar)

signal confirmed
signal cancelled

const LAYER := 90
const WIDTH := 520.0
const TOUCH_BUTTON := 56.0
const PC_BUTTON := 44.0
## Lo más que ocupa de la pantalla (igual que las ventanas de la pausa).
const FIT := 0.94

## El aviso abierto (uno a la vez): lo miran el botón Atrás y las pantallas que no deben
## reaccionar a los toques mientras está.
static var current: UiModal

var options: Dictionary
var _root: Control
var _panel: PanelContainer
var _ok: Button
var _cancel: Button
var _closing := false


static func open(parent: Node, opts: Dictionary, on_ok := Callable()) -> UiModal:
	if current != null and is_instance_valid(current):
		current.cancel()
	var m := UiModal.new()
	m.options = opts
	if on_ok.is_valid():
		m.confirmed.connect(on_ok)
	parent.add_child(m)
	return m


static func is_open() -> bool:
	return current != null and is_instance_valid(current) and not current._closing


func _ready() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS   # también con el juego en pausa
	current = self
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.0)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			cancel())
	dim.create_tween().tween_property(dim, "color:a", 0.68, 0.15)
	_root = Control.new()
	_root.theme = UiStyle.make_theme()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel = PanelContainer.new()
	_panel.custom_minimum_size.x = WIDTH
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var danger := bool(options.get("danger", false))
	var box := UiStyle.window_style() as StyleBoxFlat
	box.border_color = UiStyle.DANGER if danger else UiStyle.ACCENT
	box.set_border_width_all(2)
	box.content_margin_left = 26
	box.content_margin_right = 26
	box.content_margin_top = 22
	box.content_margin_bottom = 34   # sitio para el grafo de la esquina, sin pisar los botones
	_panel.add_theme_stylebox_override("panel", box)
	var accent := UiStyle.DANGER if danger else UiStyle.ACCENT
	_panel.draw.connect(func() -> void:
		_panel.draw_rect(Rect2(UiStyle.RADIUS, 0, minf(90.0, _panel.size.x * 0.3), 3), accent)
		UiStyle.draw_graph_motif(_panel, _panel.size - Vector2(18, 14), accent))
	center.add_child(_panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	_panel.add_child(col)
	col.add_child(UiStyle.label(String(options.get("title", "")), 24, accent))
	var content := options.get("content") as Control
	if content:
		col.add_child(content)
	var text := UiStyle.label(String(options.get("text", "")), 19, UiStyle.TEXT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = WIDTH - 52.0
	col.add_child(text)
	var note := String(options.get("note", ""))
	if note != "":
		var n := UiStyle.label(note, 15, UiStyle.MUTED)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.custom_minimum_size.x = WIDTH - 52.0
		col.add_child(n)
	# Botones: a todo el ancho, a partes iguales; la segura a la izquierda y con el foco.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	var h := TOUCH_BUTTON if Touch.shown() or GameSettings.is_mobile() else PC_BUTTON
	_cancel = _button(String(options.get("cancel", "Cancelar")), cancel, h)
	TouchPointer.gold(_cancel)
	row.add_child(_cancel)
	_ok = _button(String(options.get("ok", "Aceptar")), accept, h)
	if danger:
		paint_danger(_ok)
	row.add_child(_ok)
	_fit()
	get_viewport().size_changed.connect(_fit)
	_cancel.grab_focus.call_deferred()
	(func() -> void: UiMotion.window_in(_panel)).call_deferred()
	Sfx.play("ui_open", -10.0)


func _button(text: String, callback: Callable, height: float) -> Button:
	var b := UiStyle.button(text, callback, 0)
	b.custom_minimum_size.y = height
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 19)
	b.clip_text = false
	return b


## Botón de la acción que no tiene vuelta atrás: rojo, con el texto claro.
static func paint_danger(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = UiStyle.DANGER.darkened(0.55 if state == "normal" else (0.35 if state != "pressed" else 0.6))
		box.border_color = UiStyle.DANGER
		box.set_border_width_all(2)
		box.set_corner_radius_all(6)
		box.content_margin_left = 14.0
		box.content_margin_right = 14.0
		b.add_theme_stylebox_override(state, box)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color("ffe3e0"))


## Tamaño de interfaz del jugador, fuera de la muesca y reducido si hiciera falta para
## caber entero (nunca se sale de la pantalla).
func _fit() -> void:
	if not is_instance_valid(_root) or not is_inside_tree():
		return
	var vp := get_viewport()
	var m := UiStyle.safe_margins(vp)
	var view := vp.get_visible_rect().size - Vector2(m.x + m.z, m.y + m.w)
	var need := _panel.get_combined_minimum_size()
	var s := fit_scale(float(GameSettings.get_value("interface", "scale", 1.0)), view, need)
	_root.position = Vector2(m.x, m.y)
	_root.scale = Vector2(s, s)
	_root.size = view / s


## La escala del aviso: la de la interfaz (1,4 = 140 %), como mucho la que deja caber un
## contenido de `need` en `view` con su margen, y sin pasar de lo que da el alto (560 px).
static func fit_scale(chosen: float, view: Vector2, need: Vector2) -> float:
	var s := minf(clampf(chosen, 0.75, 1.6), maxf(1.0, view.y / 560.0))
	if need.x > 0.0 and need.y > 0.0:
		s = minf(s, minf(view.x * FIT / need.x, view.y * FIT / need.y))
	return s


func panel_rect() -> Rect2:
	return _panel.get_global_rect()


func accept() -> void:
	if _closing:
		return
	_close()
	confirmed.emit()


func cancel() -> void:
	if _closing:
		return
	_close()
	cancelled.emit()


func _close() -> void:
	_closing = true
	if current == self:
		current = null
	Sfx.play("ui_close", -10.0)
	queue_free()


## Esc (y el Atrás de Android, que GameData convierte en `cancel`) = la opción segura.
func _input(event: InputEvent) -> void:
	if _closing:
		return
	if event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		cancel()
	elif event is InputEventKey and event.pressed and not event.is_action(&"ui_accept") \
			and not event.is_action(&"ui_left") and not event.is_action(&"ui_right") \
			and not event.is_action(&"ui_focus_next") and not event.is_action(&"ui_focus_prev"):
		get_viewport().set_input_as_handled()   # las teclas no llegan a la pantalla de detrás


func _exit_tree() -> void:
	if current == self:
		current = null
