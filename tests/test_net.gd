extends SceneTree
## Pruebas de la sesión de red (T249) sin ventanas: un anfitrión y sus invitados en el
## mismo proceso, hablando por WebSocket en 127.0.0.1. Ejecutar con:
##   Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/test_net.gd

const TEST_PORT := 47930
const TEST_BEACON := 47931

var _failures := 0
var _n := 0


## Tope de la prueba entera: si algo se queda esperando (o un error corta la corrutina),
## se sale con fallo en vez de quedarse colgada.
const DEADLINE := 75.0

var _elapsed := 0.0
var _done := false


func _initialize() -> void:
	_run.call_deferred()


func _process(delta: float) -> bool:
	_elapsed += delta
	if not _done and _elapsed > DEADLINE:
		printerr("FALLO: la prueba de red no terminó en %d s" % int(DEADLINE))
		quit(1)
	return false


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FALLO: " + what)


## Espera a que `cond` se cumpla (o a que pasen `seconds`). Devuelve si se cumplió.
func _until(cond: Callable, seconds := 4.0) -> bool:
	var deadline := Time.get_ticks_msec() + int(seconds * 1000.0)   # tiempo de verdad: sin ventana los fotogramas vuelan
	while Time.get_ticks_msec() < deadline:
		if cond.call():
			return true
		await process_frame
	return cond.call()


func _session(player_name: String, version := "") -> NetSession:
	_n += 1
	var s := NetSession.new()
	s.name = "Sesion%d" % _n
	s.port = TEST_PORT
	s.beacon_port = TEST_BEACON
	s.beacon_address = "127.0.0.1"
	s.me = {"name": player_name, "class_id": "guerrero", "level": 10 + _n, "zone": "campamento"}
	if version != "":
		s.version = version
	root.add_child(s)
	return s


## Verse en el campamento (T250): cada uno recibe dónde está y cómo se ve el otro, se
## interpola entre muestras, solo cuenta quien está en la misma zona y lo que llega se sanea.
func _test_presence(host: NetSession, guest: NetSession) -> void:
	# Interpolación (sin red).
	var samples := [
		{"at": 1.0, "pos": Vector2(0, 0), "facing": Vector2.RIGHT, "state": "walk", "t": 0.0, "phase": 0.2, "weapon": ""},
		{"at": 1.1, "pos": Vector2(10, 0), "facing": Vector2.RIGHT, "state": "walk", "t": 0.0, "phase": 0.4, "weapon": ""},
		{"at": 1.2, "pos": Vector2(10, 20), "facing": Vector2.DOWN, "state": "idle", "t": 0.0, "phase": -1.0, "weapon": "sword"},
	]
	var mid := NetPresence.interpolate(samples, 1.05)
	_check((mid["pos"] as Vector2).is_equal_approx(Vector2(5, 0)) and is_equal_approx(float(mid["phase"]), 0.3) and mid["state"] == "walk", "entre dos muestras, a medio camino")
	_check((NetPresence.interpolate(samples, 0.5)["pos"] as Vector2) == Vector2(0, 0) and (NetPresence.interpolate(samples, 9.0)["pos"] as Vector2) == Vector2(10, 20)
		and NetPresence.interpolate(samples, 9.0)["weapon"] == "sword", "antes de la primera muestra o después de la última, esa (sin inventar movimiento)")
	_check(NetPresence.interpolate(samples, 1.18)["state"] == "idle" and NetPresence.interpolate(samples, 1.18)["facing"] == Vector2.DOWN, "pasada la mitad, ya mira y posa como la muestra siguiente")
	_check(NetPresence.interpolate([], 1.0).is_empty(), "sin muestras, nada")
	_check(NetPresence.clean_equipped({"weapon": "espada_oxidada", "raro": 7, 3: "x"}) == {"weapon": "espada_oxidada"}
		and NetPresence.clean_equipped("basura").is_empty() and NetPresence.clean_equipped({"a": "x".repeat(200)})["a"].length() == 48, "lo que lleva puesto otro jugador se sanea")
	_check(PeerAvatars.label_text("Lain", 6) == "Lain · nv 6", "el nombre y el nivel sobre la cabeza")

	# Por la red: el invitado camina por el campamento y el anfitrión lo ve.
	var look := CharacterAppearance.default()
	guest.presence.set_look(look, {"weapon": "espada_oxidada", "body": ""}, "4b8bd6")
	host.presence.set_look(look, {"weapon": ""}, "e06c6c")
	guest.presence.set_local("campamento", Vector2(100, 200), Vector2.RIGHT, {"state": "walk", "t": 0.0, "phase": 0.1, "weapon": "sword"})
	host.presence.set_local("campamento", Vector2(500, 500), Vector2.DOWN, {"state": "idle", "t": 0.0, "phase": -1.0, "weapon": ""})
	var guest_id := guest.my_id()
	var ok := await _until(func() -> bool: return host.presence.in_zone("campamento") == [guest_id] and guest.presence.in_zone("campamento") == [1])
	_check(ok, "cada uno ve al otro en el campamento")
	ok = await _until(func() -> bool: return not (host.presence.peers[guest_id]["look_equipped"] as Dictionary).is_empty())
	_check(ok and host.presence.peers[guest_id]["look_equipped"]["weapon"] == "espada_oxidada" and host.presence.peers[guest_id]["color"] == "4b8bd6"
		and guest.presence.peers[1]["color"] == "e06c6c", "el aspecto llega: lo que lleva puesto y el color de su clase")
	var seen: Dictionary = host.presence.sample(guest_id)
	_check((seen["pos"] as Vector2).is_equal_approx(Vector2(100, 200)) and seen["state"] == "walk" and seen["weapon"] == "sword", "se le ve donde está, caminando y con su arma")
	# Camina: el anfitrión lo ve moverse hasta allí.
	guest.presence.set_local("campamento", Vector2(160, 200), Vector2.RIGHT, {"state": "walk", "t": 0.0, "phase": 0.6, "weapon": "sword"})
	ok = await _until(func() -> bool: return (host.presence.sample(guest_id)["pos"] as Vector2).distance_to(Vector2(160, 200)) < 1.0)
	_check(ok, "al moverse, el otro lo ve llegar")
	# Los dibujados: uno por compañero en la misma zona, con su nombre y nivel.
	var avatars := PeerAvatars.new()
	avatars.presence = host.presence
	avatars.zone_id = "campamento"
	avatars.enabled = true
	root.add_child(avatars)
	ok = await _until(func() -> bool: return avatars.visible_count() == 1)
	_check(ok and avatars.shown()[guest_id]["name"] == "Invitado" and avatars.shown()[guest_id]["level"] == guest.me["level"]
		and (avatars.shown()[guest_id]["pos"] as Vector2).distance_to(Vector2(160, 200)) < 1.0, "el compañero se dibuja con su nombre y su nivel")
	avatars.enabled = false
	ok = await _until(func() -> bool: return avatars.visible_count() == 0)
	_check(ok, "fuera de un campamento no se dibuja a nadie")
	avatars.enabled = true
	# Se va a otra zona: deja de verse aquí.
	guest.presence.set_local("ruinas", Vector2(0, 0), Vector2.DOWN, {"state": "idle"})
	ok = await _until(func() -> bool: return host.presence.in_zone("campamento").is_empty() and avatars.visible_count() == 0)
	_check(ok and host.presence.in_zone("ruinas") == [guest_id], "al cambiar de zona, desaparece de esta")
	guest.presence.set_local("campamento", Vector2(160, 200), Vector2.DOWN, {"state": "idle"})
	await _until(func() -> bool: return host.presence.in_zone("campamento") == [guest_id])
	avatars.queue_free()


## «Jugar con alguien» (T251): la ficha de cada jugador se pone al día, se avisa de quién
## entra y sale, y la ventana y el HUD del grupo dicen lo que tienen que decir.
func _test_party(host: NetSession, guest: NetSession) -> void:
	var classes := {"guerrero": {"name": "Técnico de Soporte", "color": "e06c6c"}}
	# Textos (sin red).
	_check(PartyPanel.game_title({"name": "Alf"}) == "Partida de Alf" and PartyPanel.game_line({"players": 2, "max": 4, "same_version": true}) == "2 de 4 jugadores",
		"una partida de la lista: de quién es y cuántos hay")
	_check(PartyPanel.game_line({"players": 4, "max": 4, "same_version": true}).ends_with("llena")
		and PartyPanel.game_line({"players": 1, "max": 4, "same_version": false, "version": "5.1.0"}).contains("v5.1"), "una partida llena o de otra versión lo dice")
	_check(PartyPanel.player_line({"level": 12, "class_id": "guerrero"}, classes) == "Nivel 12 · Técnico de Soporte" and PartyPanel.player_line({"level": 3, "class_id": ""}, classes) == "Nivel 3",
		"un jugador del grupo: nivel y clase")
	_check(PartyHud.detail_line({"level": 22}, "campamento", {"bosque": "Bosque de Bugs"}, "campamento") == "nv 22"
		and PartyHud.detail_line({"level": 22}, "campamento", {"bosque": "Bosque de Bugs"}, "bosque") == "nv 22 · en Bosque de Bugs", "el HUD dice dónde está un compañero si no es donde yo")
	_check(PartyHud.move_text("Lain", true) == "Lain se ha unido (merge sin conflictos)." and PartyHud.move_text("Lain", false).contains("rama borrada"), "avisos de quién entra y sale")
	_check(NetSession.is_lan_address("192.168.1.20") and NetSession.is_lan_address("10.0.0.5") and NetSession.is_lan_address("172.20.1.1")
		and not NetSession.is_lan_address("8.8.8.8") and not NetSession.is_lan_address("172.40.1.1") and not NetSession.is_lan_address("hola"), "direcciones de la red de casa")

	# La ficha se pone al día para todos (subir de nivel, cambiar de zona).
	var guest_id := guest.my_id()
	guest.set_me({"name": "Invitado", "class_id": "guerrero", "level": 40, "zone": "bosque"})
	var ok := await _until(func() -> bool: return int(host.roster[guest_id]["level"]) == 40 and String(host.roster[guest_id]["zone"]) == "bosque")
	_check(ok, "el invitado sube de nivel y cambia de zona: el anfitrión lo ve")
	host.set_me({"name": "Anfitriona", "class_id": "guerrero", "level": 55, "zone": "campamento"})
	ok = await _until(func() -> bool: return int(guest.roster[1]["level"]) == 55)
	_check(ok, "y al revés")

	# El HUD del grupo: los demás, sin mí.
	var hud := PartyHud.new(host, classes, {"bosque": "Bosque de Bugs"})
	hud.my_zone = func() -> String: return "campamento"
	hud.refresh()
	_check(hud.others().size() == 1 and hud.others()[0]["name"] == "Invitado" and hud.visible and hud.get_child_count() == 2 and hud.get_child(1).get_child_count() == 2 and hud.get_child(1).get_child(0) is Button and (hud.get_child(1).get_child(1) as Button).text.begins_with("Frases"),
		"el HUD enseña a los compañeros, no a mí, y los botones de gestos y de frases")
	hud.free()

	# La ventana con una partida abierta: quién está, quién es el anfitrión y cómo salir.
	var panel := PartyPanel.new(guest, func() -> Dictionary: return guest.me, classes)
	_check(panel.subtitle.begins_with("En la partida de Anfitriona · 2 de 4"), "dentro de una partida: de quién es y cuántos sois")
	var texts: Array = panel.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	_check(texts.has("Salir del grupo") and not texts.has("CREAR PARTIDA"), "dentro de una partida se puede salir, no crear otra")
	panel.free()
	var host_panel := PartyPanel.new(host, func() -> Dictionary: return host.me, classes)
	texts = host_panel.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	_check(host_panel.subtitle.begins_with("Tu partida · 2 de 4") and texts.has("Cerrar la partida"), "el anfitrión ve su partida y puede cerrarla")
	host_panel.free()

	# Avisos: entra un tercero y se va; lo ven el anfitrión y el invitado.
	var seen := {"host": [], "guest": []}
	var on_host := func(n: String, entered: bool) -> void: seen["host"].append("%s%s" % ["+" if entered else "-", n])
	var on_guest := func(n: String, entered: bool) -> void: seen["guest"].append("%s%s" % ["+" if entered else "-", n])
	host.player_moved.connect(on_host)
	guest.player_moved.connect(on_guest)
	var third := _session("Tercera")
	third.join("127.0.0.1")
	ok = await _until(func() -> bool: return seen["host"].has("+Tercera") and seen["guest"].has("+Tercera"))
	_check(ok, "entra alguien: todos reciben el aviso")
	third.leave()
	ok = await _until(func() -> bool: return seen["host"].has("-Tercera") and seen["guest"].has("-Tercera"))
	_check(ok, "se va: todos reciben el aviso, con su nombre")
	_check(not seen["host"].any(func(s: String) -> bool: return s.contains("Anfitriona")), "nadie recibe un aviso sobre sí mismo")
	third.queue_free()
	host.player_moved.disconnect(on_host)
	guest.player_moved.disconnect(on_guest)

	# Sin sesión: la ventana ofrece crear y busca partidas; una dirección mal escrita se dice.
	var loner := _session("Sola")
	var lobby := PartyPanel.new(loner, func() -> Dictionary: return loner.me, classes)
	root.add_child(lobby)
	await process_frame
	texts = lobby.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)
	_check(texts.has("CREAR PARTIDA") and texts.has("Unirse"), "sin partida: crear o unirse")
	ok = await _until(func() -> bool: return loner.found_games().size() == 1)
	_check(ok and loner.found_games()[0]["name"] == "Anfitriona", "con la ventana abierta, la partida de la red aparece en la lista")
	lobby._address.text = "no es una ip"
	lobby.join_address()
	_check(lobby.status_text().contains("no parece una dirección") and loner.state == NetSession.State.OFF, "una dirección mal escrita se dice y no se intenta")
	lobby.join_game(loner.found_games()[0])
	ok = await _until(func() -> bool: return loner.state == NetSession.State.JOINED)
	_check(ok and lobby.status_text().begins_with("Dentro"), "unirse desde la lista de la ventana")
	lobby.leave()
	_check(loner.state == NetSession.State.OFF and lobby.status_text() == "Has salido del grupo.", "salir del grupo desde la ventana")
	lobby.close()
	await _until(func() -> bool: return host.player_count() == 2)
	loner.queue_free()


## Gestos, señales e inspeccionar (T252): llegan a los demás, yo veo el mío, hay tope
## contra el abuso, y el equipo de un compañero viaja y se sanea.
func _test_emotes(host: NetSession, guest: NetSession) -> void:
	_check(Emotes.LIST.size() == 8 and Emotes.PINGS.size() == 3 and Emotes.emote(0)["text"] == "LGTM" and Emotes.emote(99).is_empty() and Emotes.ping(-1).is_empty(),
		"ocho gestos y tres señales")
	var ids := {}
	for e in Emotes.LIST + Emotes.PINGS:
		ids[e["id"]] = true
		_check(String(e["text"]) != "" and Color(String(e["color"])).a > 0.0, "gesto «%s» con texto y color" % e["id"])
	_check(ids.size() == 11, "gestos y señales sin repetir")
	var times: Array = []
	var allowed := 0
	for k in 10:
		allowed += 1 if Emotes.allow(times, 1.0 + k * 0.1) else 0
	_check(allowed == Emotes.RATE_LIMIT and Emotes.allow(times, 1.0 + Emotes.RATE_WINDOW + 1.0), "tope de gestos seguidos, y pasado un rato se puede otra vez")
	# La rueda: los once botones caben en una pantalla de celular y no se pisan.
	var wheel := EmoteWheel.new()
	wheel.size = Vector2(1440, 648)   # (2400×1080 al 140 % menos algo de muesca)
	wheel._layout()
	var rects: Array = wheel.button_rects()
	# (Once y el del centro, que cambia entre gestos y frases: T271.)
	for page in [false, true]:
		wheel.show_page(page)
		rects = wheel.button_rects()
		var fit := rects.size() == 12
		for i in rects.size():
			fit = fit and Rect2(Vector2.ZERO, wheel.size).encloses(rects[i])
			for j in range(i + 1, rects.size()):
				fit = fit and not (rects[i] as Rect2).grow(-2.0).intersects((rects[j] as Rect2).grow(-2.0))
		_check(fit, "la rueda de %s cabe en el celular y sus botones no se pisan" % ("frases" if page else "gestos"))
	_check(wheel.phrases and wheel._switch.text == "Ver gestos" and EmoteWheel.switch_text(false) == "Ver frases", "la rueda dice a qué página lleva el botón del centro")
	var picked := {"emote": -1, "ping": -1, "phrase": -1}
	wheel.emote_chosen.connect(func(i: int) -> void: picked["emote"] = i)
	wheel.ping_chosen.connect(func(i: int) -> void: picked["ping"] = i)
	wheel.phrase_chosen.connect(func(i: int) -> void: picked["phrase"] = i)
	wheel._pick_emote(4)
	wheel._pick_ping(2)
	wheel._pick_phrase(3)
	_check(picked["emote"] == 4 and picked["ping"] == 2 and picked["phrase"] == 3 and not wheel.is_open(), "elegir un gesto, una señal o una frase cierra la rueda y avisa")
	wheel.free()

	# Por la red.
	var got := {"host_emote": [], "guest_emote": [], "host_ping": [], "guest_ping": []}
	var he := func(id: int, index: int) -> void: got["host_emote"].append([id, index])
	var ge := func(id: int, index: int) -> void: got["guest_emote"].append([id, index])
	var hp := func(id: int, zone: String, pos: Vector2, index: int) -> void: got["host_ping"].append([id, zone, pos, index])
	var gp := func(id: int, zone: String, pos: Vector2, index: int) -> void: got["guest_ping"].append([id, zone, pos, index])
	host.presence.emoted.connect(he)
	guest.presence.emoted.connect(ge)
	host.presence.pinged.connect(hp)
	guest.presence.pinged.connect(gp)
	var guest_id := guest.my_id()
	guest.presence.send_emote(0)
	_check(got["guest_emote"] == [[guest_id, 0]], "mi gesto lo veo yo al momento")
	var ok := await _until(func() -> bool: return got["host_emote"] == [[guest_id, 0]])
	_check(ok, "y le llega al compañero, con quién lo hizo")
	guest.presence.send_emote(99)
	_check(got["guest_emote"].size() == 1, "un gesto que no existe no se envía")
	host.presence.set_local("campamento", Vector2(500, 500), Vector2.DOWN, {"state": "idle"})
	host.presence.send_ping(1, Vector2(640, 380))
	ok = await _until(func() -> bool: return got["guest_ping"].size() == 1)
	_check(ok and got["guest_ping"][0][0] == 1 and got["guest_ping"][0][1] == "campamento" and (got["guest_ping"][0][2] as Vector2) == Vector2(640, 380) and got["guest_ping"][0][3] == 1
		and got["host_ping"].size() == 1, "una señal llega con su zona, su sitio y quién la puso")
	# Los dibujados: el bocadillo y la señal, y la señal en el minimapa solo en su zona.
	var avatars := PeerAvatars.new()
	avatars.presence = guest.presence
	avatars.zone_id = "campamento"
	avatars.enabled = true
	root.add_child(avatars)
	await process_frame
	host.presence.send_emote(3)
	host.presence.send_ping(0, Vector2(100, 100))
	ok = await _until(func() -> bool: return avatars._bubbles.has(1) and avatars.pings().size() == 1)
	_check(ok and avatars._bubbles[1]["index"] == 3 and avatars.map_marks().any(func(m: Dictionary) -> bool: return m["kind"] == "ping" and m["pos"] == Vector2(100, 100)),
		"el bocadillo sale sobre quien lo hizo y la señal va al mundo y al minimapa")
	avatars.zone_id = "ruinas"
	host.presence.send_ping(2, Vector2(5, 5))
	await _until(func() -> bool: return got["guest_ping"].size() >= 3)
	_check(avatars.pings().size() == 1, "una señal de otra zona no se dibuja aquí")
	# T271: frases rápidas y chat de texto.
	var talk := {"host_said": [], "guest_said": [], "host_chat": [], "guest_chat": []}
	var hs := func(id: int, index: int) -> void: talk["host_said"].append([id, index])
	var gs := func(id: int, index: int) -> void: talk["guest_said"].append([id, index])
	var hc := func(id: int, text: String) -> void: talk["host_chat"].append([id, text])
	var gc := func(id: int, text: String) -> void: talk["guest_chat"].append([id, text])
	host.presence.said.connect(hs)
	guest.presence.said.connect(gs)
	host.presence.chatted.connect(hc)
	guest.presence.chatted.connect(gc)
	for s: NetSession in [host, guest]:   # (que los gestos de antes no cuenten para el tope)
		s.presence._rate = {}
	host.presence.send_phrase(0)
	host.presence.send_phrase(99)
	ok = await _until(func() -> bool: return talk["guest_said"] == [[1, 0]] and avatars._bubbles.has(1) and avatars._bubbles[1].get("phrase") == 0)
	_check(ok and talk["host_said"] == [[1, 0]] and avatars._bubbles[1]["text"] == "¡Voy!", "una frase rápida llega al compañero y sale en el bocadillo de quien la dijo")
	if Chat.enabled():
		_check(guest.presence.send_chat("  hola,\n¿vamos   al jefe? mierda ") == "" and talk["guest_chat"] == [[guest_id, "hola, ¿vamos al jefe? ******"]], "mi mensaje sale limpio: una línea, sin espacios de más y con la palabrota tapada")
		ok = await _until(func() -> bool: return talk["host_chat"].size() == 1)
		_check(ok and talk["host_chat"][0] == [guest_id, "hola, ¿vamos al jefe? ******"], "el mensaje le llega al otro, con quién lo escribió")
		guest.presence._chat.rpc("puta " + "a".repeat(300))
		ok = await _until(func() -> bool: return talk["host_chat"].size() == 2)
		_check(ok and (talk["host_chat"][1][1] as String).length() <= Chat.MAX_TEXT and (talk["host_chat"][1][1] as String).begins_with("****"), "lo que llega sin limpiar se limpia y se recorta al recibirlo")
		_check(guest.presence.send_chat("   ") == "" and talk["guest_chat"].size() == 1, "un mensaje vacío no se manda")
		host.presence.send_chat("mensaje largo para el bocadillo, que no cabe entero sobre la cabeza de nadie")
		ok = await _until(func() -> bool: return avatars._bubbles.has(1) and not avatars._bubbles[1].has("phrase"))
		_check(ok and (avatars._bubbles[1]["text"] as String).length() == Chat.BUBBLE_TEXT and (avatars._bubbles[1]["text"] as String).ends_with("…"), "el mensaje escrito también sale en un bocadillo, recortado")
		# Tope de mensajes seguidos.
		var sent := 0
		for k in 10:
			sent += 1 if guest.presence.send_chat("uno más %d" % k) == "" else 0
		_check(sent == Chat.CHAT_LIMIT - 1, "una ráfaga de mensajes se queda en el tope (y se me dice)")
		await _until(func() -> bool: return false, 0.4)
	# Silenciar: de esa persona no llega nada (ni gestos, ni frases, ni chat, ni señales).
	Chat.set_muted("Invitado", true, false)
	_check(host.presence.muted(guest_id) and not host.presence.muted(1) and not guest.presence.muted(1), "silenciar es por nombre, y solo en mi juego")
	var counts := [talk["host_said"].size(), talk["host_chat"].size(), got["host_emote"].size(), got["host_ping"].size()]
	guest.presence._rate = {}
	guest.presence._chat_rate = {}
	guest.presence.send_phrase(2)
	guest.presence.send_emote(1)
	guest.presence.send_ping(0, Vector2(9, 9))
	guest.presence._chat.rpc("me oyes")
	await _until(func() -> bool: return false, 0.5)
	_check(counts == [talk["host_said"].size(), talk["host_chat"].size(), got["host_emote"].size(), got["host_ping"].size()], "de alguien silenciado no llega nada")
	Chat.set_muted("Invitado", false, false)
	_check(not host.presence.muted(guest_id), "quitar el silencio")
	guest.presence._rate = {}
	host.presence._rate = {}
	guest.presence.send_phrase(2)
	ok = await _until(func() -> bool: return talk["host_said"].size() == counts[0] + 1)
	_check(ok, "y vuelve a oírse")
	host.presence.said.disconnect(hs)
	guest.presence.said.disconnect(gs)
	host.presence.chatted.disconnect(hc)
	guest.presence.chatted.disconnect(gc)
	avatars.queue_free()
	for s: NetSession in [host, guest]:
		s.presence._rate = {}
	# Tope: una ráfaga de gestos no inunda a los demás.
	var before: int = got["host_emote"].size()
	for k in 12:
		guest.presence.send_emote(k % 8)
	await _until(func() -> bool: return false, 0.6)
	_check(got["host_emote"].size() - before <= Emotes.RATE_LIMIT, "una ráfaga de gestos se queda en el tope")

	# Inspeccionar: pido el equipo del anfitrión y llega saneado.
	host.presence.inspect_provider = func() -> Dictionary:
		return {"equipment": {"weapon": {"base": "espada_oxidada"}, "raro": "no es un objeto", 7: {}}, "boards": [{"skill": "x"}, null, "basura"], "otra_cosa": 1}
	var seen := {"id": 0, "data": {}}
	var on_seen := func(id: int, data: Dictionary) -> void:
		seen["id"] = id
		seen["data"] = data
	guest.presence.inspected.connect(on_seen)
	guest.presence.request_inspect(1)
	ok = await _until(func() -> bool: return seen["id"] == 1)
	_check(ok and seen["data"]["equipment"].keys() == ["weapon"] and seen["data"]["boards"] == [{"skill": "x"}, null, null] and not seen["data"].has("otra_cosa"),
		"el equipo de un compañero llega, y solo con la forma esperada")
	guest.presence.request_inspect(guest.my_id())
	guest.presence.request_inspect(424242)
	_check(NetPresence.clean_inspect("basura") == {"equipment": {}, "boards": []}, "pedir el mío, el de nadie o recibir basura no rompe nada")
	host.presence.emoted.disconnect(he)
	guest.presence.emoted.disconnect(ge)
	host.presence.pinged.disconnect(hp)
	guest.presence.pinged.disconnect(gp)
	guest.presence.inspected.disconnect(on_seen)


## Distancia media entre dónde está cada enemigo en el anfitrión y dónde lo enseña el espejo.
func _mirror_error(em: EnemyManager, mirror: EnemyManager) -> float:
	var total := 0.0
	var n := 0
	for i in em.ids.size():
		var j := mirror.index_of(em.ids[i])
		if j != -1:
			total += em.positions[i].distance_to(mirror.positions[j])
			n += 1
	return total / n if n > 0 else INF


## El combate por la red (T258): el gestor del anfitrión y un gestor espejo en el invitado,
## unidos por la sesión. Lo que aparece, se mueve, pierde vida, muere o se va en uno, pasa
## en el otro; también con retraso y pérdidas; y lo que llega mal no rompe nada.
func _test_combat(host: NetSession, guest: NetSession) -> void:
	_check(host.combat != null and guest.combat != null and host.combat.name == "Combat" and guest.combat.name == "Combat", "cada sesión lleva su canal de combate, con el mismo nombre en todos")
	Sim.seed_session(258)
	var em := EnemyManager.new()
	root.add_child(em)
	em.bounds = Rect2(-3000, -3000, 6000, 6000)
	var mirror := EnemyManager.new()
	root.add_child(mirror)
	var bug := em.type_index_of("bug")
	for k in 60:
		em.spawn(Vector2.from_angle(TAU * k / 60.0) * (300.0 + (k % 5) * 120.0), [Rarity.Enemy.NORMAL, Rarity.Enemy.NORMAL, Rarity.Enemy.SPECIAL, Rarity.Enemy.ELITE][k % 4] as Rarity.Enemy, bug)
	host.combat.players_provider = func() -> Array: return [{"id": 1, "life": 80.0, "max_life": 120.0, "alive": true}, {"id": guest.my_id(), "life": 0.0, "max_life": 90.0, "alive": false}]
	var opened: Array = []
	var on_open := func(key: String) -> void: opened.append(key)
	guest.combat.combat_changed.connect(on_open)
	host.combat.host_begin(em, "zona_prueba")
	var ok := await _until(func() -> bool: return guest.combat.open_key == "zona_prueba")
	_check(ok and opened == ["zona_prueba"], "el invitado se entera de que el anfitrión tiene un combate abierto")
	guest.combat.attend(mirror)
	ok = await _until(func() -> bool: return mirror.count() == 60)
	var same := ok and mirror.mirror
	for i in em.ids.size():
		var j := mirror.index_of(em.ids[i])
		same = same and j != -1 and mirror.names[j] == em.names[i] and mirror.rarities[j] == em.rarities[i] and mirror.types[j] == em.types[i] \
			and is_equal_approx(mirror.max_lives[j], em.max_lives[i]) and (mirror.traits[j] as Dictionary).get("affixes", []) == (em.traits[i] as Dictionary).get("affixes", [])
	_check(same, "al asistir llegan todos los enemigos, cada uno con su nombre, su rareza y sus afijos")
	# Se mueven y pierden vida en el anfitrión: el espejo los sigue.
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1500:
		for i in em.positions.size():
			em.positions[i] += Vector2(60.0, 20.0) * (1.0 / 60.0)
		await physics_frame
	em.lives[0] = em.max_lives[0] * 0.5
	em.stuns[1] = 5.0
	var caught_up := func() -> bool:
		var a := mirror.index_of(em.ids[0])
		var b := mirror.index_of(em.ids[1])
		return a != -1 and b != -1 and _mirror_error(em, mirror) < 12.0 and absf(mirror.lives[a] / mirror.max_lives[a] - 0.5) < 0.01 and mirror.stuns[b] > 0.0
	ok = await _until(caught_up)
	_check(ok, "el espejo sigue la posición, la vida y el estado de cada enemigo (error medio %.1f px)" % _mirror_error(em, mirror))
	_check(guest.combat.player_states.size() == 2 and is_equal_approx(guest.combat.player_states[1]["life"], 80.0) and not guest.combat.player_states[guest.my_id()]["alive"],
		"con cada instantánea llega la vida de los jugadores")
	# Un golpe local en el espejo no decide nada.
	var j0 := mirror.index_of(em.ids[5])
	var life_before := mirror.lives[j0]
	mirror.hit_in_radius(mirror.positions[j0], 20.0, 1.0e9, 1.0e9, 0.0, 100.0)
	_check(mirror.count() == 60 and is_equal_approx(mirror.lives[mirror.index_of(em.ids[5])], life_before), "en el invitado un golpe no mata ni quita vida: eso lo decide el anfitrión")
	# Muere uno en el anfitrión.
	var died: Array = []
	var on_died := func(id: int, _pos: Vector2, _rarity: int, _type: String) -> void: died.append(id)
	mirror.mirror_died.connect(on_died)
	var victim := em.ids[7]
	em.hit_in_radius(em.positions[7], 6.0, 1.0e9, 1.0e9, 0.0, 100.0)
	ok = await _until(func() -> bool: return died == [victim])
	_check(ok and em.count() == 59 and mirror.count() == 59 and mirror.index_of(victim) == -1, "una muerte en el anfitrión es una muerte en el invitado")
	# Aparece uno nuevo, y cosas que vuelan y que avisan.
	var late := em.spawn(Vector2(1200, -400), Rarity.Enemy.ELITE, bug)
	em.projectiles.append({"pos": Vector2(900, 900), "vel": Vector2(40, 0), "damage": 0.0, "radius": 9.0, "life": 30.0, "color": Color("e0c040")})
	em.hazards.append({"pos": Vector2(-900, 900), "radius": 140.0, "time": 0.0, "delay": 30.0, "damage": 0.0, "color": Color("ff5030")})
	em.pools.append({"pos": Vector2(-900, -900), "radius": 70.0, "life": 30.0, "total": 30.0, "dps": 0.0, "kind": "chaos", "color": Color("6fd36b")})
	ok = await _until(func() -> bool: return mirror.index_of(late) != -1 and mirror.projectiles.size() == 1 and mirror.hazards.size() == 1 and mirror.pools.size() == 1)
	_check(ok and mirror.names[mirror.index_of(late)] == em.names[em.index_of(late)] and (mirror.projectiles[0]["pos"] as Vector2).distance_to(em.projectiles[0]["pos"]) < 30.0
		and is_equal_approx(mirror.hazards[0]["radius"], 140.0) and mirror.pools[0]["color"] == Color("6fd36b"),
		"los que aparecen después, los proyectiles, los avisos y los charcos también llegan")
	# Mala red: 150 ms de retraso y una de cada cinco instantáneas perdida.
	host.combat.debug_delay = 0.15
	host.combat.debug_loss = 0.2
	t0 = Time.get_ticks_msec()
	var worst := 0.0
	while Time.get_ticks_msec() - t0 < 2500:
		for i in em.positions.size():
			em.positions[i] += Vector2(-70.0, 30.0) * (1.0 / 60.0)
		await physics_frame
		if Time.get_ticks_msec() - t0 > 800:
			worst = maxf(worst, _mirror_error(em, mirror))
	_check(worst < 60.0 and mirror.count() == em.count(), "con 150 ms de retraso y un 20 %% de pérdida el espejo sigue de cerca (peor error medio %.0f px, a 76 px/s)" % worst)
	host.combat.debug_delay = 0.0
	host.combat.debug_loss = 0.0
	ok = await _until(func() -> bool: return _mirror_error(em, mirror) < 12.0)
	_check(ok, "y al volver la red buena, se pone al día")
	# Presupuesto: una oleada grande (150 enemigos, 30 proyectiles), cerca de un jugador.
	var anchor := Node2D.new()
	root.add_child(anchor)
	for k in 90:
		em.spawn(Vector2.from_angle(TAU * k / 90.0) * 700.0, Rarity.Enemy.NORMAL, bug)
	for k in 29:
		em.projectiles.append({"pos": Vector2(k * 20.0, 0), "vel": Vector2(0, 30), "damage": 0.0, "radius": 7.0, "life": 30.0, "color": Color.WHITE})
	await _until(func() -> bool: return mirror.count() == em.count())
	# Quietos: solo viaja lo que cambia (y una instantánea completa por segundo).
	host.combat.reset_stats()
	await _until(func() -> bool: return false, 2.0)
	var quiet := host.combat.bytes_per_second()
	# El peor caso: los 150 moviéndose a la vez.
	host.combat.reset_stats()
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2000:
		for i in em.positions.size():
			em.positions[i] += Vector2(50.0, -35.0) * (1.0 / 60.0)
		await physics_frame
	var rate := host.combat.bytes_per_second()
	var one := NetCombat.encode_snapshot(em, 3, host.combat.players_provider.call()).size()
	print("red · presupuesto: %d enemigos y %d proyectiles = %d bytes la instantánea completa; %.1f KB/s por invitado con todos moviéndose, %.1f KB/s con todos quietos" % [
		em.count(), em.projectiles.size(), one, rate / 1024.0, quiet / 1024.0])
	_check(mirror.count() == em.count() and em.count() == 150 and rate > 2000.0 and rate < 26000.0, "una oleada de 150 moviéndose cabe en el presupuesto (%.1f KB/s por invitado)" % (rate / 1024.0))
	_check(quiet < rate * 0.6, "lo que no cambia no viaja: quietos, %.1f KB/s" % (quiet / 1024.0))
	ok = await _until(func() -> bool: return _mirror_error(em, mirror) < 12.0)
	_check(ok, "y con el ahorro el espejo sigue en su sitio")
	anchor.queue_free()
	# Lo que llega mal no rompe nada.
	var before := mirror.count()
	var junk := PackedByteArray()
	for k in 300:
		junk.append((k * 37 + 11) % 256)
	var good := NetCombat.encode_snapshot(em, 9, [])
	_check(not guest.combat.apply_snapshot(mirror, junk.slice(0, 5)) and not mirror.mirror_add("basura") and not mirror.mirror_add({"id": 999999, "pos": Vector2.ZERO, "type": "no_existe"})
		and not mirror.mirror_add({"id": -4, "pos": Vector2.ZERO, "type": "bug"}) and not mirror.mirror_add({"id": 999998, "pos": Vector2(INF, 0), "type": "bug"}),
		"lo que no cuadra se rechaza")
	guest.combat.apply_snapshot(mirror, junk)
	guest.combat.apply_snapshot(mirror, good.slice(0, good.size() / 2))
	guest.combat._last_seq = -1
	_check(mirror.count() == before and guest.combat.apply_snapshot(mirror, good), "una instantánea rota o cortada no tira el juego, y la siguiente buena se aplica")
	guest.combat._last_seq = 100
	_check(not guest.combat.apply_snapshot(mirror, NetCombat.encode_snapshot(em, 90, [])) and guest.combat.apply_snapshot(mirror, NetCombat.encode_snapshot(em, 101, [])),
		"una instantánea que llega tarde (más vieja que la última) no se aplica")
	_check(NetCombat._clean_marks([{"pos": Vector2.ZERO, "kind": "otra_cosa"}, "x", {"pos": "no"}, {"pos": Vector2(1, 1), "radius": 1.0e30, "kind": "beam", "dir": "x"}], "hazard").size() == 1
		and is_equal_approx(NetCombat._clean_marks([{"pos": Vector2(1, 1), "radius": 1.0e30, "kind": "beam", "dir": "x"}], "hazard")[0]["radius"], 6000.0), "los avisos que llegan se sanean")
	# T266: los sucesos de la zona viajan cuando cambian, saneados; y el invitado puede pedir usar uno.
	var states: Array = []
	var uses: Array = []
	var on_state := func(s: Dictionary) -> void: states.append(s)
	var on_use := func(id: int, index: int) -> void: uses.append([id, index])
	guest.combat.zone_state_received.connect(on_state)
	host.combat.event_use_requested.connect(on_use)
	var zone_state := {"events": [{"kind": "cache", "pos": Vector2(100, 50), "state": "ready"}, {"kind": "no_existe", "pos": Vector2.ZERO, "state": "ready"},
		{"kind": "gc", "pos": Vector2(INF, 0), "state": "active"}, {"kind": "shrine", "pos": Vector2.ZERO, "state": "raro"}, "basura"]}
	host.combat.send_zone_state(zone_state)
	ok = await _until(func() -> bool: return states.size() == 1)
	_check(ok and (states[0]["events"] as Array).size() == 1 and states[0]["events"][0]["kind"] == "cache" and states[0]["events"][0]["pos"] == Vector2(100, 50),
		"los sucesos de la zona llegan al invitado, y lo que no cuadra se descarta")
	host.combat.send_zone_state(zone_state)   # igual que antes: no viaja
	zone_state["events"][0]["state"] = "active"
	host.combat.send_zone_state(zone_state)
	ok = await _until(func() -> bool: return states.size() >= 2)
	await _until(func() -> bool: return false, 0.2)
	_check(ok and states.size() == 2 and states[1]["events"][0]["state"] == "active", "el estado de la zona solo viaja cuando cambia")
	guest.combat.send_use_event(0)
	guest.combat.send_use_event(99)
	ok = await _until(func() -> bool: return uses.size() >= 1)
	await _until(func() -> bool: return false, 0.2)
	_check(ok and uses == [[guest.my_id(), 0]], "el invitado pide usar un suceso y el anfitrión sabe quién (uno imposible se ignora)")
	guest.combat.zone_state_received.disconnect(on_state)
	host.combat.event_use_requested.disconnect(on_use)
	# T267: la historia en grupo: bajas y banderas de misión, y las escenas con su votación.
	var story: Array = []
	var scenes: Array = []
	var on_story := func(e: Dictionary) -> void: story.append(e)
	var on_scene := func(id: String, quest: String, step: int) -> void: scenes.append([id, quest, step])
	var on_scene_end := func() -> void: scenes.append("fin")
	var on_votes := func(v: int, t: int) -> void: scenes.append([v, t])
	var on_watch := func(id: int, w: bool) -> void: scenes.append(["mira", id, w])
	var on_vote := func(id: int) -> void: scenes.append(["vota", id])
	guest.combat.story_received.connect(on_story)
	guest.combat.scene_started.connect(on_scene)
	guest.combat.scene_ended.connect(on_scene_end)
	guest.combat.scene_votes_changed.connect(on_votes)
	host.combat.scene_watch_changed.connect(on_watch)
	host.combat.scene_vote_received.connect(on_vote)
	host.combat.send_story({"t": "kill", "zone": "zona1", "rarity": 99, "type": "bug"})
	host.combat.send_story({"t": "flag", "flag": "item_disco"})
	host.combat.send_story({"t": "flag", "flag": 7})
	host.combat.send_story({"t": "otra_cosa"})
	host.combat.send_story({"t": "flag", "flag": "x".repeat(200)})
	ok = await _until(func() -> bool: return story.size() >= 2)
	await _until(func() -> bool: return false, 0.2)
	_check(ok and story == [{"t": "kill", "zone": "zona1", "type": "bug", "rarity": 3}, {"t": "flag", "flag": "item_disco"}], "las bajas y las banderas de misión del anfitrión llegan al invitado, saneadas")
	host.combat.send_scene("llegada_zona1", "principal", 999)
	ok = await _until(func() -> bool: return scenes.size() >= 1)
	_check(ok and scenes[0] == ["llegada_zona1", "principal", 200], "el anfitrión empieza una escena y el invitado sabe cuál y por dónde va su historia")
	guest.combat.send_scene_watch(true)
	guest.combat.send_scene_vote()
	host.combat.send_scene_votes(1, 2)
	host.combat.send_scene_end()
	ok = await _until(func() -> bool: return scenes.size() >= 5)
	_check(ok and scenes.has(["mira", guest.my_id(), true]) and scenes.has(["vota", guest.my_id()]) and scenes.has([1, 2]) and scenes.has("fin"),
		"ver la escena, votar saltarla, cuántos han votado y el final viajan entre los dos")
	# T268: lo del jefe (fase, frase, entrada, ataque de grupo, reinicio) y su barra en el estado de la zona.
	var boss_events: Array = []
	var on_boss := func(e: Dictionary) -> void: boss_events.append(e)
	guest.combat.boss_event_received.connect(on_boss)
	host.combat.send_boss({"t": "phase", "name": "Fase 2", "text": "Se enfada", "color": "no es un color", "index": 99})
	host.combat.send_boss({"t": "say", "type": "daemon", "moment": "wake"})
	host.combat.send_boss({"t": "group", "kind": "spread", "targets": [1, "x", guest.my_id()], "total": 999.0})
	host.combat.send_boss({"t": "group", "kind": "otra", "targets": [1]})
	host.combat.send_boss({"t": "inventado"})
	host.combat.send_boss({"t": "reset"})
	ok = await _until(func() -> bool: return boss_events.size() >= 4)
	await _until(func() -> bool: return false, 0.2)
	_check(ok and boss_events.size() == 4 and boss_events[0] == {"t": "phase", "name": "Fase 2", "text": "Se enfada", "color": "ff8c2a", "index": 12}
		and boss_events[1] == {"t": "say", "type": "daemon", "moment": "wake"} and boss_events[2]["targets"] == [1, guest.my_id()] and boss_events[2]["total"] == 10.0
		and boss_events[3]["t"] == "reset", "lo del jefe (fase, frase, ataque de grupo, reinicio) llega al invitado, saneado")
	states.clear()
	guest.combat.zone_state_received.connect(on_state)
	host.combat.send_zone_state({"events": [], "boss": {"id": 5, "next": 1, "list": [{"at": 0.66, "name": "Fase 2"}, "x", {"at": 7.0}], "shield": 1.5},
		"casting": {5: {"def": {"name": "Nova", "color": "zzz", "kind": "projectile_nova", "count": 9999, "otro": [1, 2]}, "time": 0.5, "total": 1.0, "target": Vector2(INF, 0)}, "x": 3}})
	ok = await _until(func() -> bool: return states.size() == 1)
	_check(ok and states[0]["boss"] == {"id": 5, "next": 1, "list": [{"at": 0.66, "name": "Fase 2"}, {"at": 1.0, "name": ""}], "shield": 1.5}
		and states[0]["casting"].size() == 1 and states[0]["casting"][5]["def"] == {"name": "Nova", "color": "ff8c2a", "kind": "projectile_nova", "count": 64}
		and states[0]["casting"][5]["target"] == Vector2.ZERO, "la barra del jefe y lo que está cargando viajan con el estado de la zona, saneados")
	guest.combat.zone_state_received.disconnect(on_state)
	guest.combat.boss_event_received.disconnect(on_boss)
	guest.combat.story_received.disconnect(on_story)
	guest.combat.scene_started.disconnect(on_scene)
	guest.combat.scene_ended.disconnect(on_scene_end)
	guest.combat.scene_votes_changed.disconnect(on_votes)
	host.combat.scene_watch_changed.disconnect(on_watch)
	host.combat.scene_vote_received.disconnect(on_vote)
	# Se van sin morir, y el combate se cierra.
	em.clear_all()
	ok = await _until(func() -> bool: return mirror.count() == 0)
	_check(ok and died.size() == 1, "si el anfitrión limpia la zona, en el invitado desaparecen sin «morir»")
	host.combat.host_end("campamento")
	ok = await _until(func() -> bool: return guest.combat.open_key == "")
	_check(ok and host.combat.attendees.is_empty() and guest.combat.open_info["to"] == "campamento", "el anfitrión cierra el combate y el invitado se entera, y de a dónde se fue")
	guest.combat.leave()
	_check(not mirror.mirror and guest.combat.mirror == null, "al salir, el gestor del invitado vuelve a ser uno normal")
	# T266: una zona de la historia: qué zona, por dónde, con qué mecánica; y al pasar a otra no hay un «cerrado» en medio.
	var keys: Array = []
	var on_key := func(k: String) -> void: keys.append(k)
	guest.combat.combat_changed.connect(on_key)
	host.combat.host_begin(em, "bosque:7", {"zone": "bosque", "entry": "norte", "seed": 7, "level": 3, "mechanic": {"main": "gc", "minor": 5}, "from": 12})
	ok = await _until(func() -> bool: return guest.combat.open_key == "bosque:7")
	var seen_info: Dictionary = guest.combat.open_info
	_check(ok and seen_info["zone"] == "bosque" and seen_info["entry"] == "norte" and seen_info["seed"] == 7 and seen_info["mechanic"] == {"main": "gc", "minor": ""} and seen_info["from"] == "",
		"abrir el combate de una zona de la historia: llega cuál es, por dónde y su mecánica (saneado)")
	host.combat.host_begin(em, "cueva:8", {"zone": "cueva", "seed": 8, "players": 9})
	ok = await _until(func() -> bool: return guest.combat.open_key == "cueva:8")
	_check(seen_info["players"] == 1 and guest.combat.open_info["players"] == ZoneLayout.MAX_PLAYERS, "con la semilla llega para cuántos se hizo el mapa (acotado; 1 si no viene)")
	_check(ok and keys == ["bosque:7", "cueva:8"], "al pasar el anfitrión de una zona a otra, el invitado recibe la nueva sin un cierre en medio")
	host.combat.host_end()
	await _until(func() -> bool: return guest.combat.open_key == "")
	guest.combat.combat_changed.disconnect(on_key)
	guest.combat.combat_changed.disconnect(on_open)
	host.combat.players_provider = Callable()
	em.queue_free()
	mirror.queue_free()
	await process_frame


func _bag_names(inv: Inventory) -> Array:
	var out: Array = []
	for it in inv.bag:
		if it != null:
			out.append((it as Item).display_name())
	out.sort()
	return out


## (Pruebas) Quita la espera de después de un cambio, para no aguardar los segundos de verdad.
func _unlock(host: NetSession) -> void:
	for d in host.trade._deals.values():
		(d as TradeDeal).lock = 0.0
		(d as TradeDeal).late = false


## Intercambios y regalos entre jugadores (T270): el trato lo lleva el anfitrión, también
## entre dos invitados; se cierra una sola vez y solo si los dos juegos tienen lo ofrecido.
func _test_trade(host: NetSession, guest: NetSession) -> void:
	var db := ItemDatabase.load_from_dir()
	var gen := ItemGenerator.new(db, 77)
	var third := _session("Tercera")
	third.join("127.0.0.1")
	var ok := await _until(func() -> bool: return third.state == NetSession.State.JOINED and host.player_count() == 3 and guest.player_count() == 3)
	_check(ok, "comercio: un tercer jugador entra en la partida")
	var gid := guest.my_id()
	var tid := third.my_id()
	var invs := {}
	var log := {}
	for s: NetSession in [host, guest, third]:
		var inv := Inventory.new()
		var events := {"requested": [], "closed": [], "completed": 0, "gifts": [], "returned": []}
		invs[s] = inv
		log[s] = events
		s.trade.db = db
		s.trade.inventory = func() -> Inventory: return inv
		s.trade.camp_check = func(zone: String) -> bool: return zone == "campamento"
		s.trade.requested.connect(func(from: int) -> void: events["requested"].append(from))
		s.trade.closed.connect(func(reason: String, _detail: String) -> void: events["closed"].append(reason))
		s.trade.completed.connect(func(_gave: Array, _got: Array) -> void: events["completed"] += 1)
		s.trade.gift_received.connect(func(from: int, item: Dictionary, pos: Vector2) -> void: events["gifts"].append([from, item, pos]))
		s.trade.gift_returned.connect(func(item: Dictionary, reason: String) -> void: events["returned"].append([item, reason]))
		s.presence.set_local("campamento", Vector2(100, 100), Vector2.DOWN, {})
	ok = await _until(func() -> bool: return host.trade.can_trade_with(gid) and guest.trade.can_trade_with(1) and host.trade.can_trade_with(tid) and guest.trade.can_trade_with(tid) and third.trade.can_trade_with(gid))
	_check(ok and not host.trade.can_trade_with(1), "comercio: los tres en el campamento pueden intercambiar entre sí (y nadie consigo mismo)")
	var sword := gen.generate(20, Rarity.Item.RARE)
	var kept := gen.generate(20, Rarity.Item.MAGIC)
	kept.locked = true
	var key := KeyItem.new("tarjeta_rack")
	var ring := gen.generate(20, Rarity.Item.RARE)
	var hi: Inventory = invs[host]
	var gi: Inventory = invs[guest]
	var ti: Inventory = invs[third]
	for it in [sword, kept, key]:
		hi.add_item(it)
	gi.add_item(ring)
	var sword_name := sword.display_name()
	var ring_name := ring.display_name()

	# Pedir y aceptar.
	host.trade.request(gid)
	ok = await _until(func() -> bool: return log[guest]["requested"] == [1])
	_check(ok and not host.trade.in_deal(), "comercio: al otro le llega la petición y aún no hay trato")
	guest.trade.answer(1, true)
	ok = await _until(func() -> bool: return host.trade.in_deal() and guest.trade.in_deal())
	_check(ok and host.trade.partner() == gid and guest.trade.partner() == 1, "comercio: al aceptar, los dos tienen el trato abierto con el otro")
	_check(host.trade.toggle(key) != "" and host.trade.toggle(kept) != "" and host.trade.my_offer.is_empty(), "comercio: ni objetos clave ni bloqueados se pueden ofrecer")
	_check(host.trade.toggle(sword) == "", "comercio: un objeto normal se ofrece")
	guest.trade.toggle(ring)
	ok = await _until(func() -> bool: return guest.trade.in_deal() and (guest.trade.deal["offers"][1] as Array).size() == 1 and (host.trade.deal["offers"][gid] as Array).size() == 1)
	_check(ok and not (guest.trade.deal["offers"][1][0] as Dictionary).has("locked"), "comercio: cada uno ve lo que ofrece el otro")
	_check(Item.from_dict(guest.trade.deal["offers"][1][0], db).display_name() == sword_name, "comercio: lo ofrecido se reconstruye igual en el otro juego")
	# Recién cambiada la oferta no se acepta.
	host.trade.accept(true)
	await _until(func() -> bool: return false, 0.15)
	_check(not bool(host.trade.deal["accepted"][1]) and not bool(guest.trade.deal["accepted"][1]), "comercio: nada más cambiar la oferta, «Aceptar» aún no vale")
	_unlock(host)
	host.trade.accept(true)
	ok = await _until(func() -> bool: return bool(guest.trade.deal["accepted"][1]))
	_check(ok and log[host]["completed"] == 0, "comercio: el otro ve mi «Aceptar», y con uno solo no pasa nada")
	# Un cambio a última hora quita el «Aceptar» y abre la cuenta atrás.
	guest.trade.toggle(ring)
	ok = await _until(func() -> bool: return not bool(host.trade.deal["accepted"][1]) and bool(host.trade.deal["late"]))
	_check(ok and float(host.trade.deal["lock"]) > 2.0 and (host.trade.deal["offers"][gid] as Array).is_empty(), "comercio: un cambio a última hora quita el «Aceptar» y abre la cuenta atrás")
	host.trade.accept(true)
	guest.trade.accept(true)
	await _until(func() -> bool: return false, 0.15)
	_check(not bool(host.trade.deal["accepted"][1]) and not bool(host.trade.deal["accepted"][gid]) and log[host]["completed"] == 0, "comercio: durante la cuenta atrás nadie puede aceptar")
	guest.trade.toggle(ring)
	ok = await _until(func() -> bool: return (host.trade.deal["offers"][gid] as Array).size() == 1)
	_unlock(host)
	host.trade.accept(true)
	guest.trade.accept(true)
	ok = await _until(func() -> bool: return log[host]["completed"] == 1 and log[guest]["completed"] == 1)
	_check(ok and _bag_names(gi) == [sword_name] and _bag_names(hi).has(ring_name) and not _bag_names(hi).has(sword_name) and _bag_names(hi).size() == 3,
		"comercio: con los dos «Aceptar», cada objeto pasa al otro inventario")
	_check(not host.trade.in_deal() and not guest.trade.in_deal() and host.trade._deals.is_empty() and host.trade._in_deal.is_empty(), "comercio: hecho el cambio, el trato desaparece")
	guest.trade._c_done(1, var_to_bytes([Item.serialize(sword)]))
	_check(_bag_names(gi) == [sword_name] and log[guest]["completed"] == 1, "comercio: un cambio repetido no vuelve a dar nada (una sola vez)")

	# Entre dos invitados, por el anfitrión; uno puede dar sin recibir nada.
	guest.trade.request(tid)
	ok = await _until(func() -> bool: return log[third]["requested"] == [gid])
	third.trade.answer(gid, true)
	ok = await _until(func() -> bool: return guest.trade.in_deal() and third.trade.in_deal())
	_check(ok and not host.trade.in_deal(), "comercio: dos invitados abren un trato entre ellos y el anfitrión no está dentro")
	guest.trade.toggle(gi.bag.filter(func(it: Variant) -> bool: return it != null)[0])
	ok = await _until(func() -> bool: return (third.trade.deal["offers"][gid] as Array).size() == 1)
	_unlock(host)
	guest.trade.accept(true)
	third.trade.accept(true)
	ok = await _until(func() -> bool: return log[third]["completed"] == 1 and log[guest]["completed"] == 2)
	_check(ok and _bag_names(ti) == [sword_name] and _bag_names(gi).is_empty(), "comercio: entre dos invitados el objeto también cambia de manos")

	# Si a la hora de cerrar a uno ya no le queda lo que ofreció, no se mueve nada.
	host.trade.request(tid)
	await _until(func() -> bool: return (log[third]["requested"] as Array).has(1))
	third.trade.answer(1, true)
	await _until(func() -> bool: return host.trade.in_deal() and third.trade.in_deal())
	var offered: Item = hi.bag.filter(func(it: Variant) -> bool: return it != null and (it as Item).display_name() == ring_name)[0]
	host.trade.toggle(offered)
	await _until(func() -> bool: return (third.trade.deal["offers"][1] as Array).size() == 1)
	hi.bag[hi.bag.find(offered)] = null   # (ya no lo tiene, sin decírselo a nadie)
	_unlock(host)
	host.trade.accept(true)
	third.trade.accept(true)
	ok = await _until(func() -> bool: return (log[host]["closed"] as Array).has("check") and (log[third]["closed"] as Array).has("check"))
	_check(ok and _bag_names(ti) == [sword_name] and log[third]["completed"] == 1 and not third.trade.in_deal(), "comercio: si a uno ya no le queda lo ofrecido, el trato se cierra sin mover nada")
	hi.add_item(offered)

	# Decir que no, y estar lejos.
	third.trade.request(1)
	await _until(func() -> bool: return (log[host]["requested"] as Array).has(tid))
	host.trade.answer(tid, false)
	ok = await _until(func() -> bool: return (log[third]["closed"] as Array).has("declined"))
	_check(ok and not third.trade.in_deal() and third.trade.asked == 0, "comercio: si el otro dice que no, se me avisa y no hay trato")
	# Un trato abierto se cierra si uno se va del campamento.
	host.trade.request(gid)
	await _until(func() -> bool: return (log[guest]["requested"] as Array).size() == 2)
	guest.trade.answer(1, true)
	await _until(func() -> bool: return host.trade.in_deal() and guest.trade.in_deal())
	third.presence.set_local("bosque", Vector2(500, 500), Vector2.DOWN, {})
	guest.presence.set_local("bosque", Vector2(520, 500), Vector2.DOWN, {})
	ok = await _until(func() -> bool: return (log[host]["closed"] as Array).has("far") and (log[guest]["closed"] as Array).has("far"))
	_check(ok and not host.trade.in_deal(), "comercio: si uno se va del campamento, el trato se cierra")
	third.trade.request(gid)
	ok = await _until(func() -> bool: return (log[third]["closed"] as Array).has("far"))
	_check(ok and not guest.trade.can_trade_with(tid), "comercio: fuera de un campamento no se abre un intercambio")

	# Regalos: dejar un objeto para un compañero de mi zona (aquí, fuera del campamento).
	ok = await _until(func() -> bool: return guest.trade.here(tid) and third.trade.here(gid) and not guest.trade.here(1))
	_check(ok, "regalo: se sabe qué compañeros están en mi zona")
	var gift := gen.generate(12, Rarity.Item.MAGIC)
	third.trade.give(gid, gift, Vector2(510, 505))
	ok = await _until(func() -> bool: return (log[guest]["gifts"] as Array).size() == 1)
	_check(ok and log[guest]["gifts"][0][0] == tid and log[guest]["gifts"][0][2] == Vector2(510, 505)
		and Item.from_dict(log[guest]["gifts"][0][1], db).display_name() == gift.display_name(), "regalo: le cae al compañero, en mi sitio, pasando por el anfitrión")
	third.trade.give(1, gift, Vector2(510, 505))
	ok = await _until(func() -> bool: return (log[third]["returned"] as Array).size() == 1)
	_check(ok and log[third]["returned"][0][1] == "far" and (log[host]["gifts"] as Array).is_empty(), "regalo: si el otro no está en mi zona, el objeto vuelve a mí")
	third.trade.give(gid, key, Vector2(510, 505))
	await _until(func() -> bool: return false, 0.2)
	_check((log[guest]["gifts"] as Array).size() == 1, "regalo: un objeto clave no se puede dejar para nadie")
	third.trade._gift.rpc_id(gid, tid, var_to_bytes(Item.serialize(gift)), Vector2.ZERO)
	await _until(func() -> bool: return false, 0.2)
	_check((log[guest]["gifts"] as Array).size() == 1, "regalo: solo valen los que manda el anfitrión")

	# Quien se va en mitad de un trato lo cierra para el otro.
	for s: NetSession in [guest, third]:
		s.presence.set_local("campamento", Vector2(100, 100), Vector2.DOWN, {})
	await _until(func() -> bool: return host.trade.can_trade_with(tid))
	host.trade.request(tid)
	await _until(func() -> bool: return (log[third]["requested"] as Array).size() >= 3)
	third.trade.answer(1, true)
	await _until(func() -> bool: return host.trade.in_deal())
	third.leave()
	ok = await _until(func() -> bool: return (log[host]["closed"] as Array).has("left") and host.player_count() == 2 and guest.player_count() == 2)
	_check(ok and not host.trade.in_deal() and host.trade._deals.is_empty(), "comercio: si el otro se va de la partida, el trato se cierra")
	third.queue_free()
	for s: NetSession in [host, guest]:
		s.trade.inventory = Callable()
	await process_frame


## Una sesión en el puerto de las pruebas de reconexión.
func _session_at(player_name: String, at_port: int) -> NetSession:
	var s := _session(player_name)
	s.port = at_port
	return s


## Reconectar (T272): un invitado al que se le corta la conexión vuelve solo a la misma
## partida; si quien se cae es el anfitrión, el invitado más antiguo puede relevarlo y los
## demás entran con él; y si nadie vuelve, la sesión termina como antes.
func _test_reconnect() -> void:
	_check(NetSession.reconnect_text(41.2, false, "Ana").contains("42") and NetSession.reconnect_text(10.0, true, "Ana").contains("Ana")
		and NetSession.takeover_text("Ana").contains("Ana") and NetSession.restored_text(true, "Ana") != NetSession.restored_text(false, "Ana"), "reconectar: los textos dicen cuánto queda y quién")
	var at := TEST_PORT + 4
	var host := _session_at("Ana", at)
	_check(host.host() == "", "reconectar: partida abierta")
	var g1 := _session_at("Beto", at)
	var g2 := _session_at("Caro", at)
	g1.join("127.0.0.1", at)
	await _until(func() -> bool: return g1.state == NetSession.State.JOINED)
	g2.join("127.0.0.1", at)
	var ok := await _until(func() -> bool: return g2.state == NetSession.State.JOINED and host.player_count() == 3 and g1.player_count() == 3)
	_check(ok, "reconectar: tres en la partida")
	var log := {"lost": 0, "restored": [], "ended": "", "g2_lost": 0, "g2_restored": [], "g2_ended": ""}
	g1.link_lost.connect(func() -> void: log["lost"] += 1)
	g1.link_restored.connect(func(same: bool) -> void: log["restored"].append(same))
	g1.ended.connect(func(reason: String) -> void: log["ended"] = reason)
	g2.link_lost.connect(func() -> void: log["g2_lost"] += 1)
	g2.link_restored.connect(func(same: bool) -> void: log["g2_restored"].append(same))
	g2.ended.connect(func(reason: String) -> void: log["g2_ended"] = reason)
	var seed := host.session_seed
	var old_id := g1.my_id()

	# Se le corta a un invitado: no se da por perdida, y vuelve solo a la misma partida.
	g1.debug_drop()
	_check(g1.reconnecting() and not g1.active() and g1.player_count() == 0 and log["lost"] == 1 and g1.reconnect_left > 50.0 and log["ended"] == "",
		"corte: la sesión pasa a reintentar, sin darse por terminada")
	ok = await _until(func() -> bool: return host.player_count() == 2)
	_check(ok, "corte: el anfitrión deja de contar a quien se cayó")
	ok = await _until(func() -> bool: return g1.state == NetSession.State.JOINED and host.player_count() == 3, 6.0)
	_check(ok and log["restored"] == [true] and g1.session_seed == seed and g1.my_id() != old_id and g1.player_count() == 3 and not g1.reconnecting(),
		"corte: vuelve solo, a la misma partida (misma semilla), en pocos segundos")
	_check(host.players().filter(func(p: Dictionary) -> bool: return p["name"] == "Beto").size() == 1, "corte: está una vez en la lista, no dos")

	# El anfitrión da por perdido a un invitado callado; si solo era un corte, vuelve a entrar.
	old_id = g1.my_id()
	host._guest_silence[old_id] = NetSession.GUEST_TIMEOUT + 1.0
	ok = await _until(func() -> bool: return log["lost"] == 2)
	_check(ok, "invitado callado: el anfitrión lo quita y él se entera")
	ok = await _until(func() -> bool: return g1.state == NetSession.State.JOINED and host.player_count() == 3 and g1.my_id() != old_id, 6.0)
	_check(ok and log["restored"] == [true, true], "invitado callado: si sigue ahí, vuelve a entrar")
	# El invitado deja de oír al anfitrión (la wifi se fue sin avisar): también reintenta.
	g2._silence = NetSession.LINK_TIMEOUT + 1.0
	ok = await _until(func() -> bool: return log["g2_lost"] == 1)
	ok = await _until(func() -> bool: return g2.state == NetSession.State.JOINED and host.player_count() == 3, 6.0) and ok
	_check(ok and log["g2_restored"] == [true], "anfitrión callado: el invitado corta y vuelve a llamar")

	# Se cae el anfitrión (sin despedirse): los invitados reintentan y el más antiguo puede relevarlo.
	var heir: NetSession = g1 if g1.my_id() < g2.my_id() else g2
	var other: NetSession = g2 if heir == g1 else g1
	var heir_key := "restored" if heir == g1 else "g2_restored"
	var other_key := "g2_restored" if heir == g1 else "restored"
	host._drop_peer_only()
	host.state = NetSession.State.OFF
	host._stop_beacon()
	ok = await _until(func() -> bool: return heir.reconnecting() and other.reconnecting())
	_check(ok and heir.successor() == heir.last_id and other.successor() == heir.last_id and other.successor_name() == String(heir.me["name"]) and heir.last_host_name() == "Ana",
		"anfitrión caído: todos saben quién es el relevo")
	_check(not heir.can_take_over() and not other.can_take_over(), "anfitrión caído: el relevo no se ofrece al instante (puede ser solo un corte)")
	heir.offer_after = 0.0
	other.offer_after = 0.0
	_check(heir.can_take_over() and not other.can_take_over(), "anfitrión caído: pasado un rato se le ofrece al relevo, y solo a él")
	_check(await heir.take_over() == "" and heir.is_host() and heir.session_seed != seed and heir.player_count() == 1, "relevo: reabre la partida como anfitrión")
	ok = await _until(func() -> bool: return other.state == NetSession.State.JOINED and heir.player_count() == 2, 8.0)
	_check(ok and log[other_key][-1] == false and other.session_seed == heir.session_seed and other.roster[1]["name"] == heir.me["name"],
		"relevo: el otro, que seguía llamando, entra en la partida reabierta y sabe que es otra")
	_check((log[heir_key] as Array).size() == (2 if heir == g1 else 1), "relevo: quien releva no «vuelve» a ninguna parte")

	# El anfitrión que cierra a propósito se despide: nadie se queda intentando volver.
	heir.leave()
	ok = await _until(func() -> bool: return (log["g2_ended"] if other == g2 else log["ended"]) == "host_left")
	_check(ok and not other.reconnecting() and not other.active(), "cierre a propósito: termina al momento, sin reintentos")

	# Y si nadie vuelve en el minuto, se da por terminada.
	_check(heir.host() == "", "reconectar: otra partida")
	other.join("127.0.0.1", at)
	await _until(func() -> bool: return other.state == NetSession.State.JOINED)
	heir._drop_peer_only()
	heir.state = NetSession.State.OFF
	heir._stop_beacon()
	await _until(func() -> bool: return other.reconnecting())
	other.reconnect_left = 0.3
	ok = await _until(func() -> bool: return not other.reconnecting())
	_check(ok and not other.active() and (log["g2_ended"] if other == g2 else log["ended"]) == "host_left" and other.player_count() == 0, "sin vuelta en el minuto: la sesión termina con su aviso")
	for s: NetSession in [host, g1, g2]:
		s.leave()


func _run() -> void:
	# Textos y anuncios (sin red).
	_check(NetSession.failure_text("version", "5.1.0", "5.2.0").contains("v5.1") and NetSession.failure_text("version", "5.1.0", "5.2.0").contains("v5.2"),
		"versión distinta: el mensaje dice las dos")
	_check(NetSession.failure_text("full", "4", "5.2.0").contains("4 de 4") and NetSession.failure_text("timeout", "", "x") == NetSession.MESSAGES["timeout"], "mensajes de sala llena y sin respuesta")
	var ad := NetSession.parse_beacon('{"game":"pathoverflow","version":"5.2.0","name":"Alf","zone":"campamento","players":2,"max":4,"port":47230}', "192.168.1.7")
	_check(ad.get("name") == "Alf" and ad.get("players") == 2 and ad.get("address") == "192.168.1.7" and ad.get("port") == 47230, "un anuncio de partida se lee")
	_check(NetSession.parse_beacon('{"game":"otro","port":47230}', "x").is_empty() and NetSession.parse_beacon("basura", "x").is_empty()
		and NetSession.parse_beacon('{"game":"pathoverflow","port":80}', "x").is_empty(), "anuncios ajenos, rotos o con un puerto raro se ignoran")
	_check(NetSession._clean({"name": "  " + "x".repeat(60), "level": 9999, "class_id": 7})["name"].length() == 24
		and NetSession._clean({"level": 9999})["level"] == 100, "lo que llega de otro jugador se recorta")

	# Crear una partida.
	var host := _session("Anfitriona")
	_check(not host.active() and host.my_id() == 0, "sin sesión: apagada")
	_check(host.host() == "" and host.is_host() and host.my_id() == 1 and host.player_count() == 1 and host.players()[0]["host"] and host.players()[0]["me"],
		"crear partida: soy el anfitrión y estoy solo")
	_check(host.session_seed != 0 and not host.shared(), "la partida nace con su semilla; sola, el mundo sigue siendo mío (se puede parar)")
	var second_host := _session("Otra")
	_check(second_host.host() == NetSession.MESSAGES["port"] and not second_host.active(), "dos partidas en el mismo puerto: la segunda lo dice")
	second_host.queue_free()

	# Unirse.
	var guest := _session("Invitado")
	var events := {"joined": 0, "failed": "", "ended": ""}
	guest.joined.connect(func() -> void: events["joined"] += 1)
	guest.failed.connect(func(reason: String, _detail: String) -> void: events["failed"] = reason)
	guest.ended.connect(func(reason: String) -> void: events["ended"] = reason)
	guest.join("127.0.0.1")
	_check(guest.state == NetSession.State.JOINING, "unirse: conectando")
	var ok := await _until(func() -> bool: return guest.state == NetSession.State.JOINED and host.player_count() == 2)
	_check(ok and events["joined"] == 1 and guest.player_count() == 2 and not guest.is_host() and guest.my_id() > 1, "unirse: dentro, y los dos ven a dos jugadores")
	var seen: Array = guest.players()
	_check(seen.size() == 2 and seen[0]["name"] == "Anfitriona" and seen[0]["host"] and not seen[0]["me"] and seen[1]["name"] == "Invitado" and seen[1]["me"],
		"el invitado ve al anfitrión primero y se reconoce a sí mismo")
	_check(host.players()[1]["name"] == "Invitado" and host.players()[1]["level"] == guest.me["level"], "el anfitrión ve el nombre y el nivel del invitado")
	_check(guest.session_seed == host.session_seed and host.shared() and guest.shared(), "la semilla del anfitrión llega al invitado, y con dos el mundo es de todos (ni pausa ni tiempo frenado)")

	# T263: el invitado mide su ida y vuelta hasta el anfitrión y todos la ven.
	guest._ping_time = NetSession.PING_EVERY
	ok = await _until(func() -> bool: return guest.my_ping > 0 and host.ping_of(guest.my_id()) > 0)
	_check(ok and guest.my_ping < 500 and host.ping_of(1) == 0 and guest.ping_of(guest.my_id()) == host.ping_of(guest.my_id()),
		"calidad de conexión: el invitado mide su ida y vuelta (%d ms) y el anfitrión la reparte" % guest.my_ping)
	await _test_presence(host, guest)
	await _test_party(host, guest)
	await _test_emotes(host, guest)
	await _test_combat(host, guest)
	await _test_trade(host, guest)

	# Versión distinta.
	var old := _session("Antiguo", "0.0.1")
	var old_fail := {"reason": "", "detail": ""}
	old.failed.connect(func(reason: String, detail: String) -> void:
		old_fail["reason"] = reason
		old_fail["detail"] = detail)
	old.join("127.0.0.1")
	ok = await _until(func() -> bool: return old_fail["reason"] != "")
	_check(ok and old_fail["reason"] == "version" and String(old_fail["detail"]).contains("misma versión") and not old.active() and host.player_count() == 2,
		"versión distinta: no entra, y se le dice por qué")
	old.queue_free()

	# Sala llena.
	var extra: Array[NetSession] = []
	for k in 2:
		var g := _session("Extra %d" % k)
		g.join("127.0.0.1")
		extra.append(g)
	ok = await _until(func() -> bool: return host.player_count() == 4 and extra[0].state == NetSession.State.JOINED and extra[1].state == NetSession.State.JOINED)
	_check(ok and guest.player_count() == 4, "caben cuatro, y todos ven a los cuatro")
	var fifth := _session("Quinto")
	var fifth_fail := {"reason": ""}
	fifth.failed.connect(func(reason: String, _d: String) -> void: fifth_fail["reason"] = reason)
	fifth.join("127.0.0.1")
	ok = await _until(func() -> bool: return fifth_fail["reason"] != "")
	_check(ok and fifth_fail["reason"] == "full" and host.player_count() == 4, "sala llena: el quinto no entra")
	fifth.queue_free()

	# Un invitado se va: los demás lo ven.
	extra[1].leave()
	ok = await _until(func() -> bool: return host.player_count() == 3 and guest.player_count() == 3)
	_check(ok and not extra[1].active() and extra[1].player_count() == 0, "salir: los demás dejan de verlo")
	_check(extra[1].presence.peers.is_empty() and not host.presence.peers.has(extra[1].my_id()), "quien sale deja de estar entre los que se ven")
	extra[1].queue_free()

	# Anunciarse y encontrar partidas en la red local.
	var finder := _session("Buscador")
	_check(finder.scan(), "buscar partidas: escuchando")
	ok = await _until(func() -> bool: return finder.found_games().size() == 1)
	var found: Array = finder.found_games()
	_check(ok and found[0]["name"] == "Anfitriona" and found[0]["players"] == 3 and found[0]["max"] == 4 and found[0]["zone"] == "campamento"
		and found[0]["same_version"] and found[0]["port"] == TEST_PORT, "la partida aparece sola en la lista, con quién, dónde y cuántos")
	finder.join(String(found[0]["address"]), int(found[0]["port"]))
	ok = await _until(func() -> bool: return finder.state == NetSession.State.JOINED and host.player_count() == 4)
	_check(ok, "unirse desde la lista, sin escribir direcciones")
	ok = await _until(func() -> bool: return finder.found_games().size() == 1 and finder.found_games()[0]["players"] == 4)
	_check(ok, "la lista se pone al día cuando entra alguien")

	# El anfitrión cierra: todos fuera, con su aviso, y la partida desaparece de la lista.
	host.leave()
	ok = await _until(func() -> bool: return events["ended"] == "host_left" and not guest.active() and not finder.active())
	_check(ok and guest.player_count() == 0 and NetSession.MESSAGES.has("host_left"), "el anfitrión se va: la partida termina para todos y se avisa")
	_check(guest.session_seed == 0 and host.session_seed == 0 and not guest.shared(), "sin partida no hay semilla de sesión ni mundo compartido")
	ok = await _until(func() -> bool: return finder.found_games().is_empty(), NetSession.GAME_TTL + 2.0)
	_check(ok, "una partida cerrada desaparece de la lista")

	# Unirse a donde no hay nadie.
	var alone := _session("Solo")
	var alone_fail := {"reason": ""}
	alone.failed.connect(func(reason: String, _d: String) -> void: alone_fail["reason"] = reason)
	alone.join("127.0.0.1")
	ok = await _until(func() -> bool: return alone_fail["reason"] != "", NetSession.JOIN_TIMEOUT + 3.0)
	_check(ok and alone_fail["reason"] in ["connect", "timeout"] and not alone.active(), "unirse a una partida que no existe: falla con su mensaje")

	# Se puede volver a abrir después de cerrar.
	_check(host.host() == "" and host.player_count() == 1, "cerrar y volver a abrir la partida")
	host.leave()
	await _test_reconnect()
	for child in root.get_children():
		if child is NetSession:
			child.queue_free()
	await process_frame
	_done = true
	print("red: %d fallo(s)" % _failures)
	quit(1 if _failures > 0 else 0)
