class_name ConflictPanel
extends UiWindow
## «Dos versiones de Alf» (T244): una pieza cambió en dos dispositivos sin sincronizar.
## Dos tarjetas grandes, la de este dispositivo y la de la nube, con lo que hace falta
## para decidir (nivel, zona, tiempo jugado, cuándo y dónde se guardó), y un botón en
## cada una. La que no se elige nunca se borra: queda en «Copias» y se puede restaurar.

## Se resolvió: `changed_local` si cambió lo guardado en este dispositivo.
signal resolved(changed_local: bool)

const CARD := 400.0

var sync: CloudSync
var row: Dictionary
var names: Dictionary = {}
var _busy := false
var _status: Label
var _buttons: Array[Button] = []


func _init(p_sync: CloudSync = null, p_row: Dictionary = {}, p_names: Dictionary = {}) -> void:
	super()
	sync = p_sync
	row = p_row
	names = p_names
	var what := String(CloudSync.describe(row.get("local", {}), names)[0]) if not row.is_empty() else "?"
	title = "Dos versiones de %s" % what
	subtitle = "Cambió en dos dispositivos. Elige con cuál te quedas."
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	box.custom_minimum_size.x = CARD * 2.0 + 16.0
	set_content(box)
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 16)
	box.add_child(cards)
	cards.add_child(_card("ESTE DISPOSITIVO", row.get("local", {}), "local"))
	cards.add_child(_card("LA NUBE", row.get("cloud", {}), "cloud"))
	var note := UiStyle.label("La otra versión no se borra: queda en Cuenta → Copias y se puede restaurar.", 14, UiStyle.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = CARD * 2.0
	box.add_child(note)
	_status = UiStyle.label("", 15, UiStyle.DANGER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = CARD * 2.0
	_status.visible = false
	box.add_child(_status)
	close_requested.connect(queue_free)


func _card(heading: String, piece: Dictionary, side: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size.x = CARD
	var style := UiStyle.inset_style(UiStyle.WARN)
	style.set_border_width_all(2)
	style.set_content_margin_all(14)
	card.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	card.add_child(col)
	col.add_child(UiStyle.label(heading, 13, UiStyle.ACCENT))
	for line in lines(piece, names):
		var l := UiStyle.label(line[0], line[1], line[2])
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(l)
	var pick := UiStyle.button("QUEDARME CON ESTA", func() -> void: choose(side), 0)
	pick.custom_minimum_size.y = 56
	pick.add_theme_font_size_override("font_size", 18)
	TouchPointer.gold(pick)
	col.add_child(pick)
	_buttons.append(pick)
	return card


## Las líneas de una tarjeta: [texto, tamaño, color].
static func lines(piece: Dictionary, p_names: Dictionary = {}) -> Array:
	var text: Array = CloudSync.describe(piece, p_names)
	var sync_info: Dictionary = piece.get("sync", {}) if piece.get("sync") is Dictionary else {}
	var out := [[text[0], 22, UiStyle.TEXT], [text[1], 16, UiStyle.TEXT]]
	if String(text[2]) != "":
		out.append([text[2], 15, UiStyle.TEXT])
	out.append([CloudSync.saved_line(piece), 14, UiStyle.MUTED])
	out.append(["Guardado n.º %d" % int(sync_info.get("revision", 0)), 13, UiStyle.MUTED])
	return out


func status_text() -> String:
	return _status.text if _status.visible else ""


## Se queda con la versión de `side` ("local" o "cloud").
func choose(side: String) -> void:
	if _busy or sync == null:
		return
	_busy = true
	for b in _buttons:
		b.disabled = true
	_status.text = "Guardando tu elección…"
	_status.add_theme_color_override("font_color", UiStyle.MUTED)
	_status.visible = true
	var r: Dictionary = await sync.resolve(row, side)
	if not is_instance_valid(self):
		return
	_busy = false
	if not r["ok"]:
		for b in _buttons:
			b.disabled = false
		_status.text = "%s No se cambió nada." % r["message"]
		_status.add_theme_color_override("font_color", UiStyle.DANGER)
		return
	resolved.emit(side == "cloud")
	close()
