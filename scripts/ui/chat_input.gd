class_name ChatInput
extends PanelContainer
## La casilla del chat de texto (T271, solo con teclado): Enter la abre abajo a la
## izquierda, se escribe, Enter lo manda y Esc lo deja. Mientras está abierta, las teclas
## del juego no hacen nada (`UiStyle.typing`). No sale con el dedo ni con el chat apagado:
## para eso están las frases rápidas.

## Se mandó un mensaje (sin filtrar todavía).
signal submitted(text: String)

## ¿Se puede abrir ahora? func() -> bool (hay partida con alguien, no hay ventanas encima).
var can_open := Callable()

var _line: LineEdit


func _init() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.ACCENT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	row.add_child(UiStyle.label("Al grupo:", 14, UiStyle.MUTED))
	_line = LineEdit.new()
	_line.max_length = Chat.MAX_TEXT
	_line.custom_minimum_size = Vector2(420, 36)
	_line.placeholder_text = "Enter para enviar  ·  Esc para cancelar"
	_line.text_submitted.connect(_on_submitted)
	_line.focus_exited.connect(close)
	row.add_child(_line)


func is_open() -> bool:
	return visible


## ¿Puede abrirse? (Chat encendido, con teclado y `can_open`.)
func available() -> bool:
	return Chat.enabled() and not Touch.shown() and (not can_open.is_valid() or bool(can_open.call()))


func open() -> void:
	if visible or not available():
		return
	_line.text = ""
	visible = true
	_line.grab_focus()


func close() -> void:
	if not visible:
		return
	visible = false
	if _line.has_focus():
		_line.release_focus()


func _on_submitted(text: String) -> void:
	close()
	if text.strip_edges() != "":
		submitted.emit(text)


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo and not key.alt_pressed and key.keycode in [KEY_ENTER, KEY_KP_ENTER] and not visible and not UiStyle.typing() and available():
		open()
		get_viewport().set_input_as_handled()
