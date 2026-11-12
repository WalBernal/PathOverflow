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
## Por internet (T263): la dirección del repetidor ("" = no hay) y la cuenta con la que se
## entra en él. Las pone quien abre la ventana; por defecto, las del juego.
var relay_url := String(ProjectSettings.get_setting("application/config/relay_url", ""))
var cloud: CloudClient
var _code: LineEdit
var _working := ""
## Para las pruebas: despertar al repetidor sin red. func(url) -> bool.
var waker := Callable()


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
	if _invite_after != "":
		_send_invite()
	elif friends != null:
		friends.tick()   # que mis amigos vean ya que tengo partida


func _on_failed(_reason: String, detail: String) -> void:
	_say(detail, true)
	if is_inside_tree():
		session.scan()
	refresh()


func _on_ended(reason: String) -> void:
	if reason == "ocupada" and _tries > 0 and _token != "":
		_invite_after = _last_invite   # (la invitación llevaba el código que no valió)
		_host_with_new_code()   # ese código ya lo tenía otra partida: otro
		return
	_say(String(NetSession.MESSAGES.get(reason, reason)), true)
	if is_inside_tree():
		session.scan()
	refresh()


## Reconstruye la ventana según el estado de la sesión.
func refresh() -> void:
	if not is_instance_valid(_box):
		return
	var keep := _address.text if is_instance_valid(_address) else ""
	var keep_code := _code.text if is_instance_valid(_code) else ""
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	_address = null
	_code = null
	if session == null:
		_box.add_child(_note("El juego en red no está disponible."))
		return
	match session.state:
		NetSession.State.HOSTING, NetSession.State.JOINED:
			_build_group()
		NetSession.State.RECONNECTING:
			# T272: se cortó la conexión y el juego está intentando volver solo.
			subtitle = "Reconectando…"
			_box.add_child(_note(NetSession.reconnect_text(session.reconnect_left, session.host_gone, session.last_host_name()) + "\nSi no vuelve en un minuto, la partida se da por terminada. Lo ganado está guardado."))
			_box.add_child(_big("Dejar de intentarlo", func() -> void:
				session.leave()
				refresh(), false))
		NetSession.State.JOINING:
			subtitle = "Conectando…"
			_box.add_child(_note("Conectando con la partida…"))
			_box.add_child(_big("Cancelar", func() -> void:
				session.leave()
				session.scan()
				refresh(), false))
		_:
			if _working != "":
				# Despertando al repetidor o pidiendo la sesión: que no se pulse dos veces.
				subtitle = "Por internet"
				_box.add_child(_note(_working))
			else:
				_build_lobby(keep)
				_build_online(keep_code)
	_status = UiStyle.label(_message, 15, UiStyle.DANGER if _message_bad else UiStyle.OK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH
	_status.visible = _message != ""
	_box.add_child(_status)


# --- Sin sesión: crear o unirse ---

func _build_lobby(keep_address: String) -> void:
	subtitle = ("En la misma wifi o por internet · de 2 a %d jugadores" if relay_url != "" else "En la misma wifi · de 2 a %d jugadores") % NetSession.MAX_PLAYERS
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


# --- Por internet, con código de sala (T263) ---

const WAKING := "Despertando el servidor… Si llevaba un rato sin usarse puede tardar hasta un minuto."


## ¿Puedo jugar por internet? "" si sí; si no, por qué.
func online_problem() -> String:
	if relay_url == "":
		return "Esta versión no tiene configurado el juego por internet."
	if cloud == null or not cloud.signed_in():
		return "Para jugar por internet entra con tu cuenta (Cuenta, en la lista de personajes). En la misma wifi no hace falta."
	return ""


func _build_online(keep_code: String) -> void:
	_box.add_child(UiStyle.section_header("Por internet"))
	var problem := online_problem()
	if problem != "":
		_box.add_child(_note(problem))
		return
	_box.add_child(_big("CREAR CON CÓDIGO", create_online, false))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_code = LineEdit.new()
	_code.placeholder_text = "Código de tu amigo (p. ej. KERNEL-42)"
	_code.text = keep_code
	_code.max_length = RoomCode.MAX_LENGTH
	_code.custom_minimum_size.y = 56
	_code.add_theme_font_size_override("font_size", 22)
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.text_submitted.connect(func(_t: String) -> void: join_online())
	row.add_child(_code)
	var go := UiStyle.button("Unirse", join_online, 130)
	go.custom_minimum_size.y = 56
	row.add_child(go)
	_box.add_child(row)
	if friends != null:
		_box.add_child(_friends_button())


## Pide la página del repetidor: lo despierta si dormía y comprueba que está.
func _wake() -> bool:
	if waker.is_valid():
		return await waker.call(relay_url)
	var http := HTTPRequest.new()
	http.timeout = 90.0
	add_child(http)
	if http.request(RoomCode.http_url(relay_url)) != OK:
		http.queue_free()
		return false
	var result: Array = await http.request_completed
	http.queue_free()
	return int(result[0]) == HTTPRequest.RESULT_SUCCESS and int(result[1]) == 200


## Lo común de crear y unirse: despertar al repetidor y traer la sesión de la cuenta.
## Devuelve el token, o "" si no se pudo (y ya lo ha dicho).
func _online_ready() -> String:
	_prepare()
	session.stop_scan()
	_working = WAKING
	refresh()
	var awake := await _wake()
	var token := ""
	if awake and cloud != null:
		token = await cloud.fresh_token()
	_working = ""
	if not is_inside_tree():
		return ""
	if not awake:
		_say(NetSession.MESSAGES["relay_connect"], true)
	elif token == "":
		_say(NetSession.MESSAGES["cuenta"], true)
	if not awake or token == "":
		session.scan()
		refresh()
		return ""
	return token


func create_online() -> void:
	if online_problem() != "" or _working != "":
		return
	var token := await _online_ready()
	if token == "":
		return
	_tries = 3
	_token = token
	_host_with_new_code()


var _tries := 0
var _token := ""


func _host_with_new_code() -> void:
	_tries -= 1
	var problem := session.host_relay(relay_url, RoomCode.generate(), _token)
	if problem != "":
		_say(problem, true)
		session.scan()
	refresh()


func join_online() -> void:
	if is_instance_valid(_code):
		await join_code(_code.text)


## Unirse a la partida con ese código (escrito, o el de un amigo con un toque: T264). Si
## estaba en otra partida, sale de ella antes.
func join_code(text: String) -> void:
	if _working != "":
		return
	if online_problem() != "":
		_say(online_problem(), true)
		return
	var code := RoomCode.normalize(text)
	if not RoomCode.valid(code):
		_say("Ese código no vale. Es el que le sale a tu amigo al crear la partida, como KERNEL-42.", true)
		return
	if session.active():
		if session.room_code == code:
			return   # ya estoy en esa
		session.leave()
	var token := await _online_ready()
	if token == "":
		return
	session.join_relay(relay_url, code, token)
	refresh()


# --- Amigos (T264) ---

## Los amigos de la cuenta; los pone quien abre la ventana. Sin ellos no sale el botón.
var friends: Friends
var _invite_after := ""
var _last_invite := ""


func open_friends() -> FriendsPanel:
	var panel := FriendsPanel.new(friends)
	panel.my_room = func() -> String: return session.room_code if session.active() else ""
	panel.join_requested.connect(func(room: String) -> void:
		panel.close()
		join_code(room))
	panel.invite_requested.connect(func(id: String) -> void:
		panel.close()
		invite_when_open(id))
	(get_parent() if is_inside_tree() else self).add_child(panel)
	return panel


## Invitar a un amigo sin tener partida por internet: se crea y, al tener el código, se
## le manda la invitación.
func invite_when_open(id: String) -> void:
	if session.active() and session.room_code == "":
		_say("Estás en una partida de la wifi: ahí no se puede invitar por internet. Sal y crea una con código.", true)
		return
	_invite_after = id
	if session.active():
		_send_invite()
	else:
		await create_online()
		if not session.active():
			_invite_after = ""   # no se pudo crear: ya se dijo por qué


func _send_invite() -> void:
	var id := _invite_after
	_invite_after = ""
	_last_invite = id
	if friends == null or id == "" or session.room_code == "":
		return
	var who := String(friends.friend(id).get("name", "tu amigo"))
	var r: Dictionary = await friends.invite(id, session.room_code)
	_say("Partida abierta e invitación enviada a %s." % who if r["ok"] else String(r.get("message", "")), not r["ok"])


func _friends_button() -> Button:
	return _big(Friends.button_text(friends.online_count(), friends.requests.size()), open_friends, false)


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
	if session.room_code != "":
		_box.add_child(_code_card(session.room_code))
	for p in session.players():
		_box.add_child(_player_row(p))
	if session.room_code != "":
		_box.add_child(_note("Tu amigo: Jugar con alguien → «Código de tu amigo» → Unirse. Tiene que haber entrado con su cuenta."))
	elif session.is_host():
		var addresses: Array = NetSession.local_addresses()
		var hint := "Tu amigo: Jugar con alguien → tu partida aparece en su lista."
		if not addresses.is_empty():
			hint += " Si no aparece, que escriba esta dirección: %s" % " o ".join(PackedStringArray(addresses))
		_box.add_child(_note(hint))
	_box.add_child(_note("Os veis en los campamentos. Para pelear juntos, el anfitrión abre el banco de oleadas con Aída y los demás entran solos."))
	if friends != null and session.room_code != "" and friends.available():
		_box.add_child(_friends_button())   # para invitarles con un toque
	_box.add_child(_big("Cerrar la partida" if session.is_host() else "Salir del grupo", leave, false))


## El código de la partida, grande, con su botón de copiar (para pegarlo en un mensaje).
func _code_card(code: String) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.ACCENT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	row.add_child(col)
	col.add_child(UiStyle.label("Código de la partida", 13, UiStyle.MUTED))
	col.add_child(UiStyle.title_label(code, 34, UiStyle.ACCENT))
	var copy := UiStyle.button("Copiar", func() -> void:
		DisplayServer.clipboard_set(share_text(code))
		_say("Copiado. Pégalo en un mensaje para tu amigo."), 120)
	copy.custom_minimum_size.y = 52
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(copy)
	return card


## Lo que se copia para mandárselo a un amigo.
static func share_text(code: String) -> String:
	return "Path Overflow: únete a mi partida con el código %s (Jugar con alguien → Unirse)." % code


## «● 85 ms» de un jugador, con su color; "" para el anfitrión (es la referencia) o sin medir.
static func ping_text(p: Dictionary) -> String:
	var ms := int(p.get("ping", 0))
	return "" if bool(p.get("host", false)) or ms <= 0 else "● " + NetSession.quality_text(ms)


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
	if ping_text(p) != "":
		col.add_child(UiStyle.label(ping_text(p), 13, NetSession.quality_color(int(p.get("ping", 0)))))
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
	if not bool(p["me"]) and trade_requested.get_connections().size() > 0:
		# T270: intercambiar objetos, los dos en el mismo campamento.
		var trade_id := int(p["id"])
		var can := can_trade.is_valid() and bool(can_trade.call(trade_id))
		var swap := UiStyle.button("Intercambiar", func() -> void: trade_requested.emit(trade_id), 130)
		swap.custom_minimum_size.y = 46
		swap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		swap.disabled = not can
		swap.tooltip_text = "" if can else "Tenéis que estar los dos en el mismo campamento."
		row.add_child(swap)
	if not bool(p["me"]):
		# T271: silenciar a esta persona (sus gestos, señales, frases y chat).
		var who := String(p["name"])
		var mute := UiStyle.button(mute_text(Chat.is_muted(who)), func() -> void:
			Chat.set_muted(who, not Chat.is_muted(who))
			refresh(), 130)
		mute.custom_minimum_size.y = 46
		mute.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(mute)
	return card


static func mute_text(muted: bool) -> String:
	return "Quitar silencio" if muted else "Silenciar"


## Se pidió intercambiar con el compañero `id` (T270).
signal trade_requested(id: int)
## ¿Se puede intercambiar ahora con `id`? func(id) -> bool.
var can_trade := Callable()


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
