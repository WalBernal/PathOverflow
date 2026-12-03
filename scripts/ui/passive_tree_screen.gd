class_name PassiveTreeScreen
extends Control
## Pantalla del árbol pasivo. Dos modos:
## - standalone (escena suelta, F6): elegir clase y nivel para probar builds.
## - en juego (standalone = false): muestra el personaje que se le pasa con
##   show_character(); la clase y el nivel vienen del juego.
## La UI se construye en código mientras es un prototipo; cuando el diseño se
## asiente conviene pasarla a escenas + Theme para editarla visualmente.

signal closed

var standalone := true

var _character: CharacterData
var _standalone_controls: Array[Control] = []
var _close_button: Button
var _view: PassiveTreeView
var _class_option: OptionButton
var _ascendancy_panel: AscendancyPanel
var _level_spin: SpinBox
var _points_label: Label
var _status_label: Label
var _stats_label: RichTextLabel
var _tooltip: PanelContainer
var _tooltip_label: RichTextLabel
var _hovered_id := -1
var _search_edit: LineEdit
var _search_label: Label
var _search_matches: Array = []
var _search_index := -1
## Planificador (T83): modo plan, deshacer y rehacer, y nodos asignados desde que
## se abrió el árbol (se quitan gratis; los demás cuestan tokens en partida).
var plan_mode := false
var _plan: PassivePlan
var _session_nodes := {}
var _plan_button: Button
var _apply_button: Button
var _clear_plan_button: Button
var _undo_button: Button
var _redo_button: Button
var _plan_label: Label
## Fase 4 (UI móvil): panel de stats colapsable, barra de plan plegable, botones de zoom,
## ruta sugerida para novatos y tarjeta inferior (bottom sheet) al tocar un nodo.
var _side_panel: PanelContainer
var _plan_row: HBoxContainer
var _top_bar: PanelContainer
var _hint_label: Label
var _stats_toggle: Button
var _plan_toggle: Button
var _guide_button: Button
var _zoom_box: HBoxContainer
var _touch_sheet: PanelContainer
var _touch_sheet_label: RichTextLabel
var _touch_assign_btn: Button
var _touch_refund_btn: Button
var _touch_node_id := -1


func _ready() -> void:
	_build_ui()
	# Al cerrar el árbol se acaba la visita: lo asignado ya cuesta quitarlo y no se puede deshacer.
	visibility_changed.connect(func() -> void:
		if visible:
			_apply_touch_mode()
		if not visible and _plan:
			_plan.clear_history()
			_session_nodes.clear()
			_touch_node_id = -1
			if _touch_sheet:
				_touch_sheet.visible = false
			if _character.flags.has("free_respec") and _character.passives.spent_points() > 0:
				_character.flags.erase("free_respec"))   # se acabó la reasignación gratis
	for control in _standalone_controls:
		control.visible = standalone
	_close_button.visible = not standalone
	if standalone:
		for c in GameData.classes:
			_class_option.add_item(c["name"])
		_select_class(0)


func _apply_touch_mode() -> void:
	var touch := Touch.shown()
	if touch and _close_button.text != "✕ Cerrar":
		_close_button.text = "✕ Cerrar"
		_close_button.custom_minimum_size = Vector2(124, 44)
		TouchPointer.gold(_close_button)
	if _side_panel:
		_side_panel.visible = not touch
	if _plan_row:
		_plan_row.visible = not touch
	if _stats_toggle:
		_stats_toggle.visible = touch
	if _plan_toggle:
		_plan_toggle.visible = touch
	if _zoom_box:
		_zoom_box.visible = touch
	if _hint_label:
		_hint_label.text = "Toca un nodo para verlo  ·  Arrastra: mover  ·  + / − o dos dedos: zoom  ·  ★ Ruta sugerida para guiarte" if touch else \
			"Click izq.: asignar  ·  Click der.: quitar (cuesta tokens)  ·  Arrastrar: mover  ·  Rueda: zoom  ·  Enter: siguiente resultado"
	if touch and _tooltip:
		_tooltip.visible = false
	_apply_safe_area()


func _apply_safe_area() -> void:
	var s := Touch.current_safe_insets(size)
	var l := float(s["left"])
	var t := float(s["top"])
	var r := float(s["right"])
	var b := float(s["bottom"])
	if _top_bar:
		_top_bar.offset_left = l
		_top_bar.offset_right = -r
		_top_bar.offset_top = t
	if _zoom_box:
		_zoom_box.offset_left = -210.0 - r
		_zoom_box.offset_right = -14.0 - r
		_zoom_box.offset_top = -60.0 - b
		_zoom_box.offset_bottom = -14.0 - b
	if _touch_sheet:
		_touch_sheet.offset_left = 14.0 + l
		_touch_sheet.offset_right = -224.0 - r
		_touch_sheet.offset_top = -188.0 - b
		_touch_sheet.offset_bottom = -14.0 - b


func _process(_delta: float) -> void:
	if _tooltip.visible:
		if Touch.shown():
			_tooltip.visible = false
			return
		var pos := get_local_mouse_position() + Vector2(20, 20)
		pos.x = minf(pos.x, size.x - _tooltip.size.x - 8.0)
		pos.y = minf(pos.y, size.y - _tooltip.size.y - 8.0)
		_tooltip.position = pos


# --- Construcción de la UI ---

func _build_ui() -> void:
	_view = PassiveTreeView.new()
	add_child(_view)
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.node_hovered.connect(_on_node_hovered)
	_view.node_clicked.connect(_on_node_clicked)
	_view.ascendancy_clicked.connect(func() -> void:
		_ascendancy_panel.allow_change = standalone
		_ascendancy_panel.open(_character))

	var top := PanelContainer.new()
	_top_bar = top
	add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 4)
	top.add_child(rows)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)
	rows.add_child(bar)
	# Segunda fila: planificador (T83); plegable en móvil (Fase 4).
	_plan_row = HBoxContainer.new()
	_plan_row.add_theme_constant_override("separation", 8)
	rows.add_child(_plan_row)
	var plan_row := _plan_row
	_plan_button = Button.new()
	_plan_button.text = "Modo plan"
	_plan_button.toggle_mode = true
	_plan_button.tooltip_text = "Marca nodos sin gastar puntos para ver el camino. Click izq.: planear hasta ahí · Click der.: quitar del plan."
	_plan_button.toggled.connect(func(on: bool) -> void:
		plan_mode = on
		_refresh())
	plan_row.add_child(_plan_button)
	_apply_button = Button.new()
	_apply_button.text = "Aplicar plan"
	_apply_button.pressed.connect(apply_plan)
	plan_row.add_child(_apply_button)
	_clear_plan_button = Button.new()
	_clear_plan_button.text = "Borrar plan"
	_clear_plan_button.pressed.connect(func() -> void:
		_plan.clear_plan()
		_refresh())
	plan_row.add_child(_clear_plan_button)
	_undo_button = Button.new()
	_undo_button.text = "Deshacer (Ctrl+Z)"
	_undo_button.pressed.connect(undo)
	plan_row.add_child(_undo_button)
	_redo_button = Button.new()
	_redo_button.text = "Rehacer (Ctrl+Y)"
	_redo_button.pressed.connect(redo)
	plan_row.add_child(_redo_button)
	var export_button := Button.new()
	export_button.text = "Copiar build"
	export_button.tooltip_text = "Copia la build (lo asignado y lo planeado) como código de texto al portapapeles."
	export_button.pressed.connect(export_build)
	plan_row.add_child(export_button)
	var import_button := Button.new()
	import_button.text = "Pegar build"
	import_button.tooltip_text = "Carga una build desde el código del portapapeles. En partida, queda como plan (no regala puntos)."
	import_button.pressed.connect(func() -> void: import_build(DisplayServer.clipboard_get()))
	plan_row.add_child(import_button)
	_plan_label = _make_label("")
	_plan_label.add_theme_color_override("font_color", PassiveTreeView.COLOR_PLANNED)
	plan_row.add_child(_plan_label)

	_close_button = Button.new()
	_close_button.text = "Cerrar (P)"
	_close_button.pressed.connect(func() -> void: closed.emit())
	bar.add_child(_close_button)

	var class_label := _make_label("Clase:")
	bar.add_child(class_label)
	_class_option = OptionButton.new()
	_class_option.item_selected.connect(_select_class)
	bar.add_child(_class_option)


	var level_label := _make_label("Nivel:")
	bar.add_child(level_label)
	_level_spin = SpinBox.new()
	_level_spin.min_value = 1
	_level_spin.max_value = CharacterData.MAX_LEVEL
	_level_spin.value = 40
	_level_spin.value_changed.connect(func(v: float) -> void: _character.set_level(int(v)))
	bar.add_child(_level_spin)
	_standalone_controls.assign([class_label, _class_option, level_label, _level_spin])

	_points_label = _make_label("")
	bar.add_child(_points_label)

	_guide_button = Button.new()
	_guide_button.text = "★ Ruta sugerida"
	_guide_button.tooltip_text = "Elige entre 2 rutas recomendadas por ascendencia para tu clase."
	_guide_button.pressed.connect(_open_route_picker)
	bar.add_child(_guide_button)

	_stats_toggle = Button.new()
	_stats_toggle.text = "Stats"
	_stats_toggle.visible = false
	_stats_toggle.custom_minimum_size = Vector2(78, 40)
	_stats_toggle.pressed.connect(func() -> void:
		if _side_panel:
			_side_panel.visible = not _side_panel.visible)
	bar.add_child(_stats_toggle)

	_plan_toggle = Button.new()
	_plan_toggle.text = "⋯ Plan"
	_plan_toggle.visible = false
	_plan_toggle.custom_minimum_size = Vector2(82, 40)
	_plan_toggle.pressed.connect(func() -> void:
		if _plan_row:
			_plan_row.visible = not _plan_row.visible)
	bar.add_child(_plan_toggle)

	var reset := Button.new()
	reset.text = "Reiniciar árbol"
	reset.pressed.connect(reset_tree)
	bar.add_child(reset)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Buscar: vida, fuego, crítico..."
	_search_edit.custom_minimum_size.x = 220
	_search_edit.clear_button_enabled = true
	_search_edit.text_changed.connect(_on_search_changed)
	_search_edit.text_submitted.connect(func(_t: String) -> void: _focus_next_match())
	bar.add_child(_search_edit)
	_search_label = _make_label("")
	_search_label.add_theme_color_override("font_color", Color("e8d070"))
	bar.add_child(_search_label)

	_status_label = _make_label("")
	_status_label.add_theme_color_override("font_color", Color("e06c6c"))
	bar.add_child(_status_label)

	_hint_label = _make_label("Click izq.: asignar  ·  Click der.: quitar (cuesta tokens)  ·  Arrastrar: mover  ·  Rueda: zoom  ·  Enter: siguiente resultado")
	add_child(_hint_label)
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hint_label.position += Vector2(12, -12)
	_hint_label.add_theme_color_override("font_color", UiStyle.MUTED)

	_side_panel = PanelContainer.new()
	var side := _side_panel
	add_child(side)
	side.anchor_left = 1.0
	side.anchor_right = 1.0
	side.anchor_bottom = 1.0
	side.offset_left = -380.0
	side.offset_right = -10.0
	side.offset_top = 100.0   # debajo de las dos filas de botones
	side.offset_bottom = -10.0
	side.add_theme_stylebox_override("panel", _make_panel_style())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	side.add_child(scroll)
	_stats_label = RichTextLabel.new()
	_stats_label.bbcode_enabled = true
	_stats_label.fit_content = true
	_stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_stats_label)

	# Controles rápidos de zoom y centrado para un pulgar en móvil (Fase 4).
	_zoom_box = HBoxContainer.new()
	_zoom_box.add_theme_constant_override("separation", 6)
	_zoom_box.visible = false
	add_child(_zoom_box)
	_zoom_box.anchor_left = 1.0
	_zoom_box.anchor_right = 1.0
	_zoom_box.anchor_top = 1.0
	_zoom_box.anchor_bottom = 1.0
	_zoom_box.offset_left = -210.0
	_zoom_box.offset_right = -14.0
	_zoom_box.offset_top = -60.0
	_zoom_box.offset_bottom = -14.0
	for spec in [["−", func() -> void: _view.zoom_by(0.8)], ["+", func() -> void: _view.zoom_by(1.25)], ["◎", func() -> void:
		if _character:
			_view.center_on(GameData.passive_tree.get_node_data(_character.passives.start_node_id).position)]]:
		var zb := Button.new()
		zb.text = spec[0]
		zb.custom_minimum_size = Vector2(58, 44)
		zb.pressed.connect(spec[1])
		_zoom_box.add_child(zb)

	# Tarjeta inferior fija (bottom sheet) para asignar/quitar nodos en táctil (Fase 4).
	_touch_sheet = PanelContainer.new()
	_touch_sheet.visible = false
	_touch_sheet.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_touch_sheet)
	_touch_sheet.anchor_left = 0.0
	_touch_sheet.anchor_right = 1.0
	_touch_sheet.anchor_top = 1.0
	_touch_sheet.anchor_bottom = 1.0
	_touch_sheet.offset_left = 14.0
	_touch_sheet.offset_right = -224.0
	_touch_sheet.offset_top = -188.0
	_touch_sheet.offset_bottom = -14.0
	var sheet_box := HBoxContainer.new()
	sheet_box.add_theme_constant_override("separation", 12)
	_touch_sheet.add_child(sheet_box)
	var sheet_scroll := ScrollContainer.new()
	sheet_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet_box.add_child(sheet_scroll)
	_touch_sheet_label = RichTextLabel.new()
	_touch_sheet_label.bbcode_enabled = true
	_touch_sheet_label.fit_content = true
	_touch_sheet_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_scroll.add_child(_touch_sheet_label)
	var sheet_btns := VBoxContainer.new()
	sheet_btns.add_theme_constant_override("separation", 6)
	sheet_btns.alignment = BoxContainer.ALIGNMENT_CENTER
	sheet_box.add_child(sheet_btns)
	_touch_assign_btn = Button.new()
	_touch_assign_btn.text = "Asignar"
	_touch_assign_btn.custom_minimum_size = Vector2(150, 44)
	TouchPointer.gold(_touch_assign_btn)
	_touch_assign_btn.pressed.connect(func() -> void:
		if _touch_node_id != -1:
			_on_node_clicked(_touch_node_id, MOUSE_BUTTON_LEFT)
			_update_touch_sheet(_touch_node_id))
	sheet_btns.add_child(_touch_assign_btn)
	_touch_refund_btn = Button.new()
	_touch_refund_btn.text = "Quitar"
	_touch_refund_btn.custom_minimum_size = Vector2(150, 42)
	_touch_refund_btn.pressed.connect(func() -> void:
		if _touch_node_id != -1:
			_on_node_clicked(_touch_node_id, MOUSE_BUTTON_RIGHT)
			_update_touch_sheet(_touch_node_id))
	sheet_btns.add_child(_touch_refund_btn)
	var sheet_close := Button.new()
	sheet_close.text = "Ocultar"
	sheet_close.custom_minimum_size = Vector2(150, 38)
	sheet_close.pressed.connect(func() -> void:
		_touch_node_id = -1
		_touch_sheet.visible = false)
	sheet_btns.add_child(sheet_close)

	_tooltip = PanelContainer.new()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.visible = false
	_tooltip.add_theme_stylebox_override("panel", _make_panel_style())
	add_child(_tooltip)
	_tooltip_label = RichTextLabel.new()
	_tooltip_label.bbcode_enabled = true
	_tooltip_label.fit_content = true
	_tooltip_label.custom_minimum_size = Vector2(340, 0)
	_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.add_child(_tooltip_label)

	_ascendancy_panel = AscendancyPanel.new()
	_ascendancy_panel.theme = UiStyle.make_theme()
	add_child(_ascendancy_panel)
	_ascendancy_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ascendancy_panel.changed.connect(_refresh)

func _make_panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiStyle.PANEL, 0.95)
	style.border_color = UiStyle.BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(12)
	return style


func _make_label(text: String) -> Label:
	var l := Label.new()
	l.text = text
	return l


# --- Eventos ---

func _select_class(index: int) -> void:
	var character := CharacterData.new(GameData.classes[index], GameData.passive_tree)
	character.set_level(int(_level_spin.value))
	show_character(character)


func show_character(character: CharacterData) -> void:
	if _character:
		_character.stats_changed.disconnect(_refresh)
	_character = character
	_character.stats_changed.connect(_refresh)

	_ascendancy_panel.visible = false
	_plan = PassivePlan.new(_character.passives)
	_session_nodes.clear()
	# Fondo por región de clase (T85): el color de cada clase alrededor de su inicio.
	var regions := {}
	for cdef in GameData.classes:
		var sid := GameData.passive_tree.get_start_node_for_class(StringName(cdef["id"]))
		if sid != -1:
			regions[sid] = Color(String(cdef.get("color", "8b949e")))
	_view.region_colors = regions
	_view.setup(_character.passives)
	var start := GameData.passive_tree.get_node_data(_character.passives.start_node_id)
	_view.center_on.call_deferred(start.position)
	_refresh()



func _on_node_clicked(id: int, button: MouseButton) -> void:
	var alloc := _character.passives
	if button == MOUSE_BUTTON_LEFT and alloc.is_allocated(id) and alloc.tree.get_node_data(id).is_mastery():
		_open_mastery_menu(id)
		return
	if button == MOUSE_BUTTON_LEFT and alloc.is_allocated(id) and alloc.tree.is_socket(id):
		_open_chip_menu(id)
		return
	if plan_mode:
		# Modo plan (T83): marcar y quitar sin gastar puntos.
		if button == MOUSE_BUTTON_LEFT and not alloc.is_allocated(id) and not _plan.is_planned(id):
			if _plan.plan_path(id) == 0:
				_flash("No hay camino hasta ese nodo")
		elif button == MOUSE_BUTTON_RIGHT and _plan.is_planned(id):
			if not _plan.unplan(id):
				_flash("Quitarlo dejaría otros nodos del plan sin conexión")
		_refresh()
		_on_node_hovered(id)
		return
	if button == MOUSE_BUTTON_LEFT and not alloc.is_allocated(id):
		var path := alloc.find_path(id)
		if path.size() > 0 and path.size() > _character.passive_points_available():
			_flash("Puntos insuficientes: necesitas %d" % path.size())
		elif path.size() > 0:
			_plan.push_history()
			alloc.allocate_path(id, _character.passive_points_available())
			for pid in path:
				_session_nodes[pid] = true
			_refresh()
	elif button == MOUSE_BUTTON_RIGHT and alloc.is_allocated(id):
		refund_node(id)
	_on_node_hovered(id)


## Quitar un nodo: gratis en el planificador suelto y para lo asignado desde que
## se abrió el árbol; si no, cuesta tokens (T83).
func refund_node(id: int) -> bool:
	var alloc := _character.passives
	if not alloc.can_refund(id):
		_flash("No se puede quitar: desconectaría otros nodos")
		return false
	var cost := refund_cost([id])
	if cost > 0 and not _character.spend_tokens(cost):
		_flash("Quitar ese nodo cuesta %d tokens (te faltan %d)" % [cost, cost - _character.tokens])
		return false
	_plan.push_history()
	alloc.refund(id)
	_session_nodes.erase(id)
	if cost > 0:
		Sfx.play("coin", -6.0, 0.8)
		_flash("Nodo quitado por %d tokens" % cost)
	_refresh()
	return true


## Lo que cuesta quitar estos nodos (0 en el planificador suelto o si se asignaron en esta visita).
func refund_cost(ids: Array) -> int:
	if standalone or _character.flags.has("free_respec"):
		return 0   # tras cambiar el árbol, la primera reasignación es gratis
	var n := 0
	for id in ids:
		if not _session_nodes.has(int(id)):
			n += 1
	return n * Economy.passive_refund_cost(_character.level)


## Reiniciar el árbol: en partida cuesta lo que quitar cada nodo (los de esta visita, gratis).
func reset_tree() -> void:
	var ids := _character.passives.get_allocated_ids().filter(func(i: int) -> bool: return i != _character.passives.start_node_id)
	var cost := refund_cost(ids)
	if cost > 0 and not _character.spend_tokens(cost):
		_flash("Reiniciar el árbol cuesta %d tokens (te faltan %d)" % [cost, cost - _character.tokens])
		return
	_plan.push_history()
	_character.passives.reset()
	_session_nodes.clear()
	if cost > 0:
		_flash("Árbol reiniciado por %d tokens" % cost)
	_refresh()


func apply_plan() -> void:
	var before := {}
	for id in _character.passives.get_allocated_ids():
		before[id] = true
	var spent := _plan.apply(_character.passive_points_available())
	if spent == 0:
		_flash("Nada que aplicar: sin plan o sin puntos" if _plan.planned_ids().is_empty() or _character.passive_points_available() <= 0 else "El plan no conecta con lo asignado")
	for id in _character.passives.get_allocated_ids():
		if not before.has(id):
			_session_nodes[id] = true   # asignado en esta visita: se puede quitar gratis
	_refresh()


func undo() -> void:
	if _plan.undo():
		_refresh()


func redo() -> void:
	if _plan.redo():
		_refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or not (event as InputEventKey).ctrl_pressed:
		return
	match (event as InputEventKey).keycode:
		KEY_Z:
			undo()
			get_viewport().set_input_as_handled()
		KEY_Y:
			redo()
			get_viewport().set_input_as_handled()


## Copia la build (asignado + planeado y maestrías) al portapapeles como texto.
func export_build() -> String:
	var ids: Array = _character.passives.get_allocated_ids()
	ids.append_array(_plan.planned_ids())
	var code := PassivePlan.export_code(_character.passives.tree, String(_character.class_def["id"]), ids, _character.passives.mastery_choices_dict())
	DisplayServer.clipboard_set(code)
	_flash("Build copiada al portapapeles (%d nodos)" % (ids.size() - 1))
	return code


## Carga una build de un código: en el planificador suelto, tal cual (cambia de
## clase si hace falta); en partida, queda como plan (no regala puntos).
func import_build(code: String) -> bool:
	var data := PassivePlan.import_code(_character.passives.tree, code)
	if data.get("error", "") == "old":
		_flash("Ese código es del árbol viejo (%s): con el árbol 2.0 hay que hacer la build de nuevo" % PassivePlan.OLD_CODE_PREFIX)
		return false
	if data.is_empty():
		_flash("Ese texto no es un código de build (empieza por %s)" % PassivePlan.CODE_PREFIX)
		return false
	if int(data.get("dropped", 0)) > 0:
		_flash.call_deferred("Aviso: %d nodos de esa build ya no existen y se han quitado" % int(data["dropped"]))
	if String(data["class"]) != String(_character.class_def["id"]):
		if not standalone:
			_flash("Esa build es de otra clase")
			return false
		for k in GameData.classes.size():
			if String(GameData.classes[k]["id"]) == String(data["class"]):
				_class_option.select(k)
				_select_class(k)
	if standalone:
		_plan.push_history()
		_character.passives.load_mastery_choices(data["masteries"])
		_character.passives.load_ids(data["ids"])
		_flash("Build cargada")
	else:
		var n := _plan.set_plan(data["ids"])
		plan_mode = true
		_plan_button.set_pressed_no_signal(true)
		_flash("Build cargada como plan: %d nodos por asignar" % n)
	_refresh()
	return true


## Menú de una maestría asignada: elegir uno de sus bonos (gratis, se puede
## cambiar cuando quieras); si además es ranura de chip, también el chip.
func _open_mastery_menu(node_id: int) -> void:
	var alloc := _character.passives
	var node := alloc.tree.get_node_data(node_id)
	var menu := PopupMenu.new()
	menu.theme = UiStyle.make_theme()
	for k in node.choices.size():
		var mods := PackedStringArray()
		for m in node.choices[k]["mods"]:
			mods.append(m.describe())
		menu.add_radio_check_item("%s: %s" % [node.choices[k]["name"], ", ".join(mods)])
		menu.set_item_checked(k, alloc.mastery_choice(node_id) == k)
	if alloc.tree.is_socket(node_id):
		menu.add_separator()
		menu.add_item("Chip de expansión...")
	add_child(menu)
	menu.index_pressed.connect(func(k: int) -> void:
		if k < node.choices.size():
			_plan.push_history()
			alloc.set_mastery_choice(node_id, k)
			Sfx.play("coin", -8.0, 1.2)
			_refresh()
		else:
			_open_chip_menu.call_deferred(node_id))
	menu.popup_hide.connect(menu.queue_free)
	menu.position = Vector2i(get_global_mouse_position()) + Vector2i(get_window().position)
	menu.popup()


## Menú de la ranura de chip: engastar uno de la bolsa o sacar el que hay.
func _open_chip_menu(node_id: int) -> void:
	var inv := _character.inventory
	var menu := PopupMenu.new()
	menu.theme = UiStyle.make_theme()
	var actions: Array = []
	if inv.chips.has(node_id):
		menu.add_item("Sacar «%s» a la bolsa" % (inv.chips[node_id] as Item).display_name())
		actions.append(-1)
	for i in inv.bag.size():
		if inv.bag[i] is ExpansionChip:
			var chip: ExpansionChip = inv.bag[i]
			var mods := PackedStringArray()
			for m in chip.chip_modifiers(""):
				mods.append(m.describe())
			menu.add_item("Engastar «%s»: %s" % [chip.display_name(), ", ".join(mods)])
			actions.append(i)
	if actions.is_empty():
		_flash("No tienes chips de expansión en la bolsa. Caen de los enemigos (más de los raros y únicos).")
		menu.queue_free()
		return
	add_child(menu)
	menu.id_pressed.connect(func(k: int) -> void:
		if actions[k] == -1:
			if not inv.unsocket_chip(node_id):
				_flash("La bolsa está llena: haz sitio para sacar el chip.")
		else:
			inv.socket_chip(actions[k], node_id)
			Sfx.play("coin", -6.0, 1.4)
		_refresh())
	menu.popup_hide.connect(menu.queue_free)
	menu.position = Vector2i(get_global_mouse_position()) + Vector2i(get_window().position)
	menu.popup()


func _on_node_hovered(id: int) -> void:
	_hovered_id = id
	if id == -1:
		_tooltip.hide()
		return
	if Touch.shown():
		_tooltip.hide()
		_update_touch_sheet(id)
		return
	_tooltip_label.text = _build_tooltip(GameData.passive_tree.get_node_data(id))
	_tooltip.reset_size()
	_tooltip.show()


## Actualiza la tarjeta inferior táctil (Fase 4) con los datos del nodo tocado.
func _update_touch_sheet(id: int) -> void:
	if _touch_sheet == null or _character == null or id == -1:
		return
	_touch_node_id = id
	var alloc := _character.passives
	var node := alloc.tree.get_node_data(id)
	_touch_sheet_label.text = _build_tooltip(node)
	var on := alloc.is_allocated(id)
	var path := alloc.find_path(id) if not on else []
	_touch_assign_btn.visible = not on and path.size() > 0
	if _touch_assign_btn.visible:
		var enough := path.size() <= _character.passive_points_available()
		_touch_assign_btn.text = "Asignar (%d pt%s)" % [path.size(), "" if path.size() == 1 else "s"]
		_touch_assign_btn.disabled = not enough
	_touch_refund_btn.visible = on and alloc.can_refund(id)
	if on and (node.is_mastery() or alloc.tree.is_socket(id)):
		_touch_assign_btn.visible = true
		_touch_assign_btn.disabled = false
		_touch_assign_btn.text = "Elegir maestría" if node.is_mastery() else "Chip de expansión"
	_touch_sheet.visible = true


## Muestra las 2 rutas sugeridas de la clase (una por ascendencia) para elegir con un toque.
func _open_route_picker() -> void:
	if _character == null:
		return
	var routes := PassivePlan.routes_for_class(String(_character.class_def.get("id", "")))
	var menu := PopupMenu.new()
	menu.theme = UiStyle.make_theme()
	for k in routes.size():
		menu.add_item("★ %s" % String(routes[k]["name"]), k)
	add_child(menu)
	menu.id_pressed.connect(func(k: int) -> void: plan_suggested_route(k))
	menu.popup_hide.connect(menu.queue_free)
	var pos := _guide_button.get_screen_position() + Vector2(0, _guide_button.size.y + 4.0)
	menu.position = Vector2i(pos)
	menu.popup()


## ★ Ruta sugerida (Fase 4 + Bloque 3): traza automáticamente un plan guiado hacia los
## 3 notables afines a la ascendencia elegida + la piedra angular más cercana.
func plan_suggested_route(route_index := 0) -> int:
	if _character == null or _plan == null:
		return 0
	var alloc := _character.passives
	var tree := alloc.tree
	var start_pos := tree.get_node_data(alloc.start_node_id).position
	var routes := PassivePlan.routes_for_class(String(_character.class_def.get("id", "")))
	var route: Dictionary = routes[clampi(route_index, 0, routes.size() - 1)]
	var wanted: Array = route.get("themes", [])
	var candidates: Array = []
	var keystones: Array = []
	for id in tree.nodes:
		var n: PassiveNode = tree.nodes[id]
		if alloc.is_allocated(n.id):
			continue
		var dist := n.position.distance_squared_to(start_pos)
		if n.kind == PassiveNode.Kind.NOTABLE:
			# Prioriza las temáticas de la ascendencia elegida; si no hay afines cerca, cae a distancia pura.
			var score := dist * (0.25 if (not wanted.is_empty() and wanted.has(n.theme)) else 1.0)
			candidates.append({"id": n.id, "score": score, "pos": n.position})
		elif n.kind == PassiveNode.Kind.KEYSTONE:
			keystones.append({"id": n.id, "score": dist, "pos": n.position})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) < float(b["score"]))
	keystones.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["score"]) < float(b["score"]))
	_plan.clear_plan()
	var added := 0
	var first_pos := start_pos
	for k in mini(3, candidates.size()):
		var n_added := _plan.plan_path(int(candidates[k]["id"]))
		if n_added > 0:
			if added == 0:
				first_pos = candidates[k]["pos"]
			added += n_added
	# Añade la piedra angular más cercana si queda dentro de un presupuesto razonable (≤ 18 nodos extra).
	if not keystones.is_empty():
		var kpath := _plan.shadow.find_path(int(keystones[0]["id"]))
		if kpath.size() > 0 and kpath.size() <= 18:
			added += _plan.plan_path(int(keystones[0]["id"]))
	if added > 0:
		_view.center_on(first_pos)
		_flash("★ %s marcada en cian (%d nodos). Toca «Aplicar plan» o sigue la ruta." % [route["name"], added])
		if _plan_row and Touch.shown():
			_plan_row.visible = true
	else:
		_flash("Ya tienes asignados los notables de esta ruta.")
	_refresh()
	return added


func _flash(message: String) -> void:
	_status_label.text = message
	get_tree().create_timer(2.5).timeout.connect(func() -> void:
		if _status_label.text == message:
			_status_label.text = "")


func _refresh() -> void:
	var available := _character.passive_points_available()
	_view.available_points = available if not plan_mode else 99999   # en el plan no hay tope
	_view.chips = _character.inventory.chips
	# Plan (T83): lo planeado se dibuja con anillo cian; en modo plan el camino sale de lo planeado.
	if _plan:
		_plan.refresh()
		var planned := {}
		for id in _plan.planned_ids():
			planned[id] = true
		_view.planned = planned
		_view.path_source = _plan.shadow if plan_mode else null
		var n := planned.size()
		_plan_label.text = ("Plan: %d nodo%s%s" % [n, "" if n == 1 else "s", ("  ·  te faltan %d puntos" % _plan.points_missing(available)) if _plan.points_missing(available) > 0 else ""]) if n > 0 else ("Modo plan: click en un nodo para planear el camino" if plan_mode else "")
		_apply_button.disabled = n == 0 or available <= 0
		_clear_plan_button.disabled = n == 0
		_undo_button.disabled = not _plan.can_undo()
		_redo_button.disabled = not _plan.can_redo()
	_view.queue_redraw()
	_points_label.text = "Puntos: %d / %d" % [available, _character.passive_points_total()]
	if _character.ascendancy_points_total() > 0:
		_points_label.text += "   ·   Ascendencia: %d / %d" % [_character.ascendancy_points_available(), _character.ascendancy_points_total()]
	var asc_pending := _character.can_choose_ascendancy() or (not _character.ascendancy_def.is_empty() and _character.ascendancy_points_available() > 0)
	_view.ascendancy_info = {"unlocked": _character.level >= CharacterData.ASCENDANCY_LEVEL, "pending": asc_pending,
		"name": _character.ascendancy_def.get("name", "Elegir ascendencia")}
	_points_label.add_theme_color_override("font_color", Color("e06c6c") if available < 0 else UiStyle.TEXT)
	_stats_label.text = _build_stats_text()
	if _hovered_id != -1:
		_on_node_hovered(_hovered_id)


# --- Textos ---

func _build_tooltip(node: PassiveNode) -> String:
	var alloc := _character.passives
	var tree := alloc.tree
	var title_color := PassiveTreeView.border_color(node)
	if node.theme != "" and node.kind != PassiveNode.Kind.CLASS_START:
		title_color = tree.theme_color(node.theme).lightened(0.2)
	var subtitle := node.label()
	if node.cluster != "":
		subtitle += " · " + tree.cluster_name(node.cluster)
	elif node.kind == PassiveNode.Kind.MINOR:
		subtitle += " · camino"
	var t := "[b][color=#%s]%s[/color][/b]\n[color=#8b949e]%s[/color]\n" % [
		title_color.to_html(false), node.title, subtitle]
	for m in node.mods:
		t += "• %s\n" % m.describe()
	if node.is_mastery():
		var chosen := alloc.mastery_choice(node.id)
		for k in node.choices.size():
			var on := k == chosen and alloc.is_allocated(node.id)
			t += "[color=#%s]%s %s[/color]\n" % ["8ae0c0" if on else "8b949e", "◆" if on else "◇", node.choices[k]["name"]]
			for m in node.choices[k]["mods"]:
				t += "[color=#%s]    • %s[/color]\n" % ["e6edf3" if on else "8b949e", m.describe()]
		t += "[color=#8b949e]%s[/color]\n" % ("Click izquierdo: elegir el bono (gratis, cuando quieras)" if alloc.is_allocated(node.id) else "Asígnala y elige uno de los tres bonos")
	if node.flavor != "":
		t += "\n[i][color=#a08f6a]%s[/color][/i]\n" % node.flavor
	# Piedras que chocan (T92): avisa si ya tienes la otra.
	if not node.conflicts.is_empty():
		var clash := alloc.conflicts_with(node.id)
		if clash.is_empty():
			t += "[color=#8b949e]Choca con: %s[/color]\n" % ", ".join(node.conflicts)
		else:
			t += "[color=#e06c6c]⚠ Choca con %s, que ya tienes asignada[/color]\n" % ", ".join(clash)
	# Constelación (T84): qué atributos pide y si los tienes.
	if not node.requires.is_empty():
		var names := {"strength": "Fuerza", "dexterity": "Destreza", "intelligence": "Inteligencia"}
		var parts := PackedStringArray()
		for key in node.requires:
			var have := _character.stats.get_value(StringName(key))
			parts.append("[color=#%s]%s %d (tienes %d)[/color]" % ["6fd36b" if have >= float(node.requires[key]) else "e06c6c",
				names.get(key, key), int(node.requires[key]), int(have)])
		t += "\n[color=#c9a7f0]✦ %s[/color]: pide %s. Sus nodos dan más.\n" % [node.constellation, "  ·  ".join(parts)]
		if not node.complete_mods.is_empty():
			var whole := alloc.constellation_complete(node.constellation)
			t += "[color=#%s]Completa (%d nodos):[/color]\n" % ["c9a7f0" if whole else "8b949e", tree.constellations.get(node.constellation, []).size()]
			for m in node.complete_mods:
				t += "[color=#%s]    • %s[/color]\n" % ["e6edf3" if whole else "8b949e", m.describe()]
	if tree.is_socket(node.id):
		var chip: ExpansionChip = _character.inventory.chips.get(node.id, null)
		if chip:
			t += "\n[color=#%s]Chip: %s[/color]\n" % [Rarity.item_color(chip.rarity).to_html(false), chip.display_name()]
			for m in chip.chip_modifiers(""):
				t += "  [color=#a8c8ff]• %s[/color]\n" % m.describe()
		else:
			t += "\n[color=#c8a050]Ranura de chip de expansión vacía[/color]\n"
		t += "[color=#8b949e]%s[/color]\n" % ("Click izquierdo: engastar o sacar un chip" if alloc.is_allocated(node.id) else "Asígnala para poder engastar un chip")
	t += "\n"
	if node.kind == PassiveNode.Kind.CLASS_START:
		t += "[color=#8b949e]Punto de inicio[/color]"
	elif alloc.is_allocated(node.id):
		if alloc.can_refund(node.id):
			t += "[color=#8b949e]Click derecho para quitar[/color]"
		else:
			t += "[color=#e06c6c]No se puede quitar: desconectaría otros nodos[/color]"
	else:
		var cost := alloc.find_path(node.id).size()
		if cost == 0:
			t += "[color=#e06c6c]No alcanzable[/color]"
		elif cost > _character.passive_points_available():
			t += "[color=#e06c6c]Coste: %d punto(s). No tienes suficientes[/color]" % cost
		else:
			t += "[color=#6fb36b]Coste: %d punto(s). Click izquierdo para asignar[/color]" % cost
	return t


func _build_stats_text() -> String:
	var s := _character.stats
	var c := _character.class_def
	var t := "[font_size=22][b]%s[/b][/font_size]\n[i][color=#a08f6a]%s[/color][/i]\n" % [c["name"], c["description"]]
	if not _character.ascendancy_def.is_empty():
		var a := _character.ascendancy_def
		t += "\n[b][color=#2dd4bf]%s[/color][/b]\n[i][color=#a08f6a]%s[/color][/i]\n" % [a["name"], a["description"]]
		var passives: Array = a.get("passives", [])
		# Los menores se repiten por el árbol: se agrupan por nombre («Pairing ×2»).
		var counts := {}
		var order: Array[int] = []
		for i in _character.ascendancy_nodes:
			var n: String = passives[i]["name"]
			if not counts.has(n):
				order.append(i)
			counts[n] = int(counts.get(n, 0)) + 1
		for i in order:
			var n: String = passives[i]["name"]
			t += "[b]%s[/b]%s\n" % [n, "  ×%d" % counts[n] if counts[n] > 1 else ""]
			for md in passives[i].get("mods", []):
				t += "   • %s\n" % Modifier.from_dict(md).describe()
		if _character.ascendancy_points_available() > 0:
			t += "[color=#ffd84a]Tienes %d punto(s) de ascendencia: pulsa el medallón.[/color]\n" % _character.ascendancy_points_available()
	elif _character.can_choose_ascendancy():
		t += "\n[color=#ffd84a]Ya puedes elegir tu ascendencia: pulsa el medallón junto a tu clase.[/color]\n"

	t += _tree_summary()
	t += "\n[b]Atributos[/b]\n"
	t += _line("Fuerza", "%d" % s.get_value(Stat.STRENGTH))
	t += _line("Destreza", "%d" % s.get_value(Stat.DEXTERITY))
	t += _line("Inteligencia", "%d" % s.get_value(Stat.INTELLIGENCE))

	t += "\n[b]Defensa[/b]\n"
	t += _line("Vida", "%d" % s.get_value(Stat.LIFE))
	t += _line("Maná", "%d" % s.get_value(Stat.MANA))
	t += _line("Escudo de energía", "%d" % s.get_value(Stat.ENERGY_SHIELD))
	t += _line("Regeneración de vida", "%.1f/s" % s.get_value(Stat.LIFE_REGEN))
	t += _line("Armadura", "%d" % s.get_value(Stat.ARMOUR))
	t += _line("Evasión", "%d" % s.get_value(Stat.EVASION))
	t += _line("Bloqueo", "%d%%" % s.get_value(Stat.BLOCK_CHANCE))
	for res in [Stat.FIRE_RES, Stat.COLD_RES, Stat.LIGHTNING_RES, Stat.CHAOS_RES]:
		var raw := s.get_value(res)
		var shown := minf(raw, Stat.RESISTANCE_CAP)
		var extra := "  [color=#8b949e](%d%% sin tope)[/color]" % raw if raw > Stat.RESISTANCE_CAP else ""
		t += _line(Stat.display_name(res), "%d%%%s" % [shown, extra])

	t += "\n[b]Ofensiva[/b]\n"
	t += _damage_line("Daño físico (cuerpo a cuerpo)", Stat.PHYSICAL_DAMAGE, [Stat.TAG_ATTACK, Stat.TAG_MELEE])
	t += _damage_line("Daño físico (proyectiles)", Stat.PHYSICAL_DAMAGE, [Stat.TAG_ATTACK, Stat.TAG_PROJECTILE])
	t += _damage_line("Daño de fuego (hechizos)", Stat.FIRE_DAMAGE, [Stat.TAG_SPELL])
	t += _damage_line("Daño de frío (hechizos)", Stat.COLD_DAMAGE, [Stat.TAG_SPELL])
	t += _damage_line("Daño de rayo (hechizos)", Stat.LIGHTNING_DAMAGE, [Stat.TAG_SPELL])
	t += _damage_line("Daño de caos", Stat.CHAOS_DAMAGE, [])
	t += _damage_line("Daño de esbirros", Stat.MINION_DAMAGE, [])
	t += _line("Velocidad de ataque", _total_pct(Stat.ATTACK_SPEED))
	t += _line("Velocidad de lanzamiento", _total_pct(Stat.CAST_SPEED))
	t += _line("Prob. de crítico", _total_pct(Stat.CRIT_CHANCE))
	t += _line("Multiplicador de crítico", "%d%%" % s.get_value(Stat.CRIT_MULTIPLIER))
	t += _line("Precisión", "%d" % s.get_value(Stat.ACCURACY))
	t += _line("Área de efecto", _total_pct(Stat.AREA_OF_EFFECT))
	t += _line("Velocidad de movimiento", "%d%%" % s.get_value(Stat.MOVEMENT_SPEED))
	t += _line("Robo de vida", "%.1f%%" % s.get_value(Stat.LIFE_LEECH))
	return t


## Suma de todo lo asignado en el árbol, agrupado por efecto (como el resumen de PoE).
func _tree_summary() -> String:
	var totals := {}   # "stat|tipo|tags" -> [Modifier de ejemplo, suma]
	for m in _character.passives.collect_modifiers():
		var tag_names := PackedStringArray()
		for tag in m.tags:
			tag_names.append(String(tag))
		tag_names.sort()
		var key := "%s|%d|%s" % [m.stat, m.type, ",".join(tag_names)]
		if totals.has(key):
			totals[key][1] += m.value
		else:
			totals[key] = [m, m.value]
	if totals.is_empty():
		return "\n[b]Bonificaciones del árbol[/b]\n[color=#8b949e]Nada asignado todavía. Tu potencial, intacto.[/color]\n"
	var lines: Array = []
	for key in totals:
		var sample: Modifier = totals[key][0]
		var total := Modifier.new(sample.stat, sample.type, totals[key][1], sample.tags)
		lines.append(total.describe())
	lines.sort()
	return "\n[b]Bonificaciones del árbol[/b]  [color=#8b949e](%d pasivas)[/color]\n[color=#8888ff]%s[/color]\n" % [
		_character.passives.spent_points(), "\n".join(PackedStringArray(lines))]


# --- Búsqueda ---

## Palabras con las que el buscador también encuentra cada temática: los
## estados por su nombre («veneno», «sangrado», «congelar»...) y los aliados por
## lo que son («torreta», «golem», «aura»...).
const THEME_KEYWORDS := {
	"ignicion": "quemar quemado quemadura incendiar arder estado alterado",
	"sobrecarga": "electrocutar electrocutado electrocucion descarga chispa estado alterado",
	"criogenia": "helar helado congelar congelado congelacion escarcha hielo estado alterado",
	"toxinas": "veneno envenenar envenenado toxico estado alterado",
	"hemorragia": "sangrar sangrado sangrando sangre estado alterado",
	"automatizacion": "torreta dron drones mina automata automatas invocacion invocaciones aliado aliados",
	"legion": "aliado aliados invocacion invocaciones golem esbirro esbirros aura auras reserva",
}

func _on_search_changed(text: String) -> void:
	_search_matches.clear()
	_search_index = -1
	var query := _normalize(text.strip_edges())
	if query.length() >= 2:
		var tree := _character.passives.tree
		for id in tree.nodes:
			var n: PassiveNode = tree.nodes[id]
			var haystack := "%s %s %s %s" % [n.title, tree.theme_name(n.theme), tree.cluster_name(n.cluster), THEME_KEYWORDS.get(n.theme, "")]
			for m in n.mods:
				haystack += " " + m.describe()
			for c in n.choices:   # maestrías: también sus opciones
				haystack += " maestria " + String(c["name"])
				for m in c["mods"]:
					haystack += " " + m.describe()
			if _normalize(haystack).contains(query):
				_search_matches.append(id)
	_view.set_search(_search_matches)
	_search_label.text = "" if query.length() < 2 else "%d coincidencias" % _search_matches.size()


func _focus_next_match() -> void:
	if _search_matches.is_empty():
		return
	_search_index = (_search_index + 1) % _search_matches.size()
	_view.center_on(_character.passives.tree.get_node_data(_search_matches[_search_index]).position)


## Minúsculas y sin tildes, para que "critico" encuentre "Crítico".
static func _normalize(text: String) -> String:
	var t := text.to_lower()
	for pair in [["á", "a"], ["é", "e"], ["í", "i"], ["ó", "o"], ["ú", "u"], ["ü", "u"], ["ñ", "n"]]:
		t = t.replace(pair[0], pair[1])
	return t


func _line(label: String, value: String) -> String:
	return "%s: [color=#e6edf3]%s[/color]\n" % [label, value]


func _damage_line(label: String, stat: StringName, tags: Array) -> String:
	var b := _character.stats.get_breakdown(stat, tags)
	return _line(label, "%s aumento · ×%.2f más" % [_signed_pct(b.increased), b.more])


## Modificador total (aumentos y más combinados) sobre una base del 100%.
func _total_pct(stat: StringName) -> String:
	var b := _character.stats.get_breakdown(stat)
	return _signed_pct(((1.0 + b.increased / 100.0) * b.more - 1.0) * 100.0)


static func _signed_pct(v: float) -> String:
	return "%s%d%%" % ["+" if v >= 0.0 else "", roundi(v)]
