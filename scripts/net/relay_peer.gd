class_name RelayPeer
extends MultiplayerPeerExtension
## La conexión de una partida a través del repetidor (T262, `tools/repetidor/servidor.js`):
## en vez de que el anfitrión escuche y los invitados se conecten a él, todos se conectan
## al repetidor por WebSocket y él reenvía los paquetes dentro de la sala. Para el resto del
## juego (NetSession y sus RPC) es un `MultiplayerPeer` más: el anfitrión es el 1 y cada
## invitado tiene su id.
##
## Cada paquete viaja con 4 bytes delante: el destino al enviar (0 = todos), el remitente
## al recibir. Todo va por WebSocket (TCP): fiable y en orden.

## El repetidor no deja entrar: "sala" (no existe), "llena", "version", "ocupada".
signal refused(reason: String)

const CONNECT_TIMEOUT := 12.0
const ALIVE_EVERY := 3.0

var _alive := 0.0

var _ws := WebSocketPeer.new()
var _id := 0
var _hosting := false
var _status := MultiplayerPeer.CONNECTION_DISCONNECTED
var _incoming: Array = []   # [{from, data}]
var _target := 0
var _mode := MultiplayerPeer.TRANSFER_MODE_RELIABLE
var _channel := 0
var _refuse_new := false
var _waited := 0.0
var _last_poll := 0
## La sesión de la cuenta con la que me presento al repetidor (no se guarda en ningún sitio).
var _token := ""
var _greeted := false
## Para medir: bytes enviados y recibidos por aquí.
var bytes_out := 0
var bytes_in := 0


## Abre (anfitrión) o busca (invitado) la sala `code` en el repetidor `url`
## (ws://… o wss://…). Devuelve un Error.
func open(url: String, code: String, hosting: bool, version: String, token := "") -> Error:
	_hosting = hosting
	_token = token
	_greeted = false
	_id = 0
	_incoming.clear()
	_waited = 0.0
	_last_poll = Time.get_ticks_msec()
	_ws = WebSocketPeer.new()
	_ws.inbound_buffer_size = 1 << 20
	_ws.outbound_buffer_size = 1 << 20
	var full := "%s/?sala=%s&rol=%s&v=%s" % [url.trim_suffix("/"), code.uri_encode(), "anfitrion" if hosting else "invitado", version.uri_encode()]
	var err := _ws.connect_to_url(full)
	_status = MultiplayerPeer.CONNECTION_CONNECTING if err == OK else MultiplayerPeer.CONNECTION_DISCONNECTED
	return err


func _poll() -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	var now := Time.get_ticks_msec()
	var delta := (now - _last_poll) / 1000.0
	_last_poll = now
	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_CLOSED:
		_drop()
		return
	if _status == MultiplayerPeer.CONNECTION_CONNECTING:
		_waited += delta
		if _waited > CONNECT_TIMEOUT:
			_ws.close()
			_drop()
			return
	if state != WebSocketPeer.STATE_OPEN:
		return
	if not _greeted:
		_greeted = true
		_ws.send_text(JSON.stringify({"token": _token}))   # lo primero: quién soy
		_token = ""
	# T272: una señal de vida cada pocos segundos, para que el repetidor sepa distinguir a
	# quien sigue ahí (aunque esté solo y callado) de una conexión que se quedó colgada.
	if _status == MultiplayerPeer.CONNECTION_CONNECTED:
		_alive += delta
		if _alive >= ALIVE_EVERY:
			_alive = 0.0
			_ws.send_text('{"t":"vivo"}')
	while _ws.get_available_packet_count() > 0:
		var packet := _ws.get_packet()
		if _ws.was_string_packet():
			_control(packet.get_string_from_utf8())
		elif packet.size() >= 4 and _id != 0:
			bytes_in += packet.size()
			_incoming.append({"from": packet.decode_s32(0), "data": packet.slice(4)})


## Los avisos del repetidor (texto JSON): quién soy, quién entra y quién sale.
func _control(text: String) -> void:
	var msg: Variant = JSON.parse_string(text)
	if not (msg is Dictionary):
		return
	match String(msg.get("t", "")):
		"hola":
			_id = int(msg.get("id", 0))
			_status = MultiplayerPeer.CONNECTION_CONNECTED
			for other in msg.get("peers", []):
				peer_connected.emit(int(other))
		"entra":
			if not _refuse_new:
				peer_connected.emit(int(msg.get("id", 0)))
		"sale":
			peer_disconnected.emit(int(msg.get("id", 0)))
		"no":
			refused.emit(String(msg.get("motivo", "")))
			_ws.close()
			_drop()
		"fin":
			_ws.close()
			_drop()


func _drop() -> void:
	if _status == MultiplayerPeer.CONNECTION_DISCONNECTED:
		return
	var was_in := _status == MultiplayerPeer.CONNECTION_CONNECTED
	_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	if was_in and not _hosting:
		peer_disconnected.emit(1)   # (SceneMultiplayer lo traduce a «el servidor se fue»)


func _close() -> void:
	if _status != MultiplayerPeer.CONNECTION_DISCONNECTED:
		_ws.close()
		_status = MultiplayerPeer.CONNECTION_DISCONNECTED
	_incoming.clear()


func _disconnect_peer(_peer: int, _force: bool) -> void:
	pass   # (el repetidor no echa a nadie por encargo: quien no pasa el saludo se va solo)


func _get_available_packet_count() -> int:
	return _incoming.size()


func _get_packet_script() -> PackedByteArray:
	return _incoming.pop_front()["data"] if not _incoming.is_empty() else PackedByteArray()


func _get_packet_peer() -> int:
	return int(_incoming[0]["from"]) if not _incoming.is_empty() else 0


func _get_packet_mode() -> MultiplayerPeer.TransferMode:
	return MultiplayerPeer.TRANSFER_MODE_RELIABLE


func _get_packet_channel() -> int:
	return 0


func _put_packet_script(buffer: PackedByteArray) -> Error:
	if _status != MultiplayerPeer.CONNECTION_CONNECTED:
		return ERR_UNCONFIGURED
	var out := PackedByteArray()
	out.resize(4)
	out.encode_s32(0, maxi(_target, 0))   # (los destinos negativos de Godot, «todos menos uno», no se usan aquí)
	out.append_array(buffer)
	bytes_out += out.size()
	return _ws.send(out, WebSocketPeer.WRITE_MODE_BINARY)


func _set_target_peer(peer: int) -> void:
	_target = peer


func _get_unique_id() -> int:
	return _id


func _is_server() -> bool:
	return _hosting


func _is_server_relay_supported() -> bool:
	return false   # cada uno conoce a todos por el repetidor: el anfitrión no hace de intermediario


func _get_connection_status() -> MultiplayerPeer.ConnectionStatus:
	return _status


func _get_max_packet_size() -> int:
	return 400_000


func _set_transfer_mode(mode: MultiplayerPeer.TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> MultiplayerPeer.TransferMode:
	return _mode


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_refuse_new_connections(enable: bool) -> void:
	_refuse_new = enable


func _is_refusing_new_connections() -> bool:
	return _refuse_new
