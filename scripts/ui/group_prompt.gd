class_name GroupPrompt
extends CanvasLayer
## Una pregunta del grupo, arriba y sin parar el juego (T266): «Lain va a Sótano de
## Legacy. ¿Vamos?» con «Vamos» y «Me quedo». Si nadie contesta en `STAY` segundos, cuenta
## como «no». Una sola a la vez: la nueva sustituye a la anterior (que cuenta como «no»).

const LAYER := 88
const STAY := 25.0

var _card: PanelContainer
var _text: Label
var _yes: Button
var _no: Button
var _left := 0.0
var _on_yes := Callable()
var _on_no := Callable()
## De qué va la pregunta a la vista ("" = ninguna), para no repetirla.
var key := ""


func _init() -> void:
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.theme = UiStyle.make_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.ACCENT))
	root.add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 84)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_card.add_child(row)
	_text = UiStyle.label("", 17, UiStyle.TEXT)
	_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_text)
	_yes = UiStyle.button("Vamos", accept, 120)
	TouchPointer.gold(_yes)
	_no = UiStyle.button("Me quedo", decline, 120)
	for b in [_yes, _no]:
		b.custom_minimum_size.y = 52
		row.add_child(b)
	_card.visible = false


func ask(p_key: String, text: String, on_yes: Callable, on_no := Callable(), yes_text := "Vamos", no_text := "Me quedo") -> void:
	if _card.visible and key != p_key:
		decline()
	key = p_key
	_text.text = text
	_yes.text = yes_text
	_no.text = no_text
	_on_yes = on_yes
	_on_no = on_no
	_left = STAY
	_card.visible = true


func showing() -> bool:
	return _card.visible


func seconds_left() -> float:
	return _left if _card.visible else 0.0


func accept() -> void:
	var run := _on_yes
	_close()
	if run.is_valid():
		run.call()


func decline() -> void:
	var run := _on_no
	_close()
	if run.is_valid():
		run.call()


## Quita la pregunta sin contestarla (ya no viene a cuento).
func cancel() -> void:
	_close()


func _close() -> void:
	key = ""
	_on_yes = Callable()
	_on_no = Callable()
	_card.visible = false


func _process(delta: float) -> void:
	if _card.visible:
		_left -= delta
		if _left <= 0.0:
			decline()
