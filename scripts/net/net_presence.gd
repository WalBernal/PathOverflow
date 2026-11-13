class_name NetPresence
extends Node
## Dónde está y cómo se ve cada jugador de la sesión (T250). Cuelga de NetSession (usa su
## misma conexión). Cada juego envía lo suyo unas 10 veces por segundo (zona, posición,
## hacia dónde mira y qué está haciendo) y, cuando cambia, su aspecto (apariencia y lo
## que lleva puesto). Lo de los demás se guarda con su hora de llegada y se enseña con
## un pequeño retraso, interpolando entre dos muestras: aunque la red vaya a saltos, el
## compañero camina con suavidad.
##
## Aquí no se dibuja nada (eso es PeerAvatars) ni se decide nada del juego: en el
## campamento no hay enemigos, así que cada uno manda en su propia pantalla.

## Apareció o se fue un compañero, o cambió su aspecto.
signal peers_changed

const SEND_EVERY := 0.1
## Retraso con el que se enseña a los demás (un poco más que el intervalo de envío).
const INTERP_DELAY := 0.16
const SAMPLES := 12
## Estados de animación que se aceptan de otro jugador.
const STATES := ["idle", "walk", "attack", "shoot", "cast", "shout", "leap", "summon", "aura", "channel", "dodge", "hurt", "dead", "type"]
const EQUIP_SLOTS := 12

var session: NetSession
## Compañeros: {id: {zone, look_appearance, look_equipped, color, samples: [{at, pos, facing, state, t, phase, weapon}]}}.
var peers: Dictionary = {}

var _local := {}
var _look_appearance: Dictionary = {}
var _look_equipped: Dictionary = {}
var _look_color := ""
var _send_time := 0.0
var _clock := 0.0


func _ready() -> void:
	session = get_parent() as NetSession
	if session:
		session.roster_changed.connect(_on_roster_changed)


## Lo mío en este fotograma. `pose` = {state, t, phase, weapon} (Player.net_state).
func set_local(zone: String, pos: Vector2, facing: Vector2, pose: Dictionary) -> void:
	_local = {"zone": zone, "pos": pos, "facing": facing, "state": String(pose.get("state", "idle")), "t": float(pose.get("t", 0.0)),
		"phase": float(pose.get("phase", -1.0)), "weapon": String(pose.get("weapon", ""))}


## Dejo de estar en el mundo (vuelvo al menú): los demás dejan de verme en su zona.
func leave_world() -> void:
	if _local.is_empty():
		return
	_local = {}
	if session != null and session.active():
		_state.rpc("", Vector2.ZERO, Vector2.DOWN, "idle", 0.0, -1.0, "")


## Mi aspecto: la apariencia del creador y la base de lo que llevo puesto por ranura.
## Solo viaja cuando cambia.
func set_look(appearance: Dictionary, equipped: Dictionary, class_color: String) -> void:
	if appearance == _look_appearance and equipped == _look_equipped and class_color == _look_color:
		return
	_look_appearance = appearance.duplicate(true)
	_look_equipped = equipped.duplicate(true)
	_look_color = class_color
	_send_look()


func _send_look() -> void:
	if session != null and session.active() and not _look_appearance.is_empty():
		_look.rpc(_look_appearance, _look_equipped, _look_color)


func _on_roster_changed() -> void:
	# Quien acaba de entrar necesita mi aspecto; quien se fue desaparece.
	var touched := false
	for id in peers.keys():
		if not session.roster.has(id):
			peers.erase(id)
			touched = true
	_send_look()
	if touched or not session.active():
		if not session.active():
			peers = {}
		peers_changed.emit()


func _process__body(delta: float) -> void:
	_clock += delta
	if session == null or not session.active() or _local.is_empty():
		return
	_send_time += delta
	if _send_time >= SEND_EVERY:
		_send_time = 0.0
		_state.rpc(_local["zone"], _local["pos"], _local["facing"], _local["state"], _local["t"], _local["phase"], _local["weapon"])


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _state(zone: String, pos: Vector2, facing: Vector2, state: String, t: float, phase: float, weapon: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.roster.has(id) or not pos.is_finite() or not facing.is_finite():
		return
	var p: Dictionary = _peer(id)
	p["zone"] = zone.left(40)
	var samples: Array = p["samples"]
	samples.append({"at": _clock, "pos": pos, "facing": facing if facing.length_squared() > 0.0001 else Vector2.DOWN,
		"state": state if state in STATES else "idle", "t": clampf(t, 0.0, 1.0), "phase": phase if is_finite(phase) else -1.0,
		"weapon": weapon.left(24)})
	while samples.size() > SAMPLES:
		samples.pop_front()


@rpc("any_peer", "call_remote", "reliable")
func _look(appearance: Dictionary, equipped: Dictionary, color: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.roster.has(id):
		return
	var p: Dictionary = _peer(id)
	p["look_appearance"] = CharacterAppearance.sanitize(appearance)
	p["look_equipped"] = clean_equipped(equipped)
	p["color"] = color if color.is_valid_html_color() else "2dd4bf"
	peers_changed.emit()


# --- Gestos, señales e inspeccionar (T252) ---

## Alguien (o yo: `id` = el mío) hizo un gesto.
signal emoted(id: int, index: int)
## Alguien (o yo) puso una señal en el suelo de `zone`.
signal pinged(id: int, zone: String, pos: Vector2, index: int)
## Llegó el equipo del compañero `id` que pedí ver.
signal inspected(id: int, data: Dictionary)

## Lo que enseño si un compañero quiere ver mi equipo: func() -> {equipment, boards}.
var inspect_provider := Callable()

var _rate: Dictionary = {}   # id → horas de sus últimos gestos y señales
const INSPECT_MAX_BYTES := 200_000


## ¿Está silenciado el jugador `id`? (Chat.is_muted, por su nombre.) A mí no me silencio.
func muted(id: int) -> bool:
	if session == null or id == session.my_id():
		return false
	return Chat.is_muted(String((session.roster.get(id, {}) as Dictionary).get("name", "")))


# --- Frases rápidas y chat de texto (T271) ---

## Alguien (o yo) dijo la frase rápida `index` (Chat.PHRASES).
signal said(id: int, index: int)
## Alguien (o yo) escribió en el chat (ya filtrado).
signal chatted(id: int, text: String)

var _chat_rate: Dictionary = {}   # id → horas de sus últimos mensajes


func send_phrase(index: int) -> void:
	if Chat.phrase(index).is_empty() or session == null or not session.active():
		return
	if not Emotes.allow(_rate.get_or_add(session.my_id(), []), _clock):
		return
	said.emit(session.my_id(), index)
	_phrase.rpc(index)


@rpc("any_peer", "call_remote", "reliable")
func _phrase(index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.roster.has(id) or Chat.phrase(index).is_empty() or muted(id):
		return
	if Emotes.allow(_rate.get_or_add(id, []), _clock):
		said.emit(id, index)


## Escribe en el chat. Devuelve "" si salió; si no, por qué no.
func send_chat(text: String) -> String:
	if session == null or not session.active():
		return "No hay partida abierta."
	if not Chat.enabled():
		return "El chat de texto está apagado (Pausa → Diálogos)."
	var clean := Chat.clean(text)
	if clean == "":
		return ""
	if not Chat.allow(_chat_rate.get_or_add(session.my_id(), []), _clock):
		return "Demasiados mensajes seguidos. Respira."
	chatted.emit(session.my_id(), clean)
	_chat.rpc(clean)
	return ""


@rpc("any_peer", "call_remote", "reliable")
func _chat(text: String) -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.roster.has(id) or not Chat.enabled() or muted(id) or text.length() > Chat.MAX_TEXT * 4:
		return
	var clean := Chat.clean(text)
	if clean != "" and Chat.allow(_chat_rate.get_or_add(id, []), _clock):
		chatted.emit(id, clean)


func send_emote(index: int) -> void:
	if Emotes.emote(index).is_empty() or session == null or not session.active():
		return
	if not Emotes.allow(_rate.get_or_add(session.my_id(), []), _clock):
		return
	emoted.emit(session.my_id(), index)
	_emote.rpc(index)


@rpc("any_peer", "call_remote", "reliable")
func _emote(index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.roster.has(id) or Emotes.emote(index).is_empty() or muted(id):
		return
	if Emotes.allow(_rate.get_or_add(id, []), _clock):
		emoted.emit(id, index)


## Pone una señal en el suelo de la zona en la que estoy.
func send_ping(index: int, pos: Vector2) -> void:
	if Emotes.ping(index).is_empty() or session == null or not session.active() or _local.is_empty() or not pos.is_finite():
		return
	if not Emotes.allow(_rate.get_or_add(session.my_id(), []), _clock):
		return
	pinged.emit(session.my_id(), String(_local["zone"]), pos, index)
	_ping.rpc(String(_local["zone"]), pos, index)


@rpc("any_peer", "call_remote", "reliable")
func _ping(zone: String, pos: Vector2, index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.roster.has(id) or Emotes.ping(index).is_empty() or not pos.is_finite() or muted(id):
		return
	if Emotes.allow(_rate.get_or_add(id, []), _clock):
		pinged.emit(id, zone.left(40), pos, index)


## Pide ver el equipo del compañero `id`; la respuesta llega por `inspected`.
func request_inspect(id: int) -> void:
	if session != null and session.active() and session.roster.has(id) and id != session.my_id():
		_inspect_ask.rpc_id(id)


@rpc("any_peer", "call_remote", "reliable")
func _inspect_ask() -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.roster.has(id) or not inspect_provider.is_valid():
		return
	if not Emotes.allow(_rate.get_or_add(-id, []), _clock):   # (su propio contador: no gasta el de los gestos)
		return
	_inspect_reply.rpc_id(id, inspect_provider.call())


@rpc("any_peer", "call_remote", "reliable")
func _inspect_reply(data: Dictionary) -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.roster.has(id):
		return
	if var_to_bytes(data).size() > INSPECT_MAX_BYTES:
		return
	inspected.emit(id, clean_inspect(data))


## Lo que llega al inspeccionar, con la forma esperada: {equipment: {ranura: dict}, boards: [dict]}.
static func clean_inspect(raw: Variant) -> Dictionary:
	var out := {"equipment": {}, "boards": []}
	if not (raw is Dictionary):
		return out
	var eq: Variant = raw.get("equipment", {})
	if eq is Dictionary:
		for slot in eq:
			if (slot is String or slot is StringName) and eq[slot] is Dictionary and out["equipment"].size() < 16:
				out["equipment"][String(slot).left(24)] = eq[slot]
	var boards: Variant = raw.get("boards", [])
	if boards is Array:
		for b in boards:
			if out["boards"].size() < 8:
				out["boards"].append(b if b is Dictionary else null)
	return out


## Lo que lleva puesto otro jugador, saneado: pocas ranuras, textos cortos.
static func clean_equipped(raw: Variant) -> Dictionary:
	var out := {}
	if raw is Dictionary:
		for slot in raw:
			if out.size() >= EQUIP_SLOTS:
				break
			if (slot is String or slot is StringName) and (raw[slot] is String or raw[slot] is StringName):
				out[String(slot).left(24)] = String(raw[slot]).left(48)
	return out


func _peer(id: int) -> Dictionary:
	if not peers.has(id):
		peers[id] = {"zone": "", "look_appearance": {}, "look_equipped": {}, "color": "2dd4bf", "samples": []}
		peers_changed.emit()
	return peers[id]


## Los compañeros que están en `zone` (y de los que ya se sabe algo).
func in_zone(zone: String) -> Array:
	var out: Array = []
	for id in peers:
		if String(peers[id]["zone"]) == zone and not (peers[id]["samples"] as Array).is_empty():
			out.append(id)
	out.sort()
	return out


## Cómo está ahora el compañero `id`, interpolado: {pos, facing, state, t, phase, weapon}.
func sample(id: int) -> Dictionary:
	return interpolate(peers[id]["samples"], _clock - INTERP_DELAY) if peers.has(id) else {}


## El punto de `samples` (ordenadas por `at`) que corresponde al instante `when`: entre
## dos muestras se interpola la posición; antes de la primera o después de la última, esa.
static func interpolate(samples: Array, when: float) -> Dictionary:
	if samples.is_empty():
		return {}
	if when <= float(samples[0]["at"]):
		return (samples[0] as Dictionary).duplicate()
	for i in range(samples.size() - 1):
		var a: Dictionary = samples[i]
		var b: Dictionary = samples[i + 1]
		if when <= float(b["at"]):
			var span := float(b["at"]) - float(a["at"])
			var k := clampf((when - float(a["at"])) / span, 0.0, 1.0) if span > 0.0 else 1.0
			var out := a.duplicate()
			out["pos"] = (a["pos"] as Vector2).lerp(b["pos"], k)
			out["phase"] = lerpf(float(a["phase"]), float(b["phase"]), k) if float(a["phase"]) >= 0.0 and float(b["phase"]) >= float(a["phase"]) else float(b["phase"])
			if k > 0.5:
				out["facing"] = b["facing"]
				out["state"] = b["state"]
				out["t"] = b["t"]
				out["weapon"] = b["weapon"]
			return out
	return (samples[-1] as Dictionary).duplicate()


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(delta)
	Prof.add(&"net_presence._process", prof_t)
