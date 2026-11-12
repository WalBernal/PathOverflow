class_name FriendsPanel
extends UiWindow
## Ventana «Amigos» (T264): mi código de amigo, añadir a alguien con el suyo, quién está
## jugando y en qué, y «Unirse» o «Invitar» con un toque. También quitar y bloquear.
## Se abre desde «Jugar con alguien». Quien la abre atiende `join_requested` (unirse a
## la sala de un amigo) e `invite_requested` (invitarle a la mía, creándola si no hay).

signal join_requested(room: String)
signal invite_requested(id: String)

const WIDTH := 560.0

var friends: Friends
## El código de mi partida por internet ("" si no tengo): func() -> String.
var my_room := Callable()
var _box: VBoxContainer
var _status: Label
var _code: LineEdit
var _message := ""
var _message_bad := false
var _busy := false
## El amigo con las opciones (quitar, bloquear) desplegadas.
var _open := ""
var _show_blocked := false


func _init(p_friends: Friends = null) -> void:
	super()
	friends = p_friends
	title = "Amigos"
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.custom_minimum_size.x = WIDTH
	set_content(_box)
	close_requested.connect(queue_free)
	if friends != null:
		friends.changed.connect(refresh)
	refresh()


func _ready() -> void:
	super()
	if friends != null and friends.available():
		_load()


func _exit_tree() -> void:
	if friends != null and friends.changed.is_connected(refresh):
		friends.changed.disconnect(refresh)


## Trae mi código y la lista al abrir (el latido periódico la mantiene al día después).
func _load() -> void:
	await friends.my_code()
	await friends.beat()
	if is_inside_tree():
		refresh()


func status_text() -> String:
	return _message


func _say(text: String, bad := false) -> void:
	_message = text
	_message_bad = bad
	if is_instance_valid(_status):
		_status.text = text
		_status.visible = text != ""
		_status.add_theme_color_override("font_color", UiStyle.DANGER if bad else UiStyle.OK)


func refresh() -> void:
	if not is_instance_valid(_box):
		return
	var keep := _code.text if is_instance_valid(_code) else ""
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	_code = null
	if friends == null or not friends.available():
		subtitle = ""
		_box.add_child(_note("Para tener amigos entra con tu cuenta (Cuenta, en la lista de personajes)."))
		return
	subtitle = summary(friends.friends, friends.requests.size())
	_box.add_child(_code_card())
	# Añadir con el código de otro.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_code = LineEdit.new()
	_code.placeholder_text = "Código o nombre de personaje"
	_code.text = keep
	_code.max_length = 24
	_code.custom_minimum_size.y = 52
	_code.add_theme_font_size_override("font_size", 20)
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.text_submitted.connect(func(_t: String) -> void: add_friend())
	row.add_child(_code)
	var go := UiStyle.button("Pedir amistad", add_friend, 170)
	go.custom_minimum_size.y = 52
	row.add_child(go)
	_box.add_child(row)
	_status = UiStyle.label(_message, 15, UiStyle.DANGER if _message_bad else UiStyle.OK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH
	_status.visible = _message != ""
	_box.add_child(_status)
	# Quién quiere ser mi amigo: aceptar o rechazar.
	if not friends.requests.is_empty():
		_box.add_child(UiStyle.section_header("Quieren ser tus amigos"))
		for req in friends.requests:
			_box.add_child(_request_row(req))
	# La lista.
	_box.add_child(UiStyle.section_header("Tus amigos"))
	if friends.problem != "":
		_box.add_child(_note(friends.problem))
	elif not friends.loaded:
		_box.add_child(_note("Preguntando a la nube quién anda por ahí…"))
	elif friends.friends.is_empty():
		_box.add_child(_note("Todavía nadie. Escribe arriba el código de alguien o el nombre de su personaje: le llega una solicitud y, si la acepta, ya os veis."))
	for f in friends.friends:
		_box.add_child(_friend_row(f))
	if friends.loaded and not friends.friends.is_empty():
		_box.add_child(_note("Solo tus amigos ven si estás conectado y en qué andas."))
	# Las solicitudes que mandé y siguen sin contestar.
	if not friends.sent.is_empty():
		_box.add_child(UiStyle.section_header("Solicitudes enviadas"))
		for s in friends.sent:
			_box.add_child(_sent_row(s))
	if not friends.blocked.is_empty():
		var toggle := UiStyle.button(("Ocultar bloqueados" if _show_blocked else "Bloqueados (%d)" % friends.blocked.size()), func() -> void:
			_show_blocked = not _show_blocked
			refresh(), 0)
		toggle.custom_minimum_size.y = 44
		_box.add_child(toggle)
		if _show_blocked:
			for b in friends.blocked:
				_box.add_child(_blocked_row(b))


## «3 amigos · 1 conectado», y si hay solicitudes sin contestar, «· 2 solicitudes».
static func summary(list: Array, asking := 0) -> String:
	var tail := "" if asking <= 0 else " · %d solicitud%s" % [asking, "" if asking == 1 else "es"]
	if list.is_empty():
		return "Sin amigos todavía" + tail
	var online := list.filter(func(f: Dictionary) -> bool: return bool(f.get("online", false))).size()
	return "%d amigo%s · %d conectado%s%s" % [list.size(), "" if list.size() == 1 else "s", online, "" if online == 1 else "s", tail]


## Mi código, grande, con «Copiar» y «Cambiar».
func _code_card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.ACCENT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(UiStyle.label("Tu código de amigo", 13, UiStyle.MUTED))
	col.add_child(UiStyle.title_label(Friends.format_code(friends.code) if friends.code != "" else "····-····", 30, UiStyle.ACCENT))
	var copy := UiStyle.button("Copiar", func() -> void:
		if friends.code != "":
			DisplayServer.clipboard_set(Friends.share_text(friends.code))
			_say("Copiado. Pégalo en un mensaje para quien quieras."), 104)
	var renew := UiStyle.button("Cambiar", new_code, 104)
	renew.tooltip_text = "Te da un código nuevo: el de ahora deja de valer. Tus amigos lo siguen siendo."
	for b in [copy, renew]:
		b.custom_minimum_size.y = 48
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(b)
	return card


func _friend_row(f: Dictionary) -> PanelContainer:
	var id := String(f["id"])
	var online := bool(f["online"])
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.ACCENT if online else UiStyle.BORDER))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	card.add_child(col)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	col.add_child(row)
	var dot := UiStyle.label("●", 18, UiStyle.OK if online else UiStyle.MUTED)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(dot)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 1)
	row.add_child(text)
	text.add_child(UiStyle.label(String(f["name"]), 18, UiStyle.ACCENT if online else UiStyle.TEXT))
	var line := UiStyle.label(Friends.friend_line(f), 14, UiStyle.TEXT if online else UiStyle.MUTED)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(line)
	var room := String(my_room.call()) if my_room.is_valid() else ""
	if online and String(f["room"]) != "" and String(f["room"]) != room:
		var join := UiStyle.button("Unirse", func() -> void: join_requested.emit(String(f["room"])), 104)
		join.disabled = not Friends.can_join(f, friends.version)
		if join.disabled:
			join.tooltip_text = "Va en otra versión del juego: tenéis que tener la misma."
		else:
			TouchPointer.gold(join)
		_row_button(row, join)
	if online and (room == "" or String(f["room"]) != room):
		_row_button(row, UiStyle.button("Invitar", func() -> void: invite(id), 104))
	_row_button(row, UiStyle.button("⋯", func() -> void:
		_open = "" if _open == id else id
		refresh(), 52))
	if _open == id:
		var more := HBoxContainer.new()
		more.add_theme_constant_override("separation", 8)
		more.alignment = BoxContainer.ALIGNMENT_END
		col.add_child(more)
		_row_button(more, UiStyle.button("Quitar de amigos", func() -> void: remove_friend(id), 0))
		_row_button(more, UiStyle.button("Bloquear", func() -> void: block_friend(id), 0))
	return card


## Una solicitud recibida: quién, «Aceptar», «Rechazar» y, en «⋯», bloquear.
func _request_row(req: Dictionary) -> PanelContainer:
	var id := String(req["id"])
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.WARN))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var name_label := UiStyle.label(String(req["name"]), 18, UiStyle.TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(name_label)
	var yes := UiStyle.button("Aceptar", func() -> void: answer(id, true), 116)
	TouchPointer.gold(yes)
	_row_button(row, yes)
	_row_button(row, UiStyle.button("Rechazar", func() -> void: answer(id, false), 116))
	var block := UiStyle.button("Bloquear", func() -> void: _do(friends.block.bind(id, true), "%s bloqueado: no puede volver a pedírtelo." % String(req["name"])), 116)
	_row_button(row, block)
	return card


## Una solicitud enviada, con «Retirar».
func _sent_row(s: Dictionary) -> PanelContainer:
	var id := String(s["id"])
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.BORDER))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	col.add_child(UiStyle.label(String(s["name"]), 16, UiStyle.TEXT))
	col.add_child(UiStyle.label("esperando a que acepte", 13, UiStyle.MUTED))
	_row_button(row, UiStyle.button("Retirar", func() -> void: _do(friends.remove.bind(id), "Solicitud retirada."), 116))
	return card


## Acepta o rechaza una solicitud de amistad.
func answer(id: String, accept: bool) -> void:
	if _busy:
		return
	_busy = true
	var r: Dictionary = await friends.answer(id, accept)
	_busy = false
	_say(String(r.get("message", "")), not r["ok"])
	refresh()


func _blocked_row(b: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.BORDER))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	card.add_child(row)
	var name_label := UiStyle.label(String(b["name"]), 16, UiStyle.MUTED)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var id := String(b["id"])
	_row_button(row, UiStyle.button("Desbloquear", func() -> void: _do(friends.block.bind(id, false), "Desbloqueado. Para volver a ser amigos, uno tiene que pedírselo al otro."), 0))
	return card


static func _row_button(row: Container, b: Button) -> void:
	b.custom_minimum_size.y = 48
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(b)


# --- Lo que se puede hacer ---

func add_friend() -> void:
	if _busy or not is_instance_valid(_code):
		return
	var text := _code.text
	if not Friends.looks_like_code(text) and not Friends.valid_name(text):
		_say(Friends.RESULTS["no_existe"], true)
		return
	_busy = true
	var r: Dictionary = await friends.add(text)
	_busy = false
	if r["ok"] and is_instance_valid(_code):
		_code.text = ""
	_say(String(r.get("message", "")), not r["ok"])
	refresh()


func new_code() -> void:
	await _do(friends.my_code.bind(true), "Código nuevo. El anterior ya no vale.")


func remove_friend(id: String) -> void:
	var who := String(friends.friend(id).get("name", "?"))
	await _do(friends.remove.bind(id), "%s ya no está en tu lista." % who)


func block_friend(id: String) -> void:
	var who := String(friends.friend(id).get("name", "?"))
	await _do(friends.block.bind(id, true), "%s bloqueado: no te ve ni puede volver a añadirte." % who)


## Invita a un amigo a mi partida; si no tengo ninguna por internet, se lo pide a quien
## abrió la ventana (que la crea y le invita al tener el código).
func invite(id: String) -> void:
	var room := String(my_room.call()) if my_room.is_valid() else ""
	if room == "":
		invite_requested.emit(id)
		return
	var who := String(friends.friend(id).get("name", "?"))
	await _do(friends.invite.bind(id, room), "Invitación enviada a %s. Le sale un aviso en su juego." % who)


func _do(action: Callable, done: String) -> void:
	if _busy:
		return
	_busy = true
	var r: Dictionary = await action.call()
	_busy = false
	_open = ""
	_say(done if r["ok"] else String(r.get("message", CloudClient.ERRORS["servidor"])), not r["ok"])
	refresh()


func _note(text: String) -> Label:
	var l := UiStyle.label(text, 14, UiStyle.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	return l
