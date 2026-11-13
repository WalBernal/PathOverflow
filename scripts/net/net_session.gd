class_name NetSession
extends Node
## La sesión de juego en red (T249): crear una partida, unirse a una, salir y saber quién
## está. Manda el anfitrión (docs/coop_propuesta.md): su juego es el servidor y los demás
## se conectan a él. De 2 a 4 jugadores.
##
## Un solo transporte para todo el roadmap: **WebSocket**. En la red de casa el invitado se
## conecta directo al anfitrión; por internet (fase 55) pasará por un repetidor con la
## misma conexión, sin reescribir nada de lo que va encima.
##
## Encontrar partidas en la misma wifi: el anfitrión se anuncia cada segundo por la red
## local (`LanBeacon`) y quien busca las ve aparecer en una lista (`scan`).
##
## Cada NetSession tiene su propio MultiplayerAPI colgado de su ruta, así que dos sesiones
## pueden convivir en un mismo proceso (las pruebas montan anfitrión e invitado así).

## Cambió la lista de jugadores.
signal roster_changed
## Entré en una partida (como invitado) o la abrí (como anfitrión).
signal joined
## No se pudo entrar: `reason` es "version", "full", "connect" o "timeout"; `detail`, el texto para enseñar.
signal failed(reason: String, detail: String)
## La sesión terminó sin que yo lo pidiera: "host_left" o "kicked".
signal ended(reason: String)
## Cambió la lista de partidas encontradas en la red local.
signal games_changed

enum State { OFF, HOSTING, JOINING, JOINED, RECONNECTING }

const PORT := 47230
const BEACON_PORT := 47231
const MAX_PLAYERS := 4
const JOIN_TIMEOUT := 8.0
const BEACON_EVERY := 1.0
## Una partida que deja de anunciarse desaparece de la lista a los…
const GAME_TTL := 3.5
const PROTOCOL := "pathoverflow"

const MESSAGES := {
	"version": "Tu amigo va en la %s y tú en la %s. Tenéis que tener la misma versión.",
	"full": "Esa partida ya está llena (%d de %d).",
	"connect": "No se pudo conectar con esa partida. ¿Seguís en la misma wifi?",
	"timeout": "La partida no respondió. ¿Sigue abierta?",
	"host_left": "El anfitrión cerró la partida.",
	"port": "No se pudo abrir la partida: el puerto está ocupado (¿ya hay otra abierta en este equipo?).",
	# Por el repetidor de internet (T262).
	"sala": "No hay ninguna partida con ese código.",
	"llena": "Esa partida ya está llena.",
	"ocupada": "Ya hay una partida abierta con ese código.",
	"relay": "Se perdió la conexión con el repetidor.",
	"cuenta": "Para jugar por internet hay que entrar con tu cuenta. Entra (o vuelve a entrar) y prueba otra vez.",
	"repetida": "Esa cuenta ya está en la partida desde otro dispositivo.",
	"relay_connect": "No se pudo llegar al repetidor. ¿Hay internet?",
}

var state := State.OFF
## Quién soy en la sesión: {name, class_id, level, zone}. Lo pone el juego antes de crear o unirse.
var me: Dictionary = {}
var version := ""
## Jugadores de la sesión: {id de par (1 = anfitrión): {name, class_id, level, zone}}.
var roster: Dictionary = {}
## La semilla del azar de la partida (T254): la elige el anfitrión al abrirla y llega a
## cada invitado con la lista de jugadores. 0 sin partida.
var session_seed := 0
## Partidas encontradas en la red local: {"ip:puerto": {name, players, max, zone, version, address, port, seen}}.
var games: Dictionary = {}
var port := PORT
var beacon_port := BEACON_PORT
## A dónde se anuncia el anfitrión (toda la red local). Las pruebas lo cambian a 127.0.0.1.
var beacon_address := "255.255.255.255"

## Posición y aspecto de los jugadores de la sesión (T250).
var presence: NetPresence
var combat: NetCombat
var trade: NetTrade

var _api: SceneMultiplayer
var _join_time := 0.0
var _beacon: PacketPeerUDP
var _beacon_time := 0.0
var _scanner: PacketPeerUDP


func _init() -> void:
	version = GameVersion.full()
	# La red no se detiene con la pausa del juego (un menú abierto pausa el árbol): los
	# compañeros siguen ahí y siguen viéndome.
	process_mode = Node.PROCESS_MODE_ALWAYS


func _enter_tree() -> void:
	_api = SceneMultiplayer.new()
	get_tree().set_multiplayer(_api, get_path())
	_api.peer_connected.connect(_on_peer_connected)
	_api.peer_disconnected.connect(_on_peer_disconnected)
	_api.connected_to_server.connect(_on_connected)
	_api.connection_failed.connect(func() -> void: _fail("connect"))   # (reintentando, _fail solo apunta el intento fallido)
	_api.server_disconnected.connect(_on_server_gone)
	if presence == null:
		# Dónde está y cómo se ve cada jugador (T250). Con nombre fijo: su ruta tiene que
		# coincidir en todos los juegos.
		presence = NetPresence.new()
		presence.name = "Presence"
		add_child(presence)
	if combat == null:
		combat = NetCombat.new()   # el combate del anfitrión, hacia los invitados (T258)
		combat.name = "Combat"
		add_child(combat)
	if trade == null:
		trade = NetTrade.new()   # intercambios y regalos entre jugadores (T270)
		trade.name = "Trade"
		add_child(trade)


func _exit_tree() -> void:
	leave()
	for i in 12:   # (al cerrar el juego: que la despedida salga antes de irse)
		if _linger == null:
			break
		_linger.poll()
		OS.delay_msec(10)
	_end_linger()
	stop_scan()
	get_tree().set_multiplayer(null, get_path())


func my_id() -> int:
	return _api.get_unique_id() if state in [State.HOSTING, State.JOINED] else 0


func is_host() -> bool:
	return state == State.HOSTING


func active() -> bool:
	return state in [State.HOSTING, State.JOINED]


func player_count() -> int:
	return roster.size()


## Hay alguien más en la partida: el mundo ya no es solo mío (no se para ni se frena, T254).
func shared() -> bool:
	return active() and roster.size() > 1


## Los jugadores en orden (el anfitrión primero): [{id, name, class_id, level, zone, me, host}].
func players() -> Array:
	var ids := roster.keys()
	ids.sort()
	var out: Array = []
	for id in ids:
		var p: Dictionary = (roster[id] as Dictionary).duplicate()
		p["id"] = int(id)
		p["me"] = int(id) == my_id()
		p["host"] = int(id) == 1
		out.append(p)
	return out


# --- Anfitrión ---

## Abre una partida. "" si fue bien; si no, el texto del problema.
func host() -> String:
	leave()
	_end_linger()   # (el puerto tiene que estar libre ya)
	var peer := WebSocketMultiplayerPeer.new()
	if peer.create_server(port) != OK:
		return MESSAGES["port"]
	_api.multiplayer_peer = peer
	state = State.HOSTING
	roster = {1: _clean(me)}
	var fresh := RandomNumberGenerator.new()
	fresh.randomize()
	session_seed = int(fresh.randi() & 0x7ffffffe) + 1   # nunca 0
	_known = [1]
	_names = {1: String(roster[1]["name"])}
	_start_beacon()
	roster_changed.emit()
	joined.emit()
	return ""


# --- Por internet, a través del repetidor (T262: prototipo; la pantalla es T263) ---

## El repetidor por el que va esta sesión (null: conexión directa en la red local).
var _relay: RelayPeer
## El código de la partida por internet en la que estoy ("" si no es por internet).
var room_code := ""


# --- Calidad de la conexión (T263) ---

const PING_EVERY := 2.0
## Hasta cuántos milisegundos de ida y vuelta se juega bien, y hasta cuántos regular.
const PING_GOOD := 130
const PING_FAIR := 280
## Mi ida y vuelta hasta el anfitrión, suavizada, en ms (0 si soy el anfitrión o no hay sesión).
var my_ping := 0
var _ping_time := 0.0


## 0 = bien, 1 = regular, 2 = mal.
static func quality(ms: int) -> int:
	return 0 if ms <= PING_GOOD else (1 if ms <= PING_FAIR else 2)


static func quality_color(ms: int) -> Color:
	return [Color("6fd36b"), Color("e0c040"), Color("e0503a")][quality(ms)]


## «85 ms» / «310 ms · va mal».
static func quality_text(ms: int) -> String:
	return "%d ms%s" % [ms, ["", " · regular", " · va mal"][quality(ms)]]


## Los ms de ida y vuelta del jugador `id` hasta el anfitrión (0 el anfitrión).
func ping_of(id: int) -> int:
	return int((roster.get(id, {}) as Dictionary).get("ping", 0))


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _ping(stamp: int) -> void:
	if state == State.HOSTING:
		_guest_silence[_api.get_remote_sender_id()] = 0.0   # sigue ahí (T272)
		_pong.rpc_id(_api.get_remote_sender_id(), stamp)


@rpc("authority", "call_remote", "unreliable_ordered")
func _pong(stamp: int) -> void:
	var ms := clampi(Time.get_ticks_msec() - stamp, 0, 9999)
	_silence = 0.0
	var before := my_ping
	my_ping = ms if my_ping == 0 else roundi(lerpf(float(my_ping), float(ms), 0.4))
	# Se lo cuento a los demás solo cuando cambia de verdad (de tramo, o más de 40 ms).
	if quality(before) != quality(my_ping) or absi(my_ping - _ping_told) > 40 or _ping_told == 0:
		_ping_told = my_ping
		set_me(me)


var _ping_told := 0


## Abre una partida en la sala `code` del repetidor `url`. "" si se pudo empezar; el
## resultado definitivo llega por `joined` (dentro) o por `ended("relay…")`.
func host_relay(url: String, code: String, token := "") -> String:
	leave()
	var peer := RelayPeer.new()
	if peer.open(url, code, true, version, token) != OK:
		return MESSAGES["relay_connect"]
	room_code = code
	peer.refused.connect(func(reason: String) -> void: _relay_failed(reason))
	_relay = peer
	_api.multiplayer_peer = peer
	state = State.HOSTING
	roster = {1: _clean(me)}
	var fresh := RandomNumberGenerator.new()
	fresh.randomize()
	session_seed = int(fresh.randi() & 0x7ffffffe) + 1
	_known = [1]
	_names = {1: String(roster[1]["name"])}
	roster_changed.emit()
	joined.emit()
	return ""


## Se une a la sala `code` del repetidor `url`. El resultado llega por `joined` o `failed`.
func join_relay(url: String, code: String, token := "") -> void:
	leave()
	var peer := RelayPeer.new()
	if peer.open(url, code, false, version, token) != OK:
		_fail("relay_connect")
		return
	room_code = code
	_link = {"kind": "relay", "url": url, "code": code}
	peer.refused.connect(func(reason: String) -> void: _relay_failed(reason))
	_relay = peer
	_api.multiplayer_peer = peer
	state = State.JOINING
	_join_time = -RelayPeer.CONNECT_TIMEOUT   # (el repetidor puede tardar en despertar)


func via_relay() -> bool:
	return _relay != null


func _relay_failed(reason: String) -> void:
	if state == State.HOSTING:
		_close()
		roster_changed.emit()
		ended.emit(reason if MESSAGES.has(reason) else "relay")
	else:
		_fail(reason if MESSAGES.has(reason) else "relay_connect")


func _on_peer_connected(_id: int) -> void:
	pass   # (el anfitrión espera el saludo del invitado antes de contarlo)


func _on_peer_disconnected(id: int) -> void:
	if state == State.HOSTING and roster.has(id):
		roster.erase(id)
		_send_roster()


## El invitado se presenta. El anfitrión comprueba la versión y el sitio.
@rpc("any_peer", "call_remote", "reliable")
func _hello(info: Dictionary) -> void:
	if state != State.HOSTING:
		return
	var id := _api.get_remote_sender_id()
	var theirs := _text(info.get("version", ""), 16)
	if theirs != version:
		_rejected.rpc_id(id, "version", version)
		_drop_later(id)
		return
	if roster.size() >= MAX_PLAYERS:
		_rejected.rpc_id(id, "full", "%d" % roster.size())
		_drop_later(id)
		return
	roster[id] = _clean(info)
	_send_roster()


## Mi ficha cambió (otro personaje, subí de nivel, cambié de zona): se actualiza para todos.
func set_me(info: Dictionary) -> void:
	info = info.duplicate()
	info["ping"] = _ping_told   # (mi calidad de conexión no la sabe quien me describe)
	var clean := _clean(info)
	if clean == _clean(me):
		return
	me = clean
	if state == State.HOSTING:
		roster[1] = clean
		_send_roster()
	elif state == State.JOINED:
		_update_me.rpc_id(1, clean)


@rpc("any_peer", "call_remote", "reliable")
func _update_me(info: Dictionary) -> void:
	var id := _api.get_remote_sender_id()
	if state == State.HOSTING and roster.has(id):
		roster[id] = _clean(info)
		_send_roster()


func _send_roster() -> void:
	_roster.rpc(roster, session_seed)
	_announce(_known)
	roster_changed.emit()


## Alguien entró o salió del grupo: `name` y si entra (true) o sale (false).
signal player_moved(player_name: String, entered: bool)

var _known: Array = []


## Compara con quién había antes y avisa de las entradas y las salidas (menos la mía).
func _announce(before: Array) -> void:
	var now := roster.keys()
	for id in now:
		if not before.has(id) and int(id) != my_id() and not before.is_empty():
			player_moved.emit(String(roster[id]["name"]), true)
	for id in before:
		if not now.has(id) and int(id) != my_id():
			player_moved.emit(String(_names.get(id, "Alguien")), false)
	_known = now
	_names = {}
	for id in now:
		_names[id] = String(roster[id]["name"])


var _names: Dictionary = {}


## Corta a un par un instante después (para que le llegue antes el motivo).
func _drop_later(id: int) -> void:
	await get_tree().create_timer(0.3).timeout
	if state == State.HOSTING and _api.multiplayer_peer != null and id in _api.get_peers():
		(_api.multiplayer_peer as WebSocketMultiplayerPeer).disconnect_peer(id)


## Lo que se acepta de un jugador: textos recortados y un nivel con sentido. Lo que llega
## por la red puede traer cualquier tipo: nada de esto debe dar error en el anfitrión.
static func _clean(info: Variant) -> Dictionary:
	var d: Dictionary = info if info is Dictionary else {}
	return {
		"name": _text(d.get("name", "?"), 24),
		"class_id": _text(d.get("class_id", ""), 40),
		"level": clampi(_number(d.get("level", 1)), 1, 100),
		"zone": _text(d.get("zone", ""), 40),
		"ping": clampi(_number(d.get("ping", 0)), 0, 9999),   # ida y vuelta hasta el anfitrión, en ms (T263)
	}


static func _text(v: Variant, limit: int) -> String:
	return str(v).strip_edges().left(limit) if (v is String or v is StringName or v is int or v is float) else ""


static func _number(v: Variant) -> int:
	return int(v) if (v is int or v is float) else 0


# --- Invitado ---

## Se une a la partida de `address` (una IP de la red local). El resultado llega por
## `joined` o por `failed`.
func join(address: String, at_port := 0) -> void:
	leave()
	var peer := WebSocketMultiplayerPeer.new()
	if peer.create_client("ws://%s:%d" % [address, at_port if at_port > 0 else port]) != OK:
		_fail("connect")
		return
	_link = {"kind": "lan", "address": address, "port": at_port if at_port > 0 else port}
	_api.multiplayer_peer = peer
	state = State.JOINING
	_join_time = 0.0


func _on_connected() -> void:
	var info := _clean(me)
	info["version"] = version
	_hello.rpc_id(1, info)


@rpc("authority", "call_remote", "reliable")
func _roster(all: Dictionary, p_seed: int) -> void:
	if state == State.JOINED and not all.has(my_id()):
		_begin_reconnect()   # el anfitrión me dio por perdido (T272): vuelvo a entrar
		return
	session_seed = p_seed
	_silence = 0.0
	_own_id = _api.get_unique_id()   # (cuando la conexión se corta ya no se puede preguntar)
	var before := roster.keys()
	roster = {}
	for id in all:
		roster[int(id)] = _clean(all[id])
	_announce(before)
	if state == State.JOINING:
		state = State.JOINED
		joined.emit()
	elif state == State.RECONNECTING:
		# De vuelta (T272): la misma partida si su semilla es la de antes; si no, otro la reabrió.
		state = State.JOINED
		_trying = false
		reconnect_left = 0.0
		if _scan_mine:
			_scan_mine = false
			stop_scan()
		link_restored.emit(session_seed == last_seed)
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String, detail: String) -> void:
	_fail(reason, detail)


func _on_server_gone() -> void:
	if state == State.JOINING:
		_fail("connect")
	elif state == State.RECONNECTING:
		_attempt_failed("")
	elif state == State.JOINED:
		_begin_reconnect()   # T272: antes de darla por perdida, un minuto de reintentos


func _fail(reason: String, detail := "") -> void:
	if state == State.RECONNECTING:
		_attempt_failed(reason)   # un intento de volver que no salió: se sigue probando
		return
	var was := state
	_close()
	if was == State.OFF:
		return
	failed.emit(reason, failure_text(reason, detail, version))


## El texto de por qué no se pudo entrar.
static func failure_text(reason: String, detail: String, my_version: String) -> String:
	match reason:
		"version":
			return MESSAGES["version"] % [GameVersion.short(detail), GameVersion.short(my_version)]
		"full":
			return MESSAGES["full"] % [int(detail), MAX_PLAYERS]
	return String(MESSAGES.get(reason, MESSAGES["connect"]))


# --- Salir ---

## Sale de la sesión (el anfitrión la cierra para todos).
func leave() -> void:
	_link = {}
	if state == State.OFF:
		return
	if state == State.HOSTING and roster.size() > 1:
		# T272: cierro yo, a propósito: que nadie se quede un minuto intentando volver.
		# La conexión se cierra un momento después, para que la despedida llegue a salir.
		_bye.rpc()
		_end_linger()
		_linger = _api.multiplayer_peer
		_linger_left = 0.4
		_linger.poll()
		_api.multiplayer_peer = OfflineMultiplayerPeer.new()
	_close()
	roster_changed.emit()


var _linger: MultiplayerPeer
var _linger_left := 0.0


func _end_linger() -> void:
	if _linger != null:
		_linger.poll()
		_linger.close()
		_linger = null


## El anfitrión cierra la partida a propósito (no es una caída: no hay a dónde volver).
@rpc("authority", "call_remote", "reliable")
func _bye() -> void:
	if state == State.JOINED:
		_link = {}
		_close()
		roster_changed.emit()
		ended.emit("host_left")


func _close() -> void:
	_stop_beacon()
	if _api != null and _api.multiplayer_peer != null and not (_api.multiplayer_peer is OfflineMultiplayerPeer):
		_api.multiplayer_peer.close()
	if _api != null:
		_api.multiplayer_peer = OfflineMultiplayerPeer.new()
	state = State.OFF
	_trying = false
	reconnect_left = 0.0
	host_gone = false
	_guest_silence = {}
	if _scan_mine:
		_scan_mine = false
		stop_scan()
	_relay = null
	room_code = ""
	my_ping = 0
	_ping_told = 0
	session_seed = 0
	roster = {}
	_known = []
	_names = {}


## Las direcciones de este equipo en la red local (para dictarlas si la partida no
## aparece sola en la lista del otro): 192.168.x.x, 10.x.x.x o 172.16-31.x.x.
static func local_addresses() -> Array:
	var out: Array = []
	for a in IP.get_local_addresses():
		if is_lan_address(a) and not out.has(a):
			out.append(a)
	return out


static func is_lan_address(a: String) -> bool:
	var parts := a.split(".")
	if parts.size() != 4 or not a.is_valid_ip_address():
		return false
	var first := int(parts[0])
	var second := int(parts[1])
	return first == 10 or (first == 192 and second == 168) or (first == 172 and second >= 16 and second <= 31)


# --- La red local: anunciarse y buscar ---

func _start_beacon() -> void:
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address(beacon_address, beacon_port)
	_beacon_time = BEACON_EVERY   # el primer anuncio, ya


func _stop_beacon() -> void:
	if _beacon != null:
		_beacon.close()
		_beacon = null


## Lo que anuncia el anfitrión.
func beacon_payload() -> Dictionary:
	return {"game": PROTOCOL, "version": version, "name": String(_clean(me)["name"]), "zone": String(_clean(me)["zone"]),
		"players": roster.size(), "max": MAX_PLAYERS, "port": port}


## Empieza a escuchar las partidas de la red local. False si no se pudo (puerto ocupado).
func scan() -> bool:
	stop_scan()
	_scanner = PacketPeerUDP.new()
	if _scanner.bind(beacon_port) != OK:
		_scanner = null
		return false
	return true


func stop_scan() -> void:
	if _scanner != null:
		_scanner.close()
		_scanner = null
	if not games.is_empty():
		games = {}
		games_changed.emit()


## Las partidas encontradas, la más llena primero: [{name, players, max, zone, version, address, port, same_version}].
func found_games() -> Array:
	var out: Array = []
	for key in games:
		var g: Dictionary = (games[key] as Dictionary).duplicate()
		g["same_version"] = String(g["version"]) == version
		out.append(g)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["name"]) < String(b["name"]))
	return out


## Lee un anuncio recibido. {} si no es de este juego o viene mal.
static func parse_beacon(text: String, address: String) -> Dictionary:
	var data: Variant = JSON.parse_string(text)
	if not (data is Dictionary) or _text(data.get("game", ""), 20) != PROTOCOL:
		return {}
	var p := _number(data.get("port", 0))
	if p < 1024 or p > 65535:
		return {}
	return {"name": _text(data.get("name", "?"), 24), "zone": _text(data.get("zone", ""), 40),
		"version": _text(data.get("version", ""), 16), "players": clampi(_number(data.get("players", 1)), 1, MAX_PLAYERS),
		"max": MAX_PLAYERS, "address": address, "port": p}


func _process__body(delta: float) -> void:
	if _relay != null and state == State.HOSTING and _relay.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_relay_failed("relay")   # se cayó el repetidor (o no se llegó a él)
	if _linger != null:
		_linger.poll()
		_linger_left -= delta
		if _linger_left <= 0.0:
			_end_linger()
	if state == State.JOINED:
		_ping_time += delta
		if _ping_time >= PING_EVERY:
			_ping_time = 0.0
			_ping.rpc_id(1, Time.get_ticks_msec())
		# T272: si el anfitrión no contesta (la wifi se fue sin avisar), a reconectar. Un
		# fotograma largo (cargar una zona) no cuenta como silencio.
		_silence += minf(delta, 0.25)
		if _silence > LINK_TIMEOUT:
			_begin_reconnect()
	elif state == State.HOSTING:
		for id in roster.keys():
			if int(id) == 1:
				continue
			_guest_silence[id] = float(_guest_silence.get(id, 0.0)) + minf(delta, 0.25)
			if float(_guest_silence[id]) > GUEST_TIMEOUT:
				_drop_silent(int(id))
	elif state == State.RECONNECTING:
		_reconnect_tick(delta)
	if state == State.JOINING:
		_join_time += delta
		if _join_time >= JOIN_TIMEOUT:
			_fail("timeout")
	if state == State.HOSTING and _beacon != null:
		_beacon_time += delta
		if _beacon_time >= BEACON_EVERY:
			_beacon_time = 0.0
			_beacon.put_packet(JSON.stringify(beacon_payload()).to_utf8_buffer())
	if _scanner != null:
		var touched := false
		while _scanner.get_available_packet_count() > 0:
			var bytes := _scanner.get_packet()
			var g := parse_beacon(bytes.get_string_from_utf8(), _scanner.get_packet_ip())
			if g.is_empty():
				continue
			var key := "%s:%d" % [g["address"], g["port"]]
			var before: Dictionary = games.get(key, {})
			g["seen"] = 0.0
			touched = touched or before.is_empty() or before.get("players") != g["players"] or before.get("zone") != g["zone"]
			games[key] = g
		for key in games.keys():
			games[key]["seen"] = float(games[key]["seen"]) + delta
			if float(games[key]["seen"]) > GAME_TTL:
				games.erase(key)
				touched = true
		if touched:
			games_changed.emit()

# --- Reconectar (T272) ---
# Invitado: si se corta la conexión (o el anfitrión deja de contestar), la sesión no se da
# por perdida: pasa a RECONNECTING y vuelve a llamar a la misma partida cada pocos segundos
# durante un minuto. Mientras, `active()` es falso y la lista de jugadores está vacía, pero
# quien quiera puede esperar (`reconnecting()`): el mundo se queda donde estaba. Al volver,
# `link_restored(true)` si es la misma partida (misma semilla) o `false` si la reabrió otro.
# Si no vuelve en el minuto, `ended("host_left")`, como antes.
#
# Relevo: si quien se cayó es el anfitrión, uno de los invitados que quedan (`successor`, el mismo para todos)
# puede reabrir la partida (`take_over`): por internet con el mismo código, así que los
# demás, que siguen llamando, entran con él; en la red local, los demás lo encuentran por
# su anuncio.

## Se cortó la conexión y estoy intentando volver.
signal link_lost
## Volví a entrar. `same`: es la misma partida (el mismo anfitrión, que seguía ahí).
signal link_restored(same: bool)

const RECONNECT_TIME := 60.0
const RETRY_EVERY := 3.0
## (Invitado) Segundos sin respuesta del anfitrión para dar la conexión por cortada.
const LINK_TIMEOUT := 10.0
## (Anfitrión) Segundos sin señales de un invitado para quitarlo de la partida.
const GUEST_TIMEOUT := 15.0
const ATTEMPT_TIMEOUT := 12.0

## La sesión de mi cuenta para presentarme otra vez al repetidor: func() -> String (puede esperar).
var token_provider := Callable()
## Lo que queda para dejar de intentarlo (0 si no estoy reconectando).
var reconnect_left := 0.0
## El repetidor dice que la sala ya no existe: el anfitrión se fue de verdad.
var host_gone := false
## Cuánto esperar antes de ofrecer el relevo si no se sabe si el anfitrión se fue.
var offer_after := 15.0
## Cómo era la partida justo antes del corte.
var last_roster: Dictionary = {}
var last_seed := 0
var last_id := 0

var _link: Dictionary = {}   # {kind: "lan", address, port} o {kind: "relay", url, code}
var _trying := false
var _try_time := 0.0
var _retry_in := 0.0
var _silence := 0.0
var _guest_silence: Dictionary = {}
var _scan_mine := false
var _own_id := 0


func reconnecting() -> bool:
	return state == State.RECONNECTING


## Segundos que llevo intentando volver.
func reconnect_elapsed() -> float:
	return RECONNECT_TIME - reconnect_left if state == State.RECONNECTING else 0.0


## (Pruebas) Corta mi conexión como si se hubiera caído la red.
func debug_drop() -> void:
	if state == State.JOINED:
		_begin_reconnect()


func _drop_peer_only() -> void:
	if _api != null and _api.multiplayer_peer != null and not (_api.multiplayer_peer is OfflineMultiplayerPeer):
		_api.multiplayer_peer.close()
	if _api != null:
		_api.multiplayer_peer = OfflineMultiplayerPeer.new()
	_relay = null


func _begin_reconnect() -> void:
	if state != State.JOINED:
		return
	if _link.is_empty():
		_close()
		roster_changed.emit()
		ended.emit("host_left")
		return
	last_roster = roster.duplicate(true)
	last_seed = session_seed
	last_id = _own_id
	_drop_peer_only()
	state = State.RECONNECTING
	roster = {}
	_known = []
	_names = {}
	my_ping = 0
	_ping_told = 0
	_silence = 0.0
	reconnect_left = RECONNECT_TIME
	_retry_in = 0.6
	_trying = false
	host_gone = false
	roster_changed.emit()
	link_lost.emit()


func _reconnect_tick(delta: float) -> void:
	reconnect_left -= delta
	if reconnect_left <= 0.0:
		_close()
		_link = {}
		roster_changed.emit()
		ended.emit("host_left")
		return
	if _trying:
		_try_time += delta
		if _try_time > ATTEMPT_TIMEOUT:
			_attempt_failed("timeout")
	else:
		_retry_in -= delta
		if _retry_in <= 0.0:
			_attempt()


func _attempt_failed(reason: String) -> void:
	if reason == "sala":
		host_gone = true   # la sala ya no existe: no es mi red, es que el anfitrión se fue
	_drop_peer_only()
	_trying = false
	_retry_in = RETRY_EVERY


func _attempt() -> void:
	_trying = true
	_try_time = 0.0
	if String(_link.get("kind", "")) == "relay":
		var token := ""
		if token_provider.is_valid():
			token = String(await token_provider.call())
		if state != State.RECONNECTING or not _trying:
			return
		var peer := RelayPeer.new()
		if peer.open(String(_link["url"]), String(_link["code"]), false, version, token) != OK:
			_attempt_failed("relay_connect")
			return
		room_code = String(_link["code"])
		peer.refused.connect(func(reason: String) -> void: _relay_failed(reason))
		_relay = peer
		_api.multiplayer_peer = peer
		return
	# Red local: si quien releva al anfitrión ya ha abierto partida, a la suya.
	if _scanner == null:
		_scan_mine = scan()
	var heir := successor_name()
	for key in games:
		var g: Dictionary = games[key]
		if heir != "" and String(g["name"]) == heir and String(g["version"]) == version:
			_link["address"] = String(g["address"])
			_link["port"] = int(g["port"])
	var direct := WebSocketMultiplayerPeer.new()
	if direct.create_client("ws://%s:%d" % [String(_link["address"]), int(_link["port"])]) != OK:
		_attempt_failed("connect")
		return
	_api.multiplayer_peer = direct


## (Anfitrión) Un invitado lleva demasiado sin dar señales: fuera de la lista. Si solo era
## un corte, volverá a entrar por su cuenta.
func _drop_silent(id: int) -> void:
	_guest_silence.erase(id)
	if not roster.has(id):
		return
	roster.erase(id)
	var ws := _api.multiplayer_peer as WebSocketMultiplayerPeer
	if ws != null and id in _api.get_peers():
		ws.disconnect_peer(id)
	_send_roster()


## Quién releva al anfitrión que se cayó: de los que quedaban, el de id más bajo (el mismo para todos; 0 si nadie).
func successor() -> int:
	var ids: Array = last_roster.keys().filter(func(id: Variant) -> bool: return int(id) != 1)
	ids.sort()
	return int(ids[0]) if not ids.is_empty() else 0


func successor_name() -> String:
	return String((last_roster.get(successor(), {}) as Dictionary).get("name", ""))


func last_host_name() -> String:
	return String((last_roster.get(1, {}) as Dictionary).get("name", "El anfitrión"))


## ¿Me toca a mí ofrecerme como anfitrión? (Estoy reconectando, soy el relevo y o bien se
## sabe que el anfitrión se fue o ya ha pasado un rato sin poder volver.)
func can_take_over() -> bool:
	return state == State.RECONNECTING and last_id != 0 and successor() == last_id and (host_gone or reconnect_elapsed() >= offer_after)


## Reabro la partida como anfitrión. "" si se pudo empezar; si no, el problema.
func take_over() -> String:
	if state != State.RECONNECTING:
		return "No hay partida que relevar."
	var link := _link.duplicate()
	if String(link.get("kind", "")) == "relay":
		var token := ""
		if token_provider.is_valid():
			token = String(await token_provider.call())
		return host_relay(String(link["url"]), String(link["code"]), token)
	return host()

## «Conexión perdida. Reconectando… 42 s», o que se espera a ver quién sigue como anfitrión.
static func reconnect_text(left: float, gone: bool, host_name: String) -> String:
	if gone:
		return "%s cerró la partida o se cayó. Esperando a quien siga como anfitrión… %d s" % [host_name, ceili(left)]
	return "Conexión perdida. Reconectando… %d s" % ceili(left)


static func takeover_text(host_name: String) -> String:
	return "Se perdió a %s. ¿Sigues tú como anfitrión? El grupo se reúne en tu campamento." % host_name


static func restored_text(same: bool, host_name: String) -> String:
	return ("De vuelta en la partida de %s." if same else "%s sigue ahora como anfitrión: estás en su partida.") % host_name


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(delta)
	Prof.add(&"net_session._process", prof_t)
