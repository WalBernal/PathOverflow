class_name SyncPanel
extends UiWindow
## Ventana «Partida en la nube» (T240): dos columnas, **este dispositivo** y **la nube**,
## pieza por pieza (personajes, alijo y récords), con cuál es más nueva y cuándo y dónde
## se guardó cada una. Abajo, «GUARDAR EN LA NUBE» y «TRAER DE LA NUBE».
## Nada se pisa sin confirmarlo (UiModal, diciendo qué se pierde) y lo pisado en este
## dispositivo queda en una copia: «Deshacer» lo devuelve mientras la ventana siga abierta.

## Cambió lo guardado en este dispositivo (hay que releer la lista de personajes).
signal local_changed

const COLUMN := 380.0
const MIDDLE := 150.0

var sync: CloudSync
## {"classes": {id: nombre}, "zones": {id: nombre}} para los textos.
var names: Dictionary = {}
var _rows: Array = []
var _busy := false
var _list: VBoxContainer
var _status: Label
var _upload: Button
var _download: Button
var _undo: Button
var _again: Button


func _init(p_sync: CloudSync = null, p_names: Dictionary = {}, slot_text := "") -> void:
	super()
	sync = p_sync
	names = p_names
	title = "Partida en la nube"
	subtitle = slot_text if slot_text != "" else "Tu partida, pieza por pieza"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size.x = COLUMN * 2.0 + MIDDLE + 16.0
	set_content(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	box.add_child(head)
	for pair in [["ESTE DISPOSITIVO", COLUMN], ["", MIDDLE], ["LA NUBE", COLUMN]]:
		var l := UiStyle.label(pair[0], 13, UiStyle.ACCENT)
		l.custom_minimum_size.x = pair[1]
		head.add_child(l)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	box.add_child(_list)
	_status = UiStyle.label("", 15, UiStyle.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = COLUMN * 2.0 + MIDDLE
	box.add_child(_status)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	box.add_child(buttons)
	_upload = _big("GUARDAR EN LA NUBE ▲", ask_upload)
	TouchPointer.gold(_upload)
	buttons.add_child(_upload)
	_download = _big("TRAER DE LA NUBE ▼", ask_download)
	buttons.add_child(_download)
	var extras := HBoxContainer.new()
	extras.add_theme_constant_override("separation", 12)
	box.add_child(extras)
	_again = UiStyle.button("Volver a comparar", reload, 200)
	_again.custom_minimum_size.y = 44
	extras.add_child(_again)
	_undo = UiStyle.button("Deshacer lo último que traje", undo, 280)
	_undo.custom_minimum_size.y = 44
	_undo.visible = false
	extras.add_child(_undo)
	close_requested.connect(queue_free)
	_set_actions()


func _ready() -> void:
	super()
	reload()


func _big(text: String, callback: Callable) -> Button:
	var b := UiStyle.button(text, callback, 0)
	b.custom_minimum_size.y = 56
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 19)
	return b


func status_text() -> String:
	return _status.text


func rows() -> Array:
	return _rows


func _say(text: String, color := UiStyle.MUTED) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _set_busy(on: bool) -> void:
	_busy = on
	_set_actions()


func _set_actions() -> void:
	var up := CloudSync.to_upload(_rows).size()
	var down := CloudSync.to_download(_rows).size()
	_upload.disabled = _busy or up == 0
	_download.disabled = _busy or down == 0
	_again.disabled = _busy
	_undo.disabled = _busy
	_undo.visible = sync != null and sync.can_undo()


## Compara de nuevo los dos lados y repinta.
func reload() -> void:
	if _busy or sync == null:
		return
	_set_busy(true)
	_say("Comparando con la nube…")
	var r: Dictionary = await sync.compare()
	if not is_instance_valid(self):
		return
	_busy = false
	if not r["ok"]:
		_rows = []
		_paint()
		_say(r["message"], UiStyle.DANGER)
		_set_actions()
		return
	_rows = r["rows"]
	_paint()
	_say(summary_line(_rows))
	_set_actions()


## «Todo igual en los dos lados.» · «2 piezas por subir · 1 por traer.»
static func summary_line(all_rows: Array) -> String:
	if all_rows.is_empty():
		return "No hay nada guardado todavía, ni aquí ni en la nube."
	var different := all_rows.filter(func(r: Dictionary) -> bool: return r["state"] != CloudSync.SAME).size()
	if different == 0:
		return "Todo igual en los dos lados. Nada que mover."
	var newer_here := all_rows.filter(func(r: Dictionary) -> bool: return r["state"] in [CloudSync.LOCAL_NEWER, CloudSync.ONLY_LOCAL]).size()
	var newer_cloud := all_rows.filter(func(r: Dictionary) -> bool: return r["state"] in [CloudSync.CLOUD_NEWER, CloudSync.ONLY_CLOUD]).size()
	var both := all_rows.filter(func(r: Dictionary) -> bool: return r["state"] == CloudSync.CONFLICT).size()
	var parts: PackedStringArray = []
	if newer_here > 0:
		parts.append("%d más nueva%s aquí" % [newer_here, "" if newer_here == 1 else "s"])
	if newer_cloud > 0:
		parts.append("%d más nueva%s en la nube" % [newer_cloud, "" if newer_cloud == 1 else "s"])
	if both > 0:
		parts.append("%d cambiada%s en los dos lados" % [both, "" if both == 1 else "s"])
	return " · ".join(parts) + "."


func _paint() -> void:
	for ch in _list.get_children():
		_list.remove_child(ch)
		ch.queue_free()
	for row in _rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 8)
		var info: Array = CloudSync.state_text(row["state"])
		line.add_child(_card(row["local"], info[1] == "local", row["state"] == CloudSync.CONFLICT))
		var mid := UiStyle.label(info[0], 13, UiStyle.OK if row["state"] == CloudSync.SAME else (UiStyle.WARN if row["state"] == CloudSync.CONFLICT else UiStyle.TEXT))
		mid.custom_minimum_size.x = MIDDLE
		mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mid.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mid.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if row["state"] == CloudSync.CONFLICT:
			# T244: cambiaron las dos → elegir con cuál quedarse (la otra queda en Copias).
			var mid_box := VBoxContainer.new()
			mid_box.custom_minimum_size.x = MIDDLE
			mid_box.alignment = BoxContainer.ALIGNMENT_CENTER
			mid_box.add_theme_constant_override("separation", 4)
			mid_box.add_child(mid)
			var pick := UiStyle.button("Elegir…", func() -> void: open_conflict(row), 0)
			pick.custom_minimum_size.y = 44
			TouchPointer.gold(pick)
			mid_box.add_child(pick)
			line.add_child(mid_box)
		else:
			line.add_child(mid)
		line.add_child(_card(row["cloud"], info[1] == "cloud", row["state"] == CloudSync.CONFLICT))
		_list.add_child(line)


## La tarjeta de una pieza en un lado (vacía si ahí no está). La más nueva, con el borde
## del acento; las dos en ámbar si cambiaron por separado.
func _card(piece: Dictionary, newer: bool, conflict: bool) -> PanelContainer:
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(COLUMN, 92)
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var style := UiStyle.inset_style(UiStyle.ACCENT if newer else (UiStyle.WARN if conflict and not piece.is_empty() else UiStyle.BORDER))
	if newer or (conflict and not piece.is_empty()):
		style.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	card.add_child(col)
	if piece.is_empty():
		var none := UiStyle.label("—  no está aquí", 14, UiStyle.MUTED)
		none.size_flags_vertical = Control.SIZE_EXPAND_FILL
		none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		col.add_child(none)
		return card
	var text: Array = CloudSync.describe(piece, names)
	col.add_child(_line(text[0], 18, UiStyle.ACCENT))
	col.add_child(_line(text[1], 13, UiStyle.TEXT))
	if text[2] != "":
		col.add_child(_line(text[2], 13, UiStyle.TEXT))
	col.add_child(_line(CloudSync.saved_line(piece), 12, UiStyle.MUTED))
	return card


## Una línea de la tarjeta: si no cabe en el ancho de la columna, se recorta con «…»
## (la tarjeta no se ensancha: las dos columnas quedan alineadas).
func _line(text: String, font_size: int, color: Color) -> Label:
	var l := UiStyle.label(text, font_size, color)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return l


## «Dos versiones de…» para una fila en conflicto (T244).
func open_conflict(row: Dictionary) -> ConflictPanel:
	var panel := ConflictPanel.new(sync, row, names)
	panel.resolved.connect(func(changed_local: bool) -> void:
		if changed_local:
			local_changed.emit()
		await reload()
		if is_instance_valid(self):
			_say("Elegido. La otra versión está en Cuenta → Copias.", UiStyle.OK))
	add_child(panel)
	return panel


# --- Guardar en la nube ---

## Lo que dirá el aviso antes de mover `some` filas en `direction` ("up" o "down").
func confirm_text(some: Array, direction: String) -> Dictionary:
	var risky: Array = CloudSync.overwrites(some, direction)
	var n := some.size()
	var what := "%d pieza%s" % [n, "" if n == 1 else "s"]
	var lost: PackedStringArray = []
	for r in risky:
		var side: Dictionary = r["cloud"] if direction == "up" else r["local"]
		lost.append(String(CloudSync.describe(side, names)[0]))
	if direction == "up":
		return {
			"title": "Guardar en la nube",
			"text": "Se suben %s de este dispositivo." % what,
			"note": ("Ojo: en la nube hay una versión más nueva o distinta de: %s. Se sustituirá por la de aquí." % ", ".join(lost)) if not lost.is_empty() else "Lo que ya está igual no se toca.",
			"ok": "Guardar en la nube", "cancel": "Mejor no", "danger": not lost.is_empty(),
		}
	return {
		"title": "Traer de la nube",
		"text": "Se traen %s a este dispositivo." % what,
		"note": ("Ojo: aquí hay una versión más nueva o distinta de: %s. Se sustituirá por la de la nube. Queda una copia y se puede deshacer." % ", ".join(lost))
			if not lost.is_empty() else "Lo que haya aquí queda en una copia y se puede deshacer.",
		"ok": "Traer de la nube", "cancel": "Mejor no", "danger": not lost.is_empty(),
	}


func ask_upload() -> void:
	var some: Array = CloudSync.to_upload(_rows)
	if _busy or some.is_empty():
		return
	UiModal.open(self, confirm_text(some, "up"), func() -> void: upload(some))


func upload(some: Array) -> void:
	if _busy:
		return
	_set_busy(true)
	_say("Subiendo…")
	var r: Dictionary = await sync.upload(some, func(done: int, total: int) -> void: _say("Subiendo %d de %d…" % [done, total]))
	if not is_instance_valid(self):
		return
	_busy = false
	if not r["ok"]:
		_say("%s (Subidas %d de %d; puedes volver a intentarlo.)" % [r["message"], int(r["done"]), int(r["total"])], UiStyle.DANGER)
		_set_actions()
		return
	await reload()
	if is_instance_valid(self):
		_say("Guardado en la nube: %d pieza%s." % [int(r["done"]), "" if int(r["done"]) == 1 else "s"], UiStyle.OK)


# --- Traer de la nube ---

func ask_download() -> void:
	var some: Array = CloudSync.to_download(_rows)
	if _busy or some.is_empty():
		return
	UiModal.open(self, confirm_text(some, "down"), func() -> void: download(some))


func download(some: Array) -> void:
	if _busy:
		return
	_set_busy(true)
	_say("Trayendo…")
	var r: Dictionary = await sync.download(some, func(done: int, total: int) -> void: _say("Trayendo %d de %d…" % [done, total]))
	if not is_instance_valid(self):
		return
	_busy = false
	if not r["ok"]:
		_say("%s No se cambió nada en este dispositivo." % r["message"] if int(r.get("done", 0)) == 0 else String(r["message"]), UiStyle.DANGER)
		_set_actions()
		return
	local_changed.emit()
	await reload()
	if is_instance_valid(self):
		_say("Traído de la nube: %d pieza%s. Lo que había aquí está en una copia." % [int(r["done"]), "" if int(r["done"]) == 1 else "s"], UiStyle.OK)


func undo() -> void:
	if _busy or sync == null or not sync.can_undo():
		return
	var problem := sync.undo()
	if problem != "":
		_say(problem, UiStyle.DANGER)
		return
	local_changed.emit()
	await reload()
	if is_instance_valid(self):
		_say("Deshecho: este dispositivo está como antes de traer.", UiStyle.OK)
