class_name InspectPanel
extends UiWindow
## «Equipo de Lain» (T252): lo que lleva puesto un compañero del grupo y sus placas con
## sus RAM, con los mismos textos que tus propios objetos (ItemTooltip) y, en lo que se
## puede comparar, la comparación con lo que llevas tú. Solo se mira: no se toca nada.

const WIDTH := 620.0

var items: Array = []   # [{slot, item}] ya reconstruidos


func _init(player_name := "", data: Dictionary = {}, db: ItemDatabase = null, mine: CharacterData = null, player_line := "") -> void:
	super()
	title = "Equipo de %s" % player_name
	subtitle = player_line if player_line != "" else "Solo mirar: aquí no se toca nada"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.custom_minimum_size.x = WIDTH
	set_content(box)
	close_requested.connect(queue_free)
	items = rebuild(data, db)
	if items.is_empty():
		var none := UiStyle.label("No lleva nada puesto. Recién egresado, se nota.", 15, UiStyle.MUTED)
		box.add_child(none)
		return
	var last_group := ""
	for entry in items:
		var group := "Placas y RAM" if String(entry["slot"]).begins_with("board") else "Equipo"
		if group != last_group:
			box.add_child(UiStyle.section_header(group))
			last_group = group
		box.add_child(_card(entry, mine))


## Reconstruye los objetos que llegaron por la red; lo que no se puede leer se salta.
static func rebuild(data: Dictionary, db: ItemDatabase) -> Array:
	var out: Array = []
	if db == null:
		return out
	var eq: Dictionary = data.get("equipment", {}) if data.get("equipment") is Dictionary else {}
	var seen := {}
	for slot in Inventory.EQUIP_SLOTS:   # en el orden de la hoja de personaje, con su nombre
		if eq.get(slot) is Dictionary:
			var it := Item.from_dict(eq[slot], db)
			if it != null:
				out.append({"slot": slot, "label": String(Inventory.SLOT_NAMES.get(slot, slot)), "item": it})
			seen[slot] = true
	for slot in eq:   # ranuras que este juego no conoce por nombre (otra versión)
		if not seen.has(slot) and eq[slot] is Dictionary:
			var it := Item.from_dict(eq[slot], db)
			if it != null:
				out.append({"slot": String(slot), "label": String(slot).capitalize(), "item": it})
	var boards: Array = data.get("boards", []) if data.get("boards") is Array else []
	for i in boards.size():
		if boards[i] is Dictionary:
			var board := Item.from_dict(boards[i], db)
			if board != null:
				out.append({"slot": "board%d" % i, "label": "Tecla %d" % (i + 1), "item": board})
	return out


func _card(entry: Dictionary, mine: CharacterData) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.inset_style())
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	card.add_child(col)
	col.add_child(UiStyle.label(String(entry["label"]), 12, UiStyle.MUTED))
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.custom_minimum_size.x = WIDTH - 28.0
	text.mouse_filter = Control.MOUSE_FILTER_PASS   # deslizar con el dedo sobre el texto desplaza la ventana
	var item: Item = entry["item"]
	text.text = ItemTooltip.build_text(item, mine, mine != null and ItemTooltip.wants_compare(item))
	col.add_child(text)
	return card
