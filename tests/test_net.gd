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
	for child in root.get_children():
		if child is NetSession:
			child.queue_free()
	await process_frame
	_done = true
	print("red: %d fallo(s)" % _failures)
	quit(1 if _failures > 0 else 0)
