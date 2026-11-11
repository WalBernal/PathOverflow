class_name BackupsPanel
extends UiWindow
## «Copias» (T244): lo que había en este dispositivo antes de cada vez que se trajo algo
## de la nube, y las versiones de la nube que se sustituyeron al resolver un conflicto.
## Las últimas 10, con «Restaurar» (que a su vez deja otra copia de lo que hay ahora).

## Cambió lo guardado en este dispositivo.
signal local_changed

const WIDTH := 620.0

var root := "user://"
var ladder_path := Ladder.BOARD_PATH
var backups_dir := SavePackage.BACKUPS_DIR
var _list: VBoxContainer
var _status: Label


func _init(p_root := "user://", p_backups_dir := SavePackage.BACKUPS_DIR, p_ladder_path := Ladder.BOARD_PATH) -> void:
	super()
	root = p_root
	backups_dir = p_backups_dir
	ladder_path = p_ladder_path
	title = "Copias"
	subtitle = "Lo que había antes de cada cambio que vino de la nube"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size.x = WIDTH
	set_content(box)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	box.add_child(_list)
	_status = UiStyle.label("", 15, UiStyle.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH
	box.add_child(_status)
	close_requested.connect(queue_free)
	refresh()


func status_text() -> String:
	return _status.text


func refresh() -> void:
	for ch in _list.get_children():
		_list.remove_child(ch)
		ch.queue_free()
	var copies := SavePackage.list_backups(backups_dir)
	if copies.is_empty():
		_status.text = "Todavía no hay copias: se hacen solas cada vez que algo de la nube sustituye a lo de aquí."
		return
	_status.text = "Se guardan las últimas %d." % SavePackage.BACKUPS_KEPT
	_status.add_theme_color_override("font_color", UiStyle.MUTED)
	for copy in copies:
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UiStyle.inset_style())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		card.add_child(row)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 1)
		row.add_child(col)
		col.add_child(UiStyle.label(String(copy["title"]), 17, UiStyle.ACCENT))
		var what := UiStyle.label(contents_line(copy), 13, UiStyle.TEXT)
		what.clip_text = true
		what.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(what)
		var dir := String(copy["dir"])
		var restore := UiStyle.button("Restaurar", func() -> void: ask_restore(dir, String(copy["title"])), 130)
		restore.custom_minimum_size.y = 48
		restore.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(restore)
		_list.add_child(card)


## «Alf (nv 12), Lain (nv 6) · alijo» de una copia.
static func contents_line(copy: Dictionary) -> String:
	var parts: PackedStringArray = []
	var chars: Array = copy.get("names", [])
	if not chars.is_empty():
		parts.append(", ".join(PackedStringArray(chars)))
	if bool(copy.get("stash", false)):
		parts.append("alijo")
	return " · ".join(parts) if not parts.is_empty() else "vacía"


func ask_restore(dir: String, copy_title: String) -> void:
	UiModal.open(self, {"title": "Restaurar copia",
		"text": "¿Dejar lo de esta copia (%s) como lo guardado en este dispositivo?" % copy_title,
		"note": "Sustituye a lo que hay ahora de esas mismas piezas; de eso también queda otra copia.",
		"ok": "Restaurar", "cancel": "Mejor no"}, func() -> void: restore(dir))


func restore(dir: String) -> void:
	var problem := SavePackage.restore(dir, root, ladder_path, backups_dir)
	refresh()
	if problem != "":
		_status.text = problem
		_status.add_theme_color_override("font_color", UiStyle.DANGER)
		return
	_status.text = "Restaurada. Lo que había justo antes también está en una copia."
	_status.add_theme_color_override("font_color", UiStyle.OK)
	local_changed.emit()
