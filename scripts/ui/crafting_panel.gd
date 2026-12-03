class_name CraftingPanel
extends UiWindow
## Mesa de crafteo de Mario: eliges un objeto equipado, ves sus afijos y usas o
## compras parches (Crafting). El hotfix fija el afijo elegido en la lista.

var character: CharacterData
var generator: ItemGenerator
var _slot_pick: OptionButton
var _affix_pick: OptionButton
var _text: RichTextLabel
var _msg: Label
var _rows: VBoxContainer
var _slots: Array[String] = []
var _history: Label
var _box: VBoxContainer
var _prev_affixes: PackedStringArray = PackedStringArray()
var _diff_slot := ""


func _init(p_character: CharacterData = null, p_generator: ItemGenerator = null) -> void:
	super()
	character = p_character
	generator = p_generator
	title = "Mesa de crafteo de Mario"
	var touch := Touch.shown()
	var w := 460.0 if touch else 620.0
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	_box.custom_minimum_size = Vector2(w, 0)
	set_content(_box)
	var intro := UiStyle.label("Elige un objeto equipado. Los únicos, de conjunto, placas y RAM no se craftean.", 12, UiStyle.MUTED)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(intro)
	_slot_pick = OptionButton.new()
	if touch:
		_slot_pick.custom_minimum_size.y = 46
	_slot_pick.item_selected.connect(func(_i: int) -> void:
		_prev_affixes = PackedStringArray()
		_diff_slot = ""
		_refresh())
	_box.add_child(_slot_pick)
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.custom_minimum_size = Vector2(w - 20.0, 120)
	_box.add_child(_text)
	var lock_row: BoxContainer = VBoxContainer.new() if touch else HBoxContainer.new()
	lock_row.add_theme_constant_override("separation", 6)
	lock_row.add_child(UiStyle.label("Afijo (hotfix, rollback u optimización):", 13))
	_affix_pick = OptionButton.new()
	_affix_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if touch:
		_affix_pick.custom_minimum_size.y = 46
	lock_row.add_child(_affix_pick)
	_box.add_child(lock_row)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 8 if touch else 4)
	_box.add_child(_rows)
	_msg = UiStyle.label("", 13, UiStyle.ACCENT)
	_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(_msg)
	# Historial de la mesa (T87): lo último que hizo Mario, guardado con el personaje.
	_box.add_child(UiStyle.section_header("Historial de la mesa"))
	_history = UiStyle.label("", 12, UiStyle.MUTED)
	_history.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_history.custom_minimum_size.x = w - 20.0
	_box.add_child(_history)
	close_requested.connect(queue_free)
	if character:
		_fill_slots()


func _ready() -> void:
	super()
	if is_inside_tree() and get_viewport() != null:
		var vw := get_viewport().get_visible_rect().size.x
		var w := clampf(vw - 88.0, 300.0, 520.0) if Touch.shown() else minf(620.0, maxf(440.0, vw - 88.0))
		_box.custom_minimum_size.x = w
		_text.custom_minimum_size.x = w - 20.0
		_history.custom_minimum_size.x = w - 20.0


## Calcula qué afijos se añadieron/mejoraron y cuáles se sustituyeron tras craftear (T300).
static func diff_affix_lines(before: PackedStringArray, after: PackedStringArray) -> Dictionary:
	var added := PackedStringArray()
	var removed := PackedStringArray()
	for line in after:
		if not before.has(line):
			added.append(line)
	for line in before:
		if not after.has(line):
			removed.append(line)
	return {"added": added, "removed": removed}


func _fill_slots() -> void:
	_slot_pick.clear()
	_slots.clear()
	for slot in Inventory.EQUIP_SLOTS:
		var it: Item = character.inventory.equipped(slot)
		if it:
			_slots.append(slot)
			_slot_pick.add_item("%s: %s" % [Inventory.SLOT_NAMES.get(slot, slot), it.display_name()])
	_refresh()


func selected_item() -> Item:
	if _slot_pick.selected < 0 or _slot_pick.selected >= _slots.size():
		return null
	return character.inventory.equipped(_slots[_slot_pick.selected])


func _refresh() -> void:
	var item := selected_item()
	var touch := Touch.shown()
	var cur_slot := _slots[_slot_pick.selected] if (_slot_pick.selected >= 0 and _slot_pick.selected < _slots.size()) else ""
	_affix_pick.clear()
	if item == null:
		_text.text = "[i]No llevas nada equipado.[/i]"
	else:
		var lines := PackedStringArray(["[b][color=#%s]%s[/color][/b]  (%s)" % [Rarity.item_color(item.rarity).to_html(false), item.display_name(),
			Rarity.ITEM_INFO[item.rarity]["name"]]])
		var cur_lines := PackedStringArray()
		for a in item.affixes:
			cur_lines.append(Item.describe_mod(a))
		var diff := diff_affix_lines(_prev_affixes, cur_lines) if (not _prev_affixes.is_empty() and _diff_slot == cur_slot) else {"added": PackedStringArray(), "removed": PackedStringArray()}
		var added: PackedStringArray = diff["added"]
		var removed: PackedStringArray = diff["removed"]
		for k in item.affixes.size():
			var a: Dictionary = item.affixes[k]
			var desc := cur_lines[k]
			var lock_tag := "  [color=#ff8a5a][fijado][/color]" if a.get("locked", false) else ""
			if added.has(desc):
				lines.append("[color=#6fd36b]+ %s  [nuevo][/color]%s" % [desc, lock_tag])
			else:
				lines.append("%s%s" % [desc, lock_tag])
			_affix_pick.add_item(desc)
		for rem in removed:
			lines.append("[color=#e8b85a]− %s  [sustituido][/color]" % rem)
		if not Crafting.craftable(item):
			lines.append("[color=#e0a060]Este objeto no se puede craftear.[/color]")
		_text.text = "\n".join(lines)
	for ch in _rows.get_children():
		_rows.remove_child(ch)
		ch.queue_free()
	for kind in Crafting.KINDS:
		if touch:
			var card := VBoxContainer.new()
			card.add_theme_constant_override("separation", 4)
			var hdr := UiStyle.label("%s (tienes %d) · %s" % [Crafting.NAMES[kind], Crafting.count(character, kind), Crafting.DESCRIPTIONS[kind]], 12, Crafting.COLORS[kind])
			hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			card.add_child(hdr)
			var btns := HBoxContainer.new()
			btns.add_theme_constant_override("separation", 8)
			var b_use := UiStyle.button("Usar", _use.bind(kind), 100)
			b_use.custom_minimum_size.y = 46
			b_use.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var b_buy := UiStyle.button("Comprar (%d fichas)" % Crafting.price(kind, character.level), _buy.bind(kind), 150)
			b_buy.custom_minimum_size.y = 46
			b_buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btns.add_child(b_use)
			btns.add_child(b_buy)
			card.add_child(btns)
			_rows.add_child(card)
		else:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var name_label := UiStyle.label("%s (tienes %d)" % [Crafting.NAMES[kind], Crafting.count(character, kind)], 13, Crafting.COLORS[kind])
			name_label.custom_minimum_size.x = 280
			name_label.tooltip_text = Crafting.DESCRIPTIONS[kind]
			name_label.mouse_filter = Control.MOUSE_FILTER_PASS
			row.add_child(name_label)
			row.add_child(UiStyle.button("Usar", _use.bind(kind), 80))
			row.add_child(UiStyle.button("Comprar (%d fichas)" % Crafting.price(kind, character.level), _buy.bind(kind), 170))
			_rows.add_child(row)
	var log_entries := Crafting.history(character)
	_history.text = "Todavía nada. Mario está esperando a que rompas algo." if log_entries.is_empty() else "\n".join(log_entries.slice(0, 6).map(func(e) -> String: return "• " + String(e)))


func _use(kind: String) -> void:
	var item := selected_item()
	var before := PackedStringArray()
	if item:
		for a in item.affixes:
			before.append(Item.describe_mod(a))
	var why := Crafting.apply(character, item, kind, generator, _affix_pick.selected)
	_msg.text = why if why != "" else "Mario: «%s»" % Crafting.last_result
	if why == "":
		_prev_affixes = before
		_diff_slot = _slots[_slot_pick.selected] if (_slot_pick.selected >= 0 and _slot_pick.selected < _slots.size()) else ""
		Sfx.play("coin")
		character.inventory.changed.emit()
	_fill_slots_keep()


func _buy(kind: String) -> void:
	if Crafting.buy(character, kind):
		_msg.text = "Compraste un %s." % Crafting.NAMES[kind].to_lower()
	else:
		_msg.text = "Mario: «Son %d fichas. Yo también tengo que comer»." % Crafting.price(kind, character.level)
	_refresh()


## Rehace la lista (el nombre del objeto puede cambiar) sin perder la selección.
func _fill_slots_keep() -> void:
	var keep := _slot_pick.selected
	_fill_slots()
	if keep >= 0 and keep < _slot_pick.item_count:
		_slot_pick.select(keep)
		_refresh()
