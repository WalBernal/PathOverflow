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

enum State { OFF, HOSTING, JOINING, JOINED }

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
	_api.connection_failed.connect(func() -> void: _fail("connect"))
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
		_pong.rpc_id(_api.get_remote_sender_id(), stamp)


@rpc("authority", "call_remote", "unreliable_ordered")
func _pong(stamp: int) -> void:
	var ms := clampi(Time.get_ticks_msec() - stamp, 0, 9999)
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
	_api.multiplayer_peer = peer
	state = State.JOINING
	_join_time = 0.0


func _on_connected() -> void:
	var info := _clean(me)
	info["version"] = version
	_hello.rpc_id(1, info)


@rpc("authority", "call_remote", "reliable")
func _roster(all: Dictionary, p_seed: int) -> void:
	session_seed = p_seed
	var before := roster.keys()
	roster = {}
	for id in all:
		roster[int(id)] = _clean(all[id])
	_announce(before)
	if state == State.JOINING:
		state = State.JOINED
		joined.emit()
	roster_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String, detail: String) -> void:
	_fail(reason, detail)


func _on_server_gone() -> void:
	if state == State.JOINING:
		_fail("connect")
	elif state == State.JOINED:
		_close()
		roster_changed.emit()   # (la lista queda vacía: quien la enseña o depende de ella se entera, T260)
		ended.emit("host_left")


func _fail(reason: String, detail := "") -> void:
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
	if state == State.OFF:
		return
	_close()
	roster_changed.emit()


func _close() -> void:
	_stop_beacon()
	if _api != null and _api.multiplayer_peer != null and not (_api.multiplayer_peer is OfflineMultiplayerPeer):
		_api.multiplayer_peer.close()
	if _api != null:
		_api.multiplayer_peer = OfflineMultiplayerPeer.new()
	state = State.OFF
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


func _process(delta: float) -> void:
	if _relay != null and state == State.HOSTING and _relay.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_relay_failed("relay")   # se cayó el repetidor (o no se llegó a él)
	if state == State.JOINED:
		_ping_time += delta
		if _ping_time >= PING_EVERY:
			_ping_time = 0.0
			_ping.rpc_id(1, Time.get_ticks_msec())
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
