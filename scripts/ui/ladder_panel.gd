class_name LadderPanel
extends UiWindow
## Pausa → Récords (o Aída): tus mejores marcas y la tabla local de todos los
## personajes de este equipo, del banco de oleadas y del tiempo contra cada jefe.
## T246: pestaña «Mundo» con la clasificación en línea (OnlineLadder): los mejores de
## todas las cuentas con podio, tu fila resaltada, tu puesto, por tabla y por clase, y el
## nombre público con el que sales.

const WIDTH := 660.0

var character: CharacterData
var online: OnlineLadder
## Personajes de este dispositivo (sus guardados): de aquí salen las marcas que se envían.
var saves: Array = []
## {tipo de jefe: nombre} y {id de clase: nombre}, para los textos.
var boss_names: Dictionary = {}
var class_names: Dictionary = {}
var _tabs: Array[Button] = []
var _body: VBoxContainer
var _world := false
var _board := OnlineLadder.WAVES
var _only_class := false
var _busy := false
var _status: Label
var _rows_box: VBoxContainer
var _name_edit: LineEdit
var _rank_label: Label
var _rows: Array = []


func _init(p_character: CharacterData = null, p_cloud: CloudClient = null, p_saves: Array = [], p_boss_names: Dictionary = {},
		p_class_names: Dictionary = {}) -> void:
	super()
	character = p_character
	online = OnlineLadder.new(p_cloud) if p_cloud != null else null
	saves = p_saves
	boss_names = p_boss_names
	class_names = p_class_names
	title = "Récords"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.custom_minimum_size = Vector2(WIDTH, 0)
	set_content(box)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	box.add_child(tabs)
	for pair in [["Este equipo", false], ["Mundo", true]]:
		var is_world: bool = pair[1]
		var tab := UiStyle.button(pair[0], func() -> void: show_tab(is_world), 0)
		tab.custom_minimum_size.y = 46
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.add_theme_font_size_override("font_size", 17)
		tabs.add_child(tab)
		_tabs.append(tab)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 4)
	box.add_child(_body)
	close_requested.connect(queue_free)
	show_tab(false)


func show_tab(world: bool) -> void:
	_world = world
	for i in _tabs.size():
		_tabs[i].button_pressed = (i == 1) == world
	for ch in _body.get_children():
		_body.remove_child(ch)
		ch.queue_free()
	_status = null
	_rows_box = null
	_name_edit = null
	_rank_label = null
	if world:
		_build_world()
	else:
		_build_local()


# --- Este equipo ---

func _build_local() -> void:
	var board := Ladder.load_board()
	if character:
		var mine := Ladder.personal(character)
		_body.add_child(UiStyle.section_header("Tus marcas"))
		var best := int(mine.get("best_wave", 0))
		_body.add_child(UiStyle.label("Banco de oleadas: %s" % ("%d oleadas en %s" % [best, Ladder.format_time(float(mine["best_time"]))] if best > 0 else "sin intentar"), 13))
		for id in mine["bosses"]:
			_body.add_child(UiStyle.label("%s: %s" % [boss_names.get(id, id), Ladder.format_time(float(mine["bosses"][id]))], 13))
	_body.add_child(UiStyle.section_header("Tabla local · banco de oleadas"))
	if board["waves"].is_empty():
		_body.add_child(UiStyle.label("Nadie ha entrado todavía. Aída abre el banco en el campamento.", 13, UiStyle.MUTED))
	for i in board["waves"].size():
		var e: Dictionary = board["waves"][i]
		_body.add_child(UiStyle.label("%d. %s (%s %d) — %d oleadas en %s · %s" % [i + 1, e["name"], e["class"], int(e["level"]), int(e["waves"]),
			Ladder.format_time(float(e["time"])), e["date"]], 13, UiStyle.GOLD if i == 0 else UiStyle.TEXT))
	# Los equipos del Incidente cooperativo (T260): las marcas en grupo van aparte.
	var teams := Ladder.load_team_board()
	if not teams.is_empty():
		_body.add_child(UiStyle.section_header("Tabla local · equipos (incidente cooperativo)"))
		for i in teams.size():
			_body.add_child(UiStyle.label(team_line(i, teams[i]), 13, UiStyle.GOLD if i == 0 else UiStyle.TEXT))
	for id in board["bosses"]:
		_body.add_child(UiStyle.section_header("Tabla local · %s" % boss_names.get(id, id)))
		var list: Array = board["bosses"][id]
		for i in list.size():
			var e: Dictionary = list[i]
			_body.add_child(UiStyle.label("%d. %s (%s %d) — %s · %s" % [i + 1, e["name"], e["class"], int(e["level"]),
				Ladder.format_time(float(e["time"])), e["date"]], 13, UiStyle.GOLD if i == 0 else UiStyle.TEXT))


## «1. Lain, Maven y Kernel Sanders — 7 oleadas en 4:32 · 2026-11-11».
static func team_line(index: int, e: Dictionary) -> String:
	return "%d. %s — %d oleadas en %s · %s" % [index + 1, CoopReport.join_names(e.get("names", [])), int(e.get("waves", 0)),
		Ladder.format_time(float(e.get("time", 0.0))), String(e.get("date", ""))]


# --- Mundo ---

func _build_world() -> void:
	_status = UiStyle.label("", 14, UiStyle.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH
	if online == null or not online.available():
		_status.text = "Entra con tu cuenta (lista de personajes → Cuenta) para ver la clasificación del mundo y salir en ella."
		_body.add_child(_status)
		return
	# Nombre público.
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	_body.add_child(name_row)
	var name_label := UiStyle.label("Tu nombre público", 14, UiStyle.MUTED)
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(name_label)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = "Como quieras salir en la tabla"
	_name_edit.max_length = OnlineLadder.NAME_MAX
	_name_edit.custom_minimum_size.y = 46
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_submitted.connect(func(_t: String) -> void: save_name())
	name_row.add_child(_name_edit)
	var save := UiStyle.button("Guardar", save_name, 100)
	save.custom_minimum_size.y = 46
	name_row.add_child(save)
	# Tabla y filtro de clase.
	var pick_row := HBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 8)
	_body.add_child(pick_row)
	var boards := OptionButton.new()
	boards.custom_minimum_size.y = 46
	boards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ids := board_ids()
	for i in ids.size():
		boards.add_item(board_title(ids[i]), i)
		if ids[i] == _board:
			boards.select(i)
	boards.item_selected.connect(func(i: int) -> void:
		_board = ids[i]
		load_world())
	pick_row.add_child(boards)
	if character:
		var class_button := UiStyle.button("", func() -> void: pass, 220)
		class_button.custom_minimum_size.y = 46
		var paint := func() -> void:
			class_button.text = ("Solo %s" % class_names.get(_my_class(), _my_class())) if _only_class else "Todas las clases"
		class_button.pressed.connect(func() -> void:
			_only_class = not _only_class
			paint.call()
			load_world())
		paint.call()
		pick_row.add_child(class_button)
	_rank_label = UiStyle.label("", 16, UiStyle.ACCENT)
	_body.add_child(_rank_label)
	_rows_box = VBoxContainer.new()
	_rows_box.add_theme_constant_override("separation", 5)
	_body.add_child(_rows_box)
	_body.add_child(_status)
	_body.add_child(UiStyle.label("Solo cuentan las marcas hechas desde la versión 5.1. Una por cuenta, tabla y clase: la mejor.", 12, UiStyle.MUTED))
	open_world()


func _my_class() -> String:
	return String(character.class_def.get("id", "")) if character else ""


## Las tablas que hay: oleadas y un jefe por acto.
func board_ids() -> Array:
	var out := [OnlineLadder.WAVES]
	for id in boss_names:
		out.append(OnlineLadder.boss_board(String(id)))
	return out


func board_title(board: String) -> String:
	if board == OnlineLadder.WAVES:
		return "Banco de oleadas"
	var id := board.trim_prefix("boss:")
	return "Jefe: %s" % boss_names.get(id, id)


func status_text() -> String:
	return _status.text if _status else ""


func rows() -> Array:
	return _rows


func _say(text: String, color := UiStyle.MUTED) -> void:
	if is_instance_valid(_status):
		_status.text = text
		_status.add_theme_color_override("font_color", color)


## Al abrir la pestaña: el nombre público, enviar las marcas de este dispositivo y leer la tabla.
func open_world() -> void:
	if _busy:
		return
	_busy = true
	_say("Conectando con la clasificación…")
	var who: Dictionary = await online.public_name()
	if not is_instance_valid(self) or not _world:
		_busy = false
		return
	if who["ok"] and is_instance_valid(_name_edit):
		_name_edit.text = String(who["name"])
	var sent: Dictionary = await online.submit(OnlineLadder.best_marks(saves))
	_busy = false
	if not is_instance_valid(self) or not _world:
		return
	if not sent["ok"]:
		_say(sent["message"], UiStyle.DANGER)
		return
	await load_world()
	if is_instance_valid(self) and int(sent.get("rejected", 0)) > 0:
		_say(CloudClient.ERRORS["marca"], UiStyle.WARN)


## Lee la tabla elegida y la pinta, con tu puesto.
func load_world() -> void:
	if _busy or online == null or not is_instance_valid(_rows_box):
		return
	_busy = true
	_say("Cargando…")
	var class_id := _my_class() if _only_class else ""
	var r: Dictionary = await online.top(_board, class_id)
	if not is_instance_valid(self) or not _world:
		_busy = false
		return
	if not r["ok"]:
		_busy = false
		_rows = []
		_paint_world()
		_say(r["message"], UiStyle.DANGER)
		return
	_rows = r["rows"]
	_paint_world()
	_say("" if not _rows.is_empty() else "Todavía no hay marcas en esta tabla. La primera puede ser la tuya.")
	# Tu puesto: el de tu mejor marca de esta tabla (aunque no esté entre las primeras).
	var mine: Array = OnlineLadder.best_marks(saves).filter(func(m: Dictionary) -> bool:
		return m["board"] == _board and (class_id == "" or m["class_id"] == class_id))
	mine.sort_custom(OnlineLadder.better)
	_rank_label.text = ""
	if not mine.is_empty():
		var place: Dictionary = await online.rank(mine[0], class_id)
		if is_instance_valid(self) and _world and place["ok"]:
			_rank_label.text = "Tu puesto: n.º %d · %s" % [int(place["rank"]), OnlineLadder.mark_text(mine[0], _board)]
	_busy = false


func _paint_world() -> void:
	for ch in _rows_box.get_children():
		_rows_box.remove_child(ch)
		ch.queue_free()
	if _rows.is_empty():
		return
	# Podio: los tres primeros, en grande (el primero en el centro).
	var podium := HBoxContainer.new()
	podium.add_theme_constant_override("separation", 8)
	_rows_box.add_child(podium)
	for place in [1, 0, 2]:
		if place < _rows.size():
			podium.add_child(_podium_card(place, _rows[place]))
	for i in range(3, _rows.size()):
		_rows_box.add_child(_row_line(i, _rows[i]))
	if is_inside_tree():
		UiMotion.stagger_in(_rows_box.get_children())   # entrada escalonada: es la primera vez que se ve a otros jugadores


func _podium_card(place: int, row: Dictionary) -> PanelContainer:
	var colors := [UiStyle.WARN, UiStyle.MUTED, Color("b87333")]
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.custom_minimum_size.y = 118 if place == 0 else 100
	card.size_flags_vertical = Control.SIZE_SHRINK_END
	var style := UiStyle.inset_style(UiStyle.ACCENT if bool(row.get("mio", false)) else colors[place])
	style.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(col)
	for line in [["n.º %d" % (place + 1), 13, colors[place]], [String(row.get("nombre", "?")), 18 if place == 0 else 16, UiStyle.TEXT],
			[OnlineLadder.mark_text(row, _board), 14, UiStyle.ACCENT], [who_line(row), 12, UiStyle.MUTED]]:
		var l := UiStyle.label(line[0], line[1], line[2])
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		col.add_child(l)
	return card


func _row_line(index: int, row: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	var mine := bool(row.get("mio", false))
	var style := UiStyle.inset_style(UiStyle.ACCENT if mine else UiStyle.BORDER)
	if mine:
		style.set_border_width_all(2)
	style.set_content_margin_all(6)
	card.add_theme_stylebox_override("panel", style)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	card.add_child(line)
	var num := UiStyle.label("%d" % (index + 1), 14, UiStyle.MUTED)
	num.custom_minimum_size.x = 30
	line.add_child(num)
	var who := UiStyle.label("%s  ·  %s" % [row.get("nombre", "?"), who_line(row)], 14, UiStyle.ACCENT if mine else UiStyle.TEXT)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	line.add_child(who)
	line.add_child(UiStyle.label(OnlineLadder.mark_text(row, _board), 14, UiStyle.TEXT))
	return card


## «Alf · Ingeniero DevOps nv 34» (el personaje con el que se hizo la marca).
func who_line(row: Dictionary) -> String:
	var class_id := String(row.get("class_id", ""))
	return "%s · %s nv %d" % [row.get("personaje", "?"), class_names.get(class_id, class_id), int(row.get("nivel", 1))]


func save_name() -> void:
	if _busy or online == null or not is_instance_valid(_name_edit):
		return
	_busy = true
	var r: Dictionary = await online.set_public_name(_name_edit.text)
	_busy = false
	if not is_instance_valid(self):
		return
	if not r["ok"]:
		_say(r["message"], UiStyle.DANGER)
		return
	_name_edit.text = String(r["name"])
	_name_edit.release_focus()
	await load_world()
	if is_instance_valid(self):
		_say("Ahora sales como «%s»." % r["name"], UiStyle.OK)
