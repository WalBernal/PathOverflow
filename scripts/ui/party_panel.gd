class_name PartyPanel
extends UiWindow
## Ventana «Jugar con alguien» (T251): crear una partida, ver las de la misma wifi y
## unirse, y ya dentro, quién está en el grupo y salir. Pensada para el dedo.
## Las partidas aparecen solas (NetSession las escucha mientras la ventana está abierta);
## si el router no deja pasar los anuncios, se puede escribir la dirección que enseña el
## anfitrión.

const WIDTH := 560.0

var session: NetSession
## Quién soy al crear o unirme: func() -> {name, class_id, level, zone}.
var identity := Callable()
## {id de clase: {name, color}} para enseñar a los jugadores.
var classes: Dictionary = {}
var _box: VBoxContainer
var _status: Label
var _address: LineEdit
var _message := ""
var _message_bad := false
var _built_for := -1


func _init(p_session: NetSession = null, p_identity := Callable(), p_classes: Dictionary = {}) -> void:
	super()
	session = p_session
	identity = p_identity
	classes = p_classes
	title = "Jugar con alguien"
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 10)
	_box.custom_minimum_size.x = WIDTH
	set_content(_box)
	close_requested.connect(_on_close)
	if session != null:
		session.roster_changed.connect(refresh)
		session.games_changed.connect(refresh)
		session.joined.connect(_on_joined)
		session.failed.connect(_on_failed)
		session.ended.connect(_on_ended)
	refresh()


func _ready() -> void:
	super()
	if session != null and not session.active():
		session.scan()


func _on_close() -> void:
	if session != null:
		session.stop_scan()
		if session.state == NetSession.State.JOINING:
			session.leave()
	queue_free()


func status_text() -> String:
	return _message


func _say(text: String, bad := false) -> void:
	_message = text
	_message_bad = bad
	if is_instance_valid(_status):
		_status.text = text
		_status.visible = text != ""
		_status.add_theme_color_override("font_color", UiStyle.DANGER if bad else UiStyle.OK)


func _on_joined() -> void:
	session.stop_scan()
	_say("Dentro. Ya os veis en el campamento." if not session.is_host() else "Partida abierta. Tu amigo la verá en su lista.")
	refresh()


func _on_failed(_reason: String, detail: String) -> void:
	_say(detail, true)
	if is_inside_tree():
		session.scan()
	refresh()


func _on_ended(reason: String) -> void:
	_say(String(NetSession.MESSAGES.get(reason, reason)), true)
	if is_inside_tree():
		session.scan()
	refresh()


## Reconstruye la ventana según el estado de la sesión.
func refresh() -> void:
	if not is_instance_valid(_box):
		return
	var keep := _address.text if is_instance_valid(_address) else ""
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	_address = null
	if session == null:
		_box.add_child(_note("El juego en red no está disponible."))
		return
	match session.state:
		NetSession.State.HOSTING, NetSession.State.JOINED:
			_build_group()
		NetSession.State.JOINING:
			subtitle = "Conectando…"
			_box.add_child(_note("Conectando con la partida…"))
			_box.add_child(_big("Cancelar", func() -> void:
				session.leave()
				session.scan()
				refresh(), false))
		_:
			_build_lobby(keep)
	_status = UiStyle.label(_message, 15, UiStyle.DANGER if _message_bad else UiStyle.OK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH
	_status.visible = _message != ""
	_box.add_child(_status)


# --- Sin sesión: crear o unirse ---

func _build_lobby(keep_address: String) -> void:
	subtitle = "En la misma wifi · de 2 a %d jugadores" % NetSession.MAX_PLAYERS
	_box.add_child(_big("CREAR PARTIDA", create, true))
	_box.add_child(UiStyle.section_header("Partidas en esta red"))
	var games: Array = session.found_games()
	if games.is_empty():
		_box.add_child(_note("Buscando… Cuando tu amigo cree una partida en la misma wifi, aparecerá aquí."))
	for g in games:
		_box.add_child(_game_row(g))
	# Por si el router no deja pasar los anuncios: la dirección a mano.
	_box.add_child(UiStyle.section_header("¿No aparece?"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_address = LineEdit.new()
	_address.placeholder_text = "Dirección del anfitrión (p. ej. 192.168.1.20)"
	_address.text = keep_address
	_address.custom_minimum_size.y = 48
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	_address.text_submitted.connect(func(_t: String) -> void: join_address())
	row.add_child(_address)
	var go := UiStyle.button("Unirse", join_address, 110)
	go.custom_minimum_size.y = 48
	row.add_child(go)
	_box.add_child(row)


func _game_row(g: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	var same := bool(g.get("same_version", true))
	var full := int(g["players"]) >= int(g["max"])
	card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.ACCENT if same and not full else UiStyle.BORDER))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	col.add_child(UiStyle.label(game_title(g), 18, UiStyle.ACCENT))
	col.add_child(UiStyle.label(game_line(g), 13, UiStyle.TEXT if same else UiStyle.WARN))
	var join_button := UiStyle.button("Unirse", func() -> void: join_game(g), 120)
	join_button.custom_minimum_size.y = 52
	join_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	join_button.disabled = not same or full
	if not join_button.disabled:
		TouchPointer.gold(join_button)
	row.add_child(join_button)
	return card


static func game_title(g: Dictionary) -> String:
	return "Partida de %s" % String(g.get("name", "?"))


## «2 de 4 jugadores» o por qué no se puede entrar.
static func game_line(g: Dictionary) -> String:
	var count := "%d de %d jugadores" % [int(g.get("players", 1)), int(g.get("max", NetSession.MAX_PLAYERS))]
	if not bool(g.get("same_version", true)):
		return "%s · va en la %s: tenéis que tener la misma versión" % [count, GameVersion.short(String(g.get("version", "")))]
	if int(g.get("players", 1)) >= int(g.get("max", NetSession.MAX_PLAYERS)):
		return count + " · llena"
	return count


func _prepare() -> void:
	_say("")
	if identity.is_valid():
		session.me = identity.call()


func create() -> void:
	_prepare()
	session.stop_scan()
	var problem := session.host()
	if problem != "":
		_say(problem, true)
		session.scan()
		refresh()


func join_game(g: Dictionary) -> void:
	_prepare()
	session.stop_scan()
	session.join(String(g["address"]), int(g["port"]))
	refresh()


func join_address() -> void:
	if not is_instance_valid(_address):
		return
	var address := _address.text.strip_edges()
	if not address.is_valid_ip_address():
		_say("Eso no parece una dirección. Es la que enseña el juego de tu amigo al crear la partida, como 192.168.1.20.", true)
		return
	_prepare()
	session.stop_scan()
	session.join(address)
	refresh()


# --- Con sesión: el grupo ---

func _build_group() -> void:
	var n := session.player_count()
	subtitle = ("Tu partida · %d de %d" if session.is_host() else "En la partida de %s · %d de %d") % (
		[n, NetSession.MAX_PLAYERS] if session.is_host() else [String(session.roster.get(1, {}).get("name", "?")), n, NetSession.MAX_PLAYERS])
	for p in session.players():
		_box.add_child(_player_row(p))
	if session.is_host():
		var addresses: Array = NetSession.local_addresses()
		var hint := "Tu amigo: Jugar con alguien → tu partida aparece en su lista."
		if not addresses.is_empty():
			hint += " Si no aparece, que escriba esta dirección: %s" % " o ".join(PackedStringArray(addresses))
		_box.add_child(_note(hint))
	_box.add_child(_note("Por ahora os veis en los campamentos. Pelear juntos llega en la siguiente versión."))
	_box.add_child(_big("Cerrar la partida" if session.is_host() else "Salir del grupo", leave, false))


func _player_row(p: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	var class_def: Dictionary = classes.get(String(p.get("class_id", "")), {})
	var color := Color(String(class_def.get("color", "2dd4bf")))
	var style := UiStyle.inset_style(UiStyle.ACCENT if bool(p["me"]) else UiStyle.BORDER)
	if bool(p["me"]):
		style.set_border_width_all(2)
	card.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var stripe := ColorRect.new()
	stripe.color = color
	stripe.custom_minimum_size = Vector2(5, 0)
	row.add_child(stripe)
	var portrait := CharacterPortrait.new()
	portrait.custom_minimum_size = Vector2(54, 54)
	portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait.ring_color = color
	portrait.still = true
	var seen: Dictionary = session.presence.peers.get(int(p["id"]), {}) if session.presence != null else {}
	if not (seen.get("look_appearance", {}) as Dictionary).is_empty():
		portrait.appearance = seen["look_appearance"]
	elif bool(p["me"]) and my_appearance.is_valid():
		portrait.appearance = my_appearance.call()
	row.add_child(portrait)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	col.add_child(UiStyle.label(String(p["name"]) + ("  (tú)" if bool(p["me"]) else ""), 19, UiStyle.ACCENT))
	col.add_child(UiStyle.label(player_line(p, classes), 14))
	if bool(p["host"]):
		var tag := UiStyle.label("anfitrión", 13, UiStyle.WARN)
		tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(tag)
	if not bool(p["me"]) and inspect_requested.get_connections().size() > 0:
		# T252: ver lo que lleva puesto (solo dentro de la partida, donde hay con qué comparar).
		var peer_id := int(p["id"])
		var look := UiStyle.button("Ver equipo", func() -> void: inspect_requested.emit(peer_id), 120)
		look.custom_minimum_size.y = 46
		look.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(look)
	return card


## Se pidió ver el equipo del compañero `id`.
signal inspect_requested(id: int)


## Mi apariencia, para mi retrato: func() -> Dictionary (opcional).
var my_appearance := Callable()


## «Nivel 12 · Ingeniero DevOps».
static func player_line(p: Dictionary, p_classes: Dictionary) -> String:
	var class_id := String(p.get("class_id", ""))
	var class_name_text := String((p_classes.get(class_id, {}) as Dictionary).get("name", class_id))
	return "Nivel %d" % int(p.get("level", 1)) if class_name_text == "" else "Nivel %d · %s" % [int(p.get("level", 1)), class_name_text]


func leave() -> void:
	var was_host := session.is_host()
	session.leave()
	_say("Partida cerrada." if was_host else "Has salido del grupo.")
	if is_inside_tree():
		session.scan()
	refresh()


func _big(text: String, callback: Callable, gold: bool) -> Button:
	var b := UiStyle.button(text, callback, 0)
	b.custom_minimum_size.y = 56
	b.add_theme_font_size_override("font_size", 19)
	if gold:
		TouchPointer.gold(b)
	return b


func _note(text: String) -> Label:
	var l := UiStyle.label(text, 14, UiStyle.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	return l
