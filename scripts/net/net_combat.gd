class_name NetCombat
extends Node
## El combate por la red (T258). Cuelga de NetSession, como NetPresence. Manda el anfitrión:
## su EnemyManager simula y este nodo cuenta lo que pasa a los invitados que están en su
## zona, que lo enseñan en un EnemyManager «espejo» (no simula, solo dibuja).
##
## Lo que viaja, del anfitrión a cada invitado:
## - `_spawned` (fiable): lo que hace falta para dibujar a un enemigo, una vez por enemigo.
## - `_snap` (10 por segundo): dónde está cada uno, su vida y qué hace, en 10 u 11 bytes por
##   enemigo; los que están lejos de todos los jugadores, uno de cada tres envíos. Con
##   ellos, los proyectiles enemigos, los avisos en el suelo, los charcos y la vida de los
##   jugadores.
## - `_died` (fiable): murió, y de qué (para su muerte con estilo). `_gone`: se fue sin morir.
## Cada instantánea es el estado entero de lo que nombra: si una se pierde o llega tarde,
## la siguiente lo arregla. El espejo va hacia donde dice la última con suavidad.

## El anfitrión abrió (o cerró: "") el combate de la zona `key`.
signal combat_changed(key: String)
## Llegó la vida de los jugadores: {id de sesión: {life, max_life, alive, mana (0..1),
## revive (0..1: cuánto falta para que lo reanimen)}}.
signal players_updated
## (Anfitrión) Un invitado entró en mi combate con este personaje / se fue.
signal attendee_joined(id: int, character: Dictionary)
signal attendee_left(id: int)
## (Anfitrión) Un invitado lanza una habilidad (index -1: suelta la que mantenía) / usa una poción.
signal cast_requested(id: int, index: int, target: Vector2, hold: bool)
signal flask_requested(id: int, index: int)
## (Invitado) El anfitrión me da mi parte de una baja: experiencia y mi botín.
signal reward_received(experience: int, drops: Array)
## (Anfitrión) Un invitado dice si está listo en la sala de espera (T260).
signal ready_changed(id: int, on: bool)
## (Invitado) Cómo va el banco de oleadas: {waiting, ready: {id: bool}, countdown, wave, left, clock}.
signal lobby_received(state: Dictionary)
## (Invitado) El informe de equipo al acabar: líneas [texto, tipo] de CoopReport.
signal report_received(lines: Array)
## (Invitado) Quiénes pelean en este combate y con qué personaje: [{id, character}] (T259b).
signal party_received(list: Array)
## (Invitado) Otro jugador del combate lanzó una habilidad: se enseña en su copia de aquí.
signal cast_seen(player_id: int, index: int, target: Vector2, hold: bool)
const MAX_PARTY_BYTES := 1_600_000

const MAX_CHARACTER_BYTES := 400_000
const MAX_REWARD_BYTES := 60_000
## Habilidades por segundo que se aceptan de un invitado.
const CAST_RATE := 30

const SNAP_EVERY := 0.1
## Más lejos que esto de todos los jugadores, un enemigo viaja uno de cada FAR_EVERY envíos.
const FAR := 1500.0
const FAR_EVERY := 3
## Cada cuántas instantáneas va una completa (las demás solo llevan lo que cambió).
const KEY_EVERY := 10
const MAX_SNAP_BYTES := 96_000
const MAX_INFO_BYTES := 400_000
const MAX_ENEMIES := 1200
const MAX_PROJECTILES := 400
const MAX_MARKS := 80
const HAZARD_KINDS := ["", "beam", "safe_zones", "break"]

var session: NetSession

# --- Anfitrión ---
## El gestor de verdad (null: no hay combate abierto).
var source: EnemyManager
var zone_key := ""
## Invitados que están en mi zona y ya tienen la lista de enemigos: {id de sesión: true}.
var attendees := {}
## Lo que un invitado necesita para montar la misma zona: {from, level, seed}.
var zone_info: Dictionary = {}
## Quién es cada jugador para la red: func() -> [{id, life, max_life, alive}].
var players_provider := Callable()
var _cast_times := {}
var _known := {}
var _memo := {}
var _snap_time := 0.0
var _seq := 0
## «Mala red» de pruebas: segundos de retraso y fracción de instantáneas que se pierden.
var debug_delay := 0.0
var debug_loss := 0.0
var _outbox: Array = []
var _clock := 0.0
## Para medir: bytes e instantáneas enviadas a cada invitado desde `reset_stats`.
var bytes_sent := 0
var snaps_sent := 0
var _stats_since := 0.0

# --- Invitado ---
## El gestor espejo donde enseño lo del anfitrión (null: no estoy en su combate).
var mirror: EnemyManager
## La zona de combate que tiene abierta el anfitrión ("" si ninguna).
var open_key := ""
## La zona del combate abierto, para montarla igual: {from, level, seed}.
var open_info: Dictionary = {}
var player_states := {}
var snaps_received := 0
var _last_seq := -1
var _pending := {}   # ids de una instantánea que aún no sé dibujar (falta su `_spawned`)


func _ready() -> void:
	session = get_parent() as NetSession
	if session:
		session.roster_changed.connect(_on_roster_changed)


func _on_roster_changed() -> void:
	for id in attendees.keys():
		if not session.roster.has(id):
			attendees.erase(id)
			attendee_left.emit(id)
	if session.is_host() and source != null:
		_open.rpc(zone_key, zone_info)   # quien acaba de entrar se entera de que hay combate abierto
	if session.reconnecting():
		# T272: se cortó, pero estoy intentando volver: conservo el espejo (mi zona se queda
		# como estaba) y olvido qué combate había, para que al volver el anfitrión me lo diga otra vez.
		open_key = ""
		player_states = {}
		return
	if not session.active():
		host_end()
		leave()
		open_key = ""


# --- Anfitrión ---

## Abro el combate de mi zona: los invitados pueden asistir.
func host_begin(enemies: EnemyManager, key: String, info: Dictionary = {}) -> void:
	_host_close()   # (sin avisar del cierre: lo que sigue ya dice cuál es el combate nuevo)
	source = enemies
	zone_key = key
	zone_info = info
	_known.clear()
	_memo.clear()
	attendees.clear()
	_seq = 0
	source.enemy_killed.connect(_on_enemy_killed)
	if session != null and session.is_host():
		_open.rpc(key, zone_info)


## Cierro el combate. `to`: la zona a la que me voy (T266), para que quien venía conmigo
## sepa a dónde va el grupo.
func host_end(to := "") -> void:
	if _host_close() and session != null and session.is_host():
		_open.rpc("", {"to": to})


func _host_close() -> bool:
	if source == null:
		return false
	if is_instance_valid(source) and source.enemy_killed.is_connected(_on_enemy_killed):
		source.enemy_killed.disconnect(_on_enemy_killed)
	source = null
	zone_key = ""
	zone_info = {}
	var were := attendees.keys()
	attendees.clear()
	_known.clear()
	_outbox.clear()
	_zone_hash = 0
	for id in were:
		attendee_left.emit(id)
	return true


# --- El estado de la zona: sus sucesos y mecánicas (T266) ---

## (Invitado) Llegó cómo están los sucesos de la zona del anfitrión.
signal zone_state_received(state: Dictionary)
## (Anfitrión) El invitado `id` quiere usar el suceso `index` (abrir la caché, la consola…).
signal event_use_requested(id: int, index: int)
const MAX_ZONE_STATE_BYTES := 120_000
const MAX_EVENTS := 12
var _zone_hash := 0


## (Anfitrión) Cómo está la zona; solo viaja si cambió (o con `force`, para quien acaba de entrar).
func send_zone_state(state: Dictionary, force := false) -> void:
	if source == null or attendees.is_empty() or session == null or not session.is_host():
		return
	var h := hash(state)
	if h == _zone_hash and not force:
		return
	_zone_hash = h
	var packed := var_to_bytes(state).compress(FileAccess.COMPRESSION_DEFLATE)
	if packed.size() > MAX_ZONE_STATE_BYTES:
		return
	bytes_sent += packed.size() * attendees.size()
	for peer in attendees:
		_zone_state.rpc_id(peer, packed)


@rpc("authority", "call_remote", "reliable")
func _zone_state(packed: PackedByteArray) -> void:
	if mirror == null or packed.size() > MAX_ZONE_STATE_BYTES:
		return
	var raw := packed.decompress_dynamic(MAX_ZONE_STATE_BYTES * 20, FileAccess.COMPRESSION_DEFLATE)
	var state: Variant = bytes_to_var(raw) if not raw.is_empty() else null
	if not (state is Dictionary) or not (state.get("events") is Array):
		return
	var events: Array = []
	for e in (state["events"] as Array).slice(0, MAX_EVENTS):
		# Lo justo para que dibujarlo no falle: un tipo conocido, un sitio y un estado.
		if e is Dictionary and e.get("kind") is String and ZoneEvents.KINDS.has(e["kind"]) and e.get("pos") is Vector2 \
				and (e["pos"] as Vector2).is_finite() and e.get("state") is String and e["state"] in ["ready", "active", "done"]:
			events.append(e)
	var out := {"events": events}
	# T268: la barra del jefe (sus fases) y lo que está cargando, para dibujarlo igual.
	var boss: Variant = state.get("boss")
	if boss is Dictionary and (boss.get("id") is int) and boss.get("list") is Array:
		var list: Array = []
		for ph in (boss["list"] as Array).slice(0, 8):
			if ph is Dictionary:
				list.append({"at": _num(ph.get("at"), 0.0, 0.0, 1.0), "name": String(ph["name"]).left(60) if ph.get("name") is String else ""})
		out["boss"] = {"id": int(boss["id"]), "next": int(_num(boss.get("next"), 0.0, 0.0, 8.0)), "list": list, "shield": _num(boss.get("shield"), 0.0, 0.0, 60.0)}
	var casting: Variant = state.get("casting")
	if casting is Dictionary:
		var casts := {}
		for id in casting:
			var c: Variant = casting[id]
			if not (id is int) or not (c is Dictionary) or casts.size() >= 4:
				continue
			var def: Dictionary = c["def"] if c.get("def") is Dictionary else {}
			var text := func(k: String, fallback: String) -> String: return String(def[k]).left(60) if def.get(k) is String else fallback
			casts[id] = {"def": {"name": text.call("name", ""), "color": text.call("color", "ff8c2a") if Color.html_is_valid(text.call("color", "ff8c2a")) else "ff8c2a",
				"kind": text.call("kind", ""), "count": int(_num(def.get("count"), 12.0, 1.0, 64.0))},
				"time": _num(c.get("time"), 0.0, 0.0, 30.0), "total": _num(c.get("total"), 1.0, 0.05, 30.0),
				"target": c["target"] if c.get("target") is Vector2 and (c["target"] as Vector2).is_finite() else Vector2.ZERO, "offset": _num(c.get("offset"), 0.0, -100.0, 100.0)}
		out["casting"] = casts
	zone_state_received.emit(out)


# --- Jefes para un grupo (T268) ---

## (Invitado) Algo del jefe: {t: "phase", name, text, color, index} | {t: "say", type, moment}
## | {t: "intro", id} | {t: "group", kind, targets: [ids de sesión], total} | {t: "burst", kind}
## | {t: "group_off"} | {t: "reset"}.
signal boss_event_received(event: Dictionary)


func send_boss(event: Dictionary) -> void:
	if source != null and session != null and session.is_host():
		for peer in attendees:
			_boss.rpc_id(peer, event)


@rpc("authority", "call_remote", "reliable")
func _boss(event: Dictionary) -> void:
	if mirror == null:
		return
	var text := func(k: String, n: int) -> String: return String(event[k]).left(n) if event.get(k) is String else ""
	match event.get("t"):
		"phase":
			var color: String = text.call("color", 12)
			boss_event_received.emit({"t": "phase", "name": text.call("name", 80), "text": text.call("text", 240),
				"color": color if Color.html_is_valid(color) else "ff8c2a", "index": int(_num(event.get("index"), 1.0, 0.0, 12.0))})
		"say":
			boss_event_received.emit({"t": "say", "type": text.call("type", 60), "moment": text.call("moment", 40)})
		"intro":
			boss_event_received.emit({"t": "intro", "id": int(_num(event.get("id"), 0.0, 0.0, 2147483647.0))})
		"group":
			var targets: Array = []
			if event.get("targets") is Array:
				for id in (event["targets"] as Array).slice(0, NetSession.MAX_PLAYERS):
					if id is int:
						targets.append(id)
			if text.call("kind", 12) in [BossGroup.SPREAD, BossGroup.STACK] and not targets.is_empty():
				boss_event_received.emit({"t": "group", "kind": text.call("kind", 12), "targets": targets, "total": _num(event.get("total"), BossGroup.WARN, 0.3, 10.0)})
		"burst", "group_off", "reset":
			boss_event_received.emit({"t": String(event["t"]), "kind": text.call("kind", 12)})


# --- La historia en grupo: misiones y escenas (T267) ---

## (Invitado) Algo de la historia del anfitrión que puede valerme: {t: "kill", zone, rarity,
## type} o {t: "flag", flag}.
signal story_received(event: Dictionary)
## (Invitado) El anfitrión empieza la escena `id`; `quest` y `step`: por dónde va su historia.
signal scene_started(id: String, quest: String, step: int)
## (Invitado) La escena del anfitrión terminó (o se saltó).
signal scene_ended
## Cuántos han votado saltar la escena, de cuántos.
signal scene_votes_changed(votes: int, total: int)
## (Anfitrión) El invitado `id` está viendo la escena (o dejó de verla) / vota saltarla.
signal scene_watch_changed(id: int, watching: bool)
signal scene_vote_received(id: int)


func send_story(event: Dictionary) -> void:
	if source != null and session != null and session.is_host():
		for peer in attendees:
			_story.rpc_id(peer, event)


@rpc("authority", "call_remote", "reliable")
func _story(event: Dictionary) -> void:
	if mirror == null:
		return
	match event.get("t"):
		"kill":
			if event.get("zone") is String and event.get("type") is String:
				story_received.emit({"t": "kill", "zone": String(event["zone"]).left(60), "type": String(event["type"]).left(60), "rarity": int(_num(event.get("rarity"), 0.0, 0.0, 3.0))})
		"flag":
			if event.get("flag") is String and String(event["flag"]).length() <= 80:
				story_received.emit({"t": "flag", "flag": String(event["flag"])})


func send_scene(id: String, quest: String, step: int) -> void:
	if source != null and session != null and session.is_host():
		for peer in attendees:
			_scene.rpc_id(peer, id, quest, step)


@rpc("authority", "call_remote", "reliable")
func _scene(id: String, quest: String, step: int) -> void:
	if mirror != null:
		scene_started.emit(id.left(60), quest.left(60), clampi(step, 0, 200))


func send_scene_end() -> void:
	if source != null and session != null and session.is_host():
		for peer in attendees:
			_scene_end.rpc_id(peer)


@rpc("authority", "call_remote", "reliable")
func _scene_end() -> void:
	if mirror != null:
		scene_ended.emit()


func send_scene_votes(votes: int, total: int) -> void:
	if source != null and session != null and session.is_host():
		for peer in attendees:
			_scene_votes.rpc_id(peer, votes, total)


@rpc("authority", "call_remote", "reliable")
func _scene_votes(votes: int, total: int) -> void:
	if mirror != null:
		scene_votes_changed.emit(clampi(votes, 0, NetSession.MAX_PLAYERS), clampi(total, 1, NetSession.MAX_PLAYERS))


## (Invitado) Estoy viendo la escena del anfitrión (o ya no).
func send_scene_watch(watching: bool) -> void:
	if mirror != null and session != null and session.state == NetSession.State.JOINED:
		_scene_watch.rpc_id(1, watching)


@rpc("any_peer", "call_remote", "reliable")
func _scene_watch(watching: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if attendees.has(id):
		scene_watch_changed.emit(id, watching)


## (Invitado) Voto saltar la escena.
func send_scene_vote() -> void:
	if mirror != null and session != null and session.state == NetSession.State.JOINED:
		_scene_vote.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _scene_vote() -> void:
	var id := multiplayer.get_remote_sender_id()
	if attendees.has(id):
		scene_vote_received.emit(id)


func send_use_event(index: int) -> void:
	if mirror != null and session != null and session.state == NetSession.State.JOINED:
		_use_event.rpc_id(1, index)


@rpc("any_peer", "call_remote", "reliable")
func _use_event(index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if attendees.has(id) and index >= 0 and index < MAX_EVENTS:
		event_use_requested.emit(id, index)


func reset_stats() -> void:
	bytes_sent = 0
	snaps_sent = 0
	_stats_since = _clock


## Bytes por segundo que se envían a cada invitado (media desde `reset_stats`).
func bytes_per_second() -> float:
	var seconds := _clock - _stats_since
	return float(bytes_sent) / maxf(1.0, float(attendees.size())) / seconds if seconds > 0.2 else 0.0


func _on_enemy_killed(_rarity: int, _xp: int, _pos: Vector2, _type_id: String) -> void:
	var id := source.last_killed_id
	if id == 0 or not _known.has(id):
		return
	_known.erase(id)
	_memo.erase(id)
	for peer in attendees:
		_died.rpc_id(peer, id, source.last_kill_kind)


func _physics_process__body(delta: float) -> void:
	_clock += delta
	_flush_outbox()
	if source == null or not is_instance_valid(source) or session == null or not session.is_host():
		return
	if attendees.is_empty():
		return
	# Los nuevos y los que se fueron sin morir, por el canal fiable.
	var fresh: Array = []
	var here := {}
	for i in source.ids.size():
		here[source.ids[i]] = true
		if not _known.has(source.ids[i]):
			_known[source.ids[i]] = true
			fresh.append(source.mirror_info(i))
	if not fresh.is_empty():
		var info := var_to_bytes(fresh).compress(FileAccess.COMPRESSION_DEFLATE)
		for peer in attendees:
			_spawned.rpc_id(peer, info)
	var gone := PackedInt32Array()
	for id in _known.keys():
		if not here.has(id):
			_known.erase(id)
			_memo.erase(id)
			gone.append(id)
	if not gone.is_empty():
		for peer in attendees:
			_gone.rpc_id(peer, gone)
	_snap_time += delta
	if _snap_time >= SNAP_EVERY:
		_snap_time = 0.0
		_seq = (_seq + 1) & 0xffff
		var bytes := encode_snapshot(source, _seq, players_provider.call() if players_provider.is_valid() else [], _memo)
		for peer in attendees:
			snaps_sent += 1
			if debug_loss > 0.0 and Sim.fx.randf() < debug_loss:
				continue
			bytes_sent += bytes.size()
			if debug_delay > 0.0:
				_outbox.append({"at": _clock + debug_delay, "peer": peer, "bytes": bytes})
			else:
				_snap.rpc_id(peer, bytes)


func _flush_outbox() -> void:
	while not _outbox.is_empty() and float(_outbox[0]["at"]) <= _clock:
		var out: Dictionary = _outbox.pop_front()
		if attendees.has(out["peer"]):
			_snap.rpc_id(out["peer"], out["bytes"])


## Un invitado está en mi zona y quiere ver el combate: le mando todos los enemigos.
@rpc("any_peer", "call_remote", "reliable")
func _attend(key: String, packed_character: PackedByteArray) -> void:
	var id := multiplayer.get_remote_sender_id()
	if session == null or not session.is_host() or source == null or key != zone_key or not session.roster.has(id):
		return
	var was_here := attendees.has(id)
	attendees[id] = true
	if not was_here:
		var character: Variant = null
		if not packed_character.is_empty() and packed_character.size() <= MAX_CHARACTER_BYTES:
			var raw := packed_character.decompress_dynamic(MAX_CHARACTER_BYTES * 10, FileAccess.COMPRESSION_DEFLATE)
			character = bytes_to_var(raw) if not raw.is_empty() else null
		attendee_joined.emit(id, character if character is Dictionary else {})
	var all: Array = []
	for i in source.ids.size():
		_known[source.ids[i]] = true
		all.append(source.mirror_info(i))
	_spawned.rpc_id(id, var_to_bytes(all).compress(FileAccess.COMPRESSION_DEFLATE))


@rpc("any_peer", "call_remote", "reliable")
func _unattend() -> void:
	var id := multiplayer.get_remote_sender_id()
	if attendees.erase(id):
		attendee_left.emit(id)


## (Invitado → anfitrión) Lanzo la habilidad `index` hacia `target`.
@rpc("any_peer", "call_remote", "reliable")
func _cast(index: int, target: Vector2, hold: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if not attendees.has(id) or not target.is_finite() or index < -1 or index >= SkillController.ACTIONS.size():
		return
	var times: Array = _cast_times.get_or_add(id, [])
	while not times.is_empty() and _clock - float(times[0]) > 1.0:
		times.pop_front()
	if times.size() >= CAST_RATE:
		return
	times.append(_clock)
	cast_requested.emit(id, index, target, hold)


@rpc("any_peer", "call_remote", "reliable")
func _flask(index: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if attendees.has(id) and index >= 0 and index < Inventory.FLASK_SLOTS:
		flask_requested.emit(id, index)


## (Anfitrión) El estado del banco de oleadas, a todos los invitados (T260).
func send_lobby(state: Dictionary) -> void:
	for peer in attendees:
		_lobby.rpc_id(peer, state)


func send_report(lines: Array) -> void:
	for peer in attendees:
		_report.rpc_id(peer, lines)


## (Invitado) Estoy listo (o ya no).
func send_ready(on: bool) -> void:
	if mirror != null and session != null and session.state == NetSession.State.JOINED:
		_ready_flag.rpc_id(1, on)


@rpc("any_peer", "call_remote", "reliable")
func _ready_flag(on: bool) -> void:
	var id := multiplayer.get_remote_sender_id()
	if attendees.has(id):
		ready_changed.emit(id, on)


@rpc("authority", "call_remote", "reliable")
func _lobby(state: Dictionary) -> void:
	if mirror == null:
		return
	var ready := {}
	if state.get("ready") is Dictionary:
		for id in state["ready"]:
			if (id is int or id is float) and ready.size() < NetSession.MAX_PLAYERS:
				ready[int(id)] = state["ready"][id] == true
	lobby_received.emit({"waiting": state.get("waiting") == true, "ready": ready, "countdown": _num(state.get("countdown"), -1.0, -1.0, 60.0),
		"wave": int(_num(state.get("wave"), 0.0, 0.0, 100000.0)), "left": int(_num(state.get("left"), 0.0, 0.0, 100000.0)),
		"clock": _num(state.get("clock"), 0.0, 0.0, 1.0e7), "next_in": _num(state.get("next_in"), 0.0, 0.0, 600.0)})


@rpc("authority", "call_remote", "reliable")
func _report(lines: Array) -> void:
	if mirror != null:
		report_received.emit(CoopReport.clean(lines))


## (Anfitrión) Los personajes de todos los que pelean, a todos los invitados (T259b).
func send_party(list: Array) -> void:
	if attendees.is_empty():
		return
	var packed := var_to_bytes(list).compress(FileAccess.COMPRESSION_DEFLATE)
	if packed.size() > MAX_PARTY_BYTES:
		return
	for peer in attendees:
		_party.rpc_id(peer, packed)


## (Anfitrión) El jugador `player_id` lanzó una habilidad: lo ven los demás invitados.
func send_cast_seen(player_id: int, index: int, target: Vector2, hold: bool) -> void:
	for peer in attendees:
		if peer != player_id:
			_cast_seen.rpc_id(peer, player_id, index, target, hold)


## (Anfitrión) La parte de una baja de un invitado: su experiencia y su botín, ya en
## diccionarios (los objetos, con `Item.to_dict`).
func send_reward(peer: int, experience: int, drops: Array) -> void:
	if attendees.has(peer):
		_reward.rpc_id(peer, experience, var_to_bytes(drops))


## La instantánea: [seq u16][origen f32×2][n u16][enemigos…][m u8][jugadores…][p u16]
## [proyectiles…][var: avisos, charcos y destellos].
## Con `memo` (lo último enviado de cada enemigo: {id: Vector4i}), el que no ha cambiado no
## viaja, salvo en las instantáneas completas (una de cada KEY_EVERY), que lo llevan todo.
static func encode_snapshot(em: EnemyManager, seq: int, players: Array, memo: Variant = null) -> PackedByteArray:
	var buf := StreamPeerBuffer.new()
	var origin := em.bounds.position if em.bounds.size.x < 60000.0 else Vector2.ZERO
	buf.put_u16(seq)
	buf.put_float(origin.x)
	buf.put_float(origin.y)
	var count_at := buf.get_position()
	buf.put_u16(0)
	var key_frame := memo == null or seq % KEY_EVERY == 0
	var all_far := seq % FAR_EVERY != 0 and not key_frame
	var sent := 0
	for i in em.ids.size():
		if sent >= MAX_ENEMIES:
			break
		var pos := em.positions[i]
		if memo != null:
			var now := Vector4i(roundi(pos.x), roundi(pos.y), ceili(em.lives[i] / maxf(1.0, em.max_lives[i]) * 255.0), em.mirror_flags(i))
			if not key_frame and memo.get(em.ids[i]) == now:
				continue
			memo[em.ids[i]] = now
		if all_far and em.players.size() > 0:
			var near := false
			for p in em.players:
				if is_instance_valid(p) and p.global_position.distance_squared_to(pos) < FAR * FAR:
					near = true
					break
			if not near:
				continue
		var flags := em.mirror_flags(i)
		buf.put_u32(em.ids[i])
		buf.put_16(clampi(roundi(pos.x - origin.x), -32768, 32767))
		buf.put_16(clampi(roundi(pos.y - origin.y), -32768, 32767))
		buf.put_u8(clampi(ceili(em.lives[i] / maxf(1.0, em.max_lives[i]) * 255.0), 0, 255))
		buf.put_u8(flags)
		if flags & (EnemyManager.MIRROR_FLAG_WINDUP | EnemyManager.MIRROR_FLAG_DASH):
			buf.put_u8(int(fposmod(em.attack_dirs[i].angle(), TAU) / TAU * 255.0))
		sent += 1
	var after := buf.get_position()
	buf.seek(count_at)
	buf.put_u16(sent)
	buf.seek(after)
	buf.put_u8(mini(players.size(), 8))
	for k in mini(players.size(), 8):
		var p: Dictionary = players[k]
		buf.put_32(int(p.get("id", 0)))
		buf.put_float(float(p.get("life", 0.0)))
		buf.put_float(float(p.get("max_life", 1.0)))
		buf.put_u8(1 if bool(p.get("alive", true)) else 0)
		buf.put_u8(clampi(roundi(float(p.get("mana", 1.0)) * 255.0), 0, 255))
		buf.put_u8(clampi(roundi(float(p.get("revive", 0.0)) * 255.0), 0, 255))
		buf.put_u8(clampi(roundi(float(p.get("shield", 0.0)) * 255.0), 0, 255))
	var shots := mini(em.projectiles.size(), MAX_PROJECTILES)
	buf.put_u16(shots)
	for k in shots:
		var pr: Dictionary = em.projectiles[k]
		var c: Color = pr.get("color", Color.WHITE)
		buf.put_16(clampi(roundi(pr["pos"].x - origin.x), -32768, 32767))
		buf.put_16(clampi(roundi(pr["pos"].y - origin.y), -32768, 32767))
		buf.put_16(clampi(roundi(pr["vel"].x), -32768, 32767))
		buf.put_16(clampi(roundi(pr["vel"].y), -32768, 32767))
		buf.put_u8(clampi(roundi(float(pr.get("radius", 7.0))), 1, 255))
		buf.put_u8(c.r8)
		buf.put_u8(c.g8)
		buf.put_u8(c.b8)
		buf.put_u8(clampi(roundi(float(pr.get("life", 1.0)) * 10.0), 0, 255))
		buf.put_u8(1 if pr.has("orb") else 0)
	# Lo que avisa en el suelo: pocos y variados, así que van como diccionarios.
	var marks := {"h": [], "p": [], "f": []}
	for h in em.hazards.slice(0, MAX_MARKS):
		var lite := {"pos": h["pos"], "radius": h["radius"], "time": h["time"], "delay": h["delay"], "color": h.get("color", Color.WHITE), "kind": h.get("kind", "")}
		for key in ["dir", "length", "safe", "spin", "seed"]:
			if h.has(key):
				lite[key] = h[key]
		marks["h"].append(lite)
	for pool in em.pools.slice(0, MAX_MARKS):
		var lite := {"pos": pool["pos"], "radius": pool["radius"], "life": pool["life"], "total": pool.get("total", pool["life"]), "color": pool.get("color", Color.WHITE)}
		if pool.has("pit"):
			lite["pit"] = true
			lite["seed"] = pool.get("seed", 0)
		marks["p"].append(lite)
	for fx in em._flashes_fx:
		if float(fx["time"]) < SNAP_EVERY and marks["f"].size() < MAX_MARKS:   # solo los nuevos desde la última
			marks["f"].append(fx)
	buf.put_var(marks)
	return buf.data_array


# --- Invitado ---

## Empiezo a ver el combate del anfitrión en este gestor espejo.
func attend(enemies: EnemyManager, character: Dictionary = {}) -> void:
	leave()
	mirror = enemies
	mirror.mirror = true
	mirror.clear_all()
	_last_seq = -1
	_pending.clear()
	if session != null and session.state == NetSession.State.JOINED:
		_attend.rpc_id(1, open_key, var_to_bytes(character).compress(FileAccess.COMPRESSION_DEFLATE) if not character.is_empty() else PackedByteArray())


func send_cast(index: int, target: Vector2, hold := false) -> void:
	if mirror != null and session != null and session.state == NetSession.State.JOINED:
		_cast.rpc_id(1, index, target, hold)


func send_flask(index: int) -> void:
	if mirror != null and session != null and session.state == NetSession.State.JOINED:
		_flask.rpc_id(1, index)


@rpc("authority", "call_remote", "reliable")
func _party(packed: PackedByteArray) -> void:
	if mirror == null or packed.size() > MAX_PARTY_BYTES:
		return
	var raw := packed.decompress_dynamic(MAX_PARTY_BYTES * 8, FileAccess.COMPRESSION_DEFLATE)
	var list: Variant = bytes_to_var(raw) if not raw.is_empty() else null
	var clean: Array = []
	if list is Array:
		for e in (list as Array).slice(0, NetSession.MAX_PLAYERS):
			if e is Dictionary and (e.get("id") is int) and e.get("character") is Dictionary:
				clean.append({"id": int(e["id"]), "character": e["character"]})
	party_received.emit(clean)


@rpc("authority", "call_remote", "reliable")
func _cast_seen(player_id: int, index: int, target: Vector2, hold: bool) -> void:
	if mirror != null and target.is_finite() and index >= -1 and index < SkillController.ACTIONS.size():
		cast_seen.emit(player_id, index, target, hold)


@rpc("authority", "call_remote", "reliable")
func _reward(experience: int, packed: PackedByteArray) -> void:
	if mirror == null or packed.size() > MAX_REWARD_BYTES:
		return
	var raw: Variant = bytes_to_var(packed)
	var drops: Array = []
	if raw is Array:
		for d in (raw as Array).slice(0, 40):
			if not (d is Dictionary) or not (d.get("kind") is String):
				continue
			var pos: Vector2 = d["pos"] if d.get("pos") is Vector2 and (d["pos"] as Vector2).is_finite() else Vector2.INF
			match String(d["kind"]):
				"tokens":
					drops.append({"kind": "tokens", "amount": int(_num(d.get("amount"), 0.0, 0.0, 1.0e7)), "pos": pos})
				"patch":
					if d.get("id") is String:
						drops.append({"kind": "patch", "id": String(d["id"]).left(40), "pos": pos})
				"item":
					if d.get("item") is Dictionary:
						drops.append({"kind": "item", "item": d["item"], "pos": pos})
	reward_received.emit(clampi(experience, 0, 100_000_000), drops)


func leave() -> void:
	if mirror == null:
		return
	if is_instance_valid(mirror):
		mirror.mirror = false
	mirror = null
	player_states = {}
	if session != null and session.state == NetSession.State.JOINED:
		_unattend.rpc_id(1)


@rpc("authority", "call_remote", "reliable")
func _open(key: String, info: Dictionary) -> void:
	key = key.left(60)
	if key == open_key:
		return
	open_key = key
	var text := func(k: String, n: int) -> String: return String(info[k]).left(n) if info.get(k) is String else ""
	var plan: Dictionary = info["mechanic"] if info.get("mechanic") is Dictionary else {}
	open_info = {"from": text.call("from", 60), "level": int(_num(info.get("level"), 1.0, 1.0, 200.0)),
		"seed": int(_num(info.get("seed"), 0.0, 0.0, 2147483647.0)),
		"players": int(_num(info.get("players"), 1.0, 1.0, float(ZoneLayout.MAX_PLAYERS))),   # T274: para cuántos se hizo el mapa
		# T266: una zona de la historia (su id y por dónde entró el anfitrión), su mecánica, y al cerrar, a dónde se fue.
		"zone": text.call("zone", 60), "entry": text.call("entry", 40), "to": text.call("to", 60),
		# T267: por dónde va la historia del anfitrión (su misión a la vista y el paso).
		"quest": text.call("quest", 60), "step": int(_num(info.get("step"), 0.0, 0.0, 200.0)),
		"mechanic": {"main": String(plan["main"]).left(40) if plan.get("main") is String else "", "minor": String(plan["minor"]).left(40) if plan.get("minor") is String else ""}}
	if key == "" and mirror != null and is_instance_valid(mirror):
		mirror.clear_all()
	combat_changed.emit(key)


@rpc("authority", "call_remote", "reliable")
func _spawned(packed: PackedByteArray) -> void:
	if mirror == null or not is_instance_valid(mirror) or packed.size() > MAX_INFO_BYTES:
		return
	var raw := packed.decompress_dynamic(MAX_INFO_BYTES * 8, FileAccess.COMPRESSION_DEFLATE)
	var list: Variant = bytes_to_var(raw) if not raw.is_empty() else null
	if not (list is Array):
		return
	for info in list:
		if mirror.count() >= MAX_ENEMIES:
			break
		mirror.mirror_add(info)


@rpc("authority", "call_remote", "reliable")
func _gone(ids: PackedInt32Array) -> void:
	if mirror == null or not is_instance_valid(mirror):
		return
	for id in ids:
		mirror.mirror_remove(id)


@rpc("authority", "call_remote", "reliable")
func _died(id: int, kind: String) -> void:
	if mirror != null and is_instance_valid(mirror):
		mirror.mirror_kill(id, kind.left(16))


@rpc("authority", "call_remote", "unreliable_ordered")
func _snap(bytes: PackedByteArray) -> void:
	if mirror == null or not is_instance_valid(mirror):
		return
	apply_snapshot(mirror, bytes)


## Aplica una instantánea al espejo. Lo que llega es de otro equipo: si no cuadra, se deja.
## Devuelve si se aplicó.
func apply_snapshot(em: EnemyManager, bytes: PackedByteArray) -> bool:
	if bytes.size() < 12 or bytes.size() > MAX_SNAP_BYTES:
		return false
	var buf := StreamPeerBuffer.new()
	buf.data_array = bytes
	var seq := buf.get_u16()
	# Una más vieja que la última (llegó tarde) no se aplica; el contador da la vuelta.
	if _last_seq != -1 and ((seq - _last_seq) & 0xffff) > 0x8000:
		return false
	var origin := Vector2(buf.get_float(), buf.get_float())
	if not origin.is_finite():
		return false
	var n := buf.get_u16()
	if n > MAX_ENEMIES:
		return false
	for k in n:
		if buf.get_available_bytes() < 10:
			return false
		var id := buf.get_u32()
		var pos := origin + Vector2(buf.get_16(), buf.get_16())
		var life := buf.get_u8() / 255.0
		var flags := buf.get_u8()
		var dir := Vector2.ZERO
		if flags & (EnemyManager.MIRROR_FLAG_WINDUP | EnemyManager.MIRROR_FLAG_DASH):
			if buf.get_available_bytes() < 1:
				return false
			dir = Vector2.from_angle(buf.get_u8() / 255.0 * TAU)
		em.mirror_state(id, pos, life, flags, dir)
	if buf.get_available_bytes() < 1:
		return false
	var states := {}
	for k in buf.get_u8():
		if buf.get_available_bytes() < 16:
			return false
		var pid := buf.get_32()
		var life := buf.get_float()
		var max_life := buf.get_float()
		var alive := buf.get_u8() == 1
		var mana := buf.get_u8() / 255.0
		var revive := buf.get_u8() / 255.0
		var shield := buf.get_u8() / 255.0
		if is_finite(life) and is_finite(max_life) and max_life > 0.0:
			states[pid] = {"life": clampf(life, 0.0, max_life), "max_life": max_life, "alive": alive, "mana": mana, "revive": revive, "shield": shield}
	if buf.get_available_bytes() < 2:
		return false
	var shots := buf.get_u16()
	if shots > MAX_PROJECTILES or buf.get_available_bytes() < shots * 14:
		return false
	var projectiles: Array[Dictionary] = []
	for k in shots:
		var pos := origin + Vector2(buf.get_16(), buf.get_16())
		var vel := Vector2(buf.get_16(), buf.get_16())
		var radius := float(buf.get_u8())
		var color := Color8(buf.get_u8(), buf.get_u8(), buf.get_u8())
		var life := buf.get_u8() / 10.0
		var pr := {"pos": pos, "vel": vel, "radius": radius, "color": color, "life": maxf(life, 0.05), "damage": 0.0}
		if buf.get_u8() == 1:
			pr["orb"] = true
		projectiles.append(pr)
	em.projectiles = projectiles
	var marks: Variant = buf.get_var() if buf.get_available_bytes() > 4 else {}
	if marks is Dictionary:
		em.hazards = _clean_marks(marks.get("h"), "hazard")
		em.pools = _clean_marks(marks.get("p"), "pool")
		em._flashes_fx.append_array(_clean_marks(marks.get("f"), "flash"))
	_last_seq = seq
	snaps_received += 1
	player_states = states
	players_updated.emit()
	return true


## Avisos, charcos y destellos que llegan de fuera: solo los campos conocidos y del tipo
## que el dibujo espera.
static func _clean_marks(raw: Variant, what: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not (raw is Array):
		return out
	for item in raw:
		if out.size() >= MAX_MARKS or not (item is Dictionary) or not (item.get("pos") is Vector2) or not (item["pos"] as Vector2).is_finite():
			continue
		var d := {"pos": item["pos"], "radius": _num(item.get("radius"), 40.0, 1.0, 6000.0),
			"color": item["color"] if item.get("color") is Color else Color.WHITE}
		match what:
			"hazard":
				var kind := String(item["kind"]) if item.get("kind") is String else ""
				if not kind in HAZARD_KINDS:
					continue
				d["time"] = _num(item.get("time"), 0.0, 0.0, 600.0)
				d["delay"] = _num(item.get("delay"), 1.0, 0.0, 600.0)
				d["damage"] = 0.0
				if kind != "":
					d["kind"] = kind
				if kind == "beam":
					d["dir"] = (item["dir"] as Vector2).normalized() if item.get("dir") is Vector2 and (item["dir"] as Vector2).is_finite() else Vector2.RIGHT
					d["length"] = _num(item.get("length"), 2600.0, 0.0, 20000.0)
					d["boss_id"] = 0
					d["self_damage"] = 0.0
				elif kind == "safe_zones":
					var safe: Array = []
					if item.get("safe") is Array:
						for s in (item["safe"] as Array).slice(0, 12):
							if s is Dictionary:
								safe.append({"angle": _num(s.get("angle"), 0.0, -1.0e6, 1.0e6), "dist": _num(s.get("dist"), 0.0, 0.0, 6000.0), "radius": _num(s.get("radius"), 60.0, 1.0, 6000.0)})
					d["safe"] = safe
					d["spin"] = _num(item.get("spin"), 0.0, -20.0, 20.0)
				elif kind == "break":
					d["seed"] = int(_num(item.get("seed"), 0.0, 0.0, 100000.0))
					d["hole_time"] = 0.0
					d["hole_dps"] = 0.0
			"pool":
				d["life"] = _num(item.get("life"), 1.0, 0.0, 600.0)
				d["total"] = _num(item.get("total"), 1.0, 0.01, 600.0)
				d["dps"] = 0.0
				d["kind"] = "chaos"
				if item.get("pit") == true:
					d["pit"] = true
					d["seed"] = int(_num(item.get("seed"), 0.0, 0.0, 100000.0))
			"flash":
				var type := String(item["type"]) if item.get("type") is String else "circle"
				if not type in ["circle", "cone", "beam"]:
					continue
				d["type"] = type
				d["time"] = 0.0
				if type == "cone":
					d["dir"] = (item["dir"] as Vector2).normalized() if item.get("dir") is Vector2 and (item["dir"] as Vector2).is_finite() else Vector2.RIGHT
					d["half"] = _num(item.get("half"), 0.5, 0.0, PI)
				elif type == "beam":
					d["end"] = item["end"] if item.get("end") is Vector2 and (item["end"] as Vector2).is_finite() else d["pos"]
		out.append(d)
	return out


static func _num(v: Variant, fallback: float, low: float, high: float) -> float:
	return clampf(float(v), low, high) if (v is float or v is int) and is_finite(float(v)) else fallback


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _physics_process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_physics_process__body(delta)
	Prof.add(&"net_combat._physics_process", prof_t)
