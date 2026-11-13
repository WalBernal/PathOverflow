class_name WorldNet
extends Node
## El mundo y el combate por la red (T258b). Une `World` con `NetCombat`:
##
## - **Anfitrión**: al entrar al banco de oleadas abre el combate; cada invitado que asiste
##   se convierte en un títere (`World.add_puppet`) con su personaje de verdad, que se mueve
##   con la posición que llega del invitado y lanza las habilidades que él manda. El
##   anfitrión decide el daño y le entrega a cada uno su experiencia y su botín.
## - **Invitado**: cuando el anfitrión abre el banco y él está en un campamento, entra en la
##   misma zona (misma semilla) con el gestor de enemigos en modo espejo. Se mueve y lanza
##   al instante en su pantalla; su vida es la que dice el anfitrión.
##
## De momento solo el banco de oleadas (lo decidido en T247: las oleadas primero).

var world: World
var session: NetSession
var combat: NetCombat
## (Anfitrión) El títere de cada invitado: {id de sesión: Player}.
var puppets := {}
## (Invitado) El combate del que salí por mi cuenta: no vuelvo a entrar solo.
var _declined := ""
var _holding := false
## Para las pruebas: lo que ha pasado por aquí.
var stats := {"casts_sent": 0, "casts_run": 0, "rewards_sent": 0, "rewards_got": 0, "xp_got": 0, "items_got": 0, "tokens_got": 0}


func _ready() -> void:
	session = GameData.net()
	combat = session.combat
	combat.attendee_joined.connect(_on_attendee_joined)
	combat.attendee_left.connect(_on_attendee_left)
	combat.cast_requested.connect(_on_cast_requested)
	combat.flask_requested.connect(_on_flask_requested)
	combat.combat_changed.connect(_on_combat_changed)
	combat.players_updated.connect(_on_players_updated)
	combat.reward_received.connect(_on_reward_received)
	combat.party_received.connect(_on_party_received)
	combat.cast_seen.connect(_on_cast_seen)
	combat.ready_changed.connect(_on_ready_changed)
	combat.lobby_received.connect(_on_lobby_received)
	combat.report_received.connect(_on_report_received)
	combat.zone_state_received.connect(_on_zone_state)
	combat.event_use_requested.connect(_on_event_use)
	combat.story_received.connect(_on_story)
	combat.scene_started.connect(_on_scene_started)
	combat.scene_ended.connect(_on_scene_ended)
	combat.scene_votes_changed.connect(_on_scene_votes)
	combat.scene_watch_changed.connect(_on_scene_watch)
	combat.scene_vote_received.connect(_on_scene_vote)
	world.enemies.enemy_killed.connect(_on_host_kill)
	combat.boss_event_received.connect(_on_boss_event)
	world.arena_reset.connect(_on_arena_reset)
	world.group_attack_changed.connect(_on_group_attack)
	_warn_levels.call_deferred()
	prompt = GroupPrompt.new()
	add_child(prompt)
	world.team_report.connect(func(lines: Array) -> void: combat.send_report(lines))
	session.roster_changed.connect(_on_roster_changed)
	session.link_lost.connect(_on_link_lost)
	session.link_restored.connect(_on_link_restored)
	world.reward_granted.connect(_on_reward_granted)
	world.skills.skill_used.connect(_on_my_skill_used)
	world.player.flask_used.connect(_on_my_flask_used)
	tree_exiting.connect(_unlink)


## El mundo se cierra (vuelta al menú): la sesión sigue, pero ya no hay combate que contar.
func _unlink() -> void:
	combat.host_end()
	combat.leave()
	combat.players_provider = Callable()
	for sig in [[combat.attendee_joined, _on_attendee_joined], [combat.attendee_left, _on_attendee_left], [combat.cast_requested, _on_cast_requested],
			[combat.flask_requested, _on_flask_requested], [combat.combat_changed, _on_combat_changed], [combat.players_updated, _on_players_updated],
			[combat.reward_received, _on_reward_received], [combat.party_received, _on_party_received], [combat.cast_seen, _on_cast_seen],
			[combat.ready_changed, _on_ready_changed], [combat.lobby_received, _on_lobby_received], [combat.report_received, _on_report_received],
			[combat.zone_state_received, _on_zone_state], [combat.event_use_requested, _on_event_use],
			[combat.boss_event_received, _on_boss_event], [combat.story_received, _on_story], [combat.scene_started, _on_scene_started], [combat.scene_ended, _on_scene_ended],
			[combat.scene_votes_changed, _on_scene_votes], [combat.scene_watch_changed, _on_scene_watch], [combat.scene_vote_received, _on_scene_vote],
			[session.roster_changed, _on_roster_changed], [session.link_lost, _on_link_lost], [session.link_restored, _on_link_restored]]:
		if (sig[0] as Signal).is_connected(sig[1]):
			(sig[0] as Signal).disconnect(sig[1])


func _in_ladder() -> bool:
	return world.zone != null and world.zone.id == Ladder.ZONE_ID


## ¿Estoy en una zona de la historia a la que puede venir el grupo? (T266; con las arenas
## de jefe, T268.)
func _in_story_zone() -> bool:
	if world.zone == null or _in_ladder():
		return false
	var def: Dictionary = GameData.zones.get(world.zone.id, {})
	return World.group_zone(def) and (world.zone.layout != null or World.boss_arena(def))


func _hosting_here() -> bool:
	return session.is_host() and world.zone != null and not world.remote_guest and (_in_ladder() or _in_story_zone())


## El mundo acaba de cargar una zona.
func on_zone_changed() -> void:
	if world.zone == null or prompt == null:
		return
	prompt.cancel()
	_blackout = -1.0
	if world.remote_guest:
		# Entro como invitado: mi gestor pasa a ser el espejo y le doy mi personaje al anfitrión.
		combat.attend(world.enemies, world.character.to_dict())
		_attended_key = combat.open_key   # (T272: a qué combate vuelvo si se corta la conexión)
		world._ensure_markers()   # las barras de vida de los demás (T259)
		world.zone.events.use_requested.connect(_on_use_requested)
		_watching = false
		if not _in_ladder():
			# T267: qué me cuenta y qué no en esta zona.
			var cut := PartyMember.zone_warning(world.character.level, world.enemies.area_level)
			if cut != "":
				world.ui.hud.flash(cut, Color("e0a060"), 4.0)
			if world.remote_ahead:
				stats["ahead"] = int(stats.get("ahead", 0)) + 1
				world.ui.log_event("Vas por delante de tu historia: aquí no avanzan tus misiones ni se apuntan zonas.", Color("c08aff"))
		return
	if combat.mirror != null:
		_declined = combat.open_key   # salí yo (portal, caída): no me vuelve a meter solo
		combat.leave()
		_drop_puppets()   # las copias de los demás se quedan en el combate
	if _hosting_here():
		combat.players_provider = _player_states
		var progress: Dictionary = world.story_before
		_flags_seen = {}
		for key in world.character.flags:
			_flags_seen[key] = true   # T267: solo se comparte lo que consiga desde ahora
		_scene_on = false
		combat.host_begin(world.enemies, "%s:%d" % [world.zone.id, world.zone._seed_base],
			{"from": String(world.zone.def.get("waves_mode", {}).get("from", "")), "level": int(world.zone.def.get("level", 1)), "seed": world.zone._seed_base,
			"players": world.zone.layout.players if world.zone.layout != null else 1,
			"zone": world.zone.id, "entry": world.last_entry, "quest": String(progress["quest"]), "step": int(progress["step"]),
			"mechanic": {"main": String(world.zone.mechanic.get("main", "")), "minor": String(world.zone.mechanic.get("minor", ""))}})
		_drop_puppets()   # (los de la zona anterior: quien me siga vuelve a entrar)
	elif combat.source != null:
		combat.host_end(world.zone.id)   # T266: quien venía conmigo sabe a dónde fui
		_drop_puppets()
	elif session.state == NetSession.State.JOINED:
		_maybe_follow()


func _on_roster_changed() -> void:
	_warn_levels()
	if session.reconnecting():
		_drop_puppets()   # T272: sin conexión no hay copias de nadie; yo me quedo donde estoy
		return
	if not session.active():
		_drop_puppets()
		if world.remote_guest and world.zone != null and world.zone.id == Ladder.ZONE_ID:
			# Se cayó el anfitrión (T260): la partida termina con su informe y lo ganado se queda.
			var lines := [["$ make incidente — conexión perdida con el anfitrión%s" % (" en la oleada %d" % int(remote_lobby["wave"]) if int(remote_lobby.get("wave", 0)) > 0 else ""), "fail"],
				["lo ganado hasta aquí es tuyo: +%d de experiencia, %d objetos, %d tokens" % [stats["xp_got"], stats["items_got"], stats["tokens_got"]], "ok"]]
			world.show_team_report(lines)
			stats["host_lost"] = 1
			_arena_over("El anfitrión se cayó: recoge lo tuyo y sal por el portal.")
		elif world.remote_guest:
			# T266: en una zona de la historia no hay nada que hacer sin él: a mi campamento, con lo ganado.
			stats["host_lost"] = 1
			_go(world.remote_return(), "Se perdió la conexión con el anfitrión: vuelves a tu campamento con lo ganado.")
	elif session.is_host() and combat.source == null and _hosting_here():
		on_zone_changed()   # abrí la partida estando ya en el banco


# --- Anfitrión ---

func _player_states() -> Array:
	var out: Array = [_state_of(1, world.player)]
	for id in puppets:
		if is_instance_valid(puppets[id]):
			out.append(_state_of(id, puppets[id]))
	return out


func _state_of(id: int, p: Player) -> Dictionary:
	var m := world.member_of(p)
	return {"id": id, "life": p.life, "max_life": p.max_life(), "alive": p.is_alive(),
		"mana": p.mana / maxf(1.0, p.unreserved_mana_max()), "revive": m.revive / PartyMember.REVIVE_TIME if m != null else 0.0,
		"shield": p.energy_shield / p.max_energy_shield() if p.max_energy_shield() > 0.0 else 0.0}


## Cómo está el jugador `id` de la sesión, para su retrato y su barra (T259):
## {life, mana, revive (0..1), alive}. {} si no está peleando conmigo.
func vitals_of(id: int) -> Dictionary:
	if world.remote_guest:
		var s: Dictionary = combat.player_states.get(id, {})
		if s.is_empty():
			return {}
		return {"life": float(s["life"]) / float(s["max_life"]), "mana": float(s.get("mana", 1.0)), "revive": float(s.get("revive", 0.0)), "alive": bool(s["alive"])}
	var p: Player = puppets.get(id)
	if p == null or not is_instance_valid(p):
		return {}
	var m := world.member_of(p)
	return {"life": p.life / p.max_life(), "mana": 1.0, "revive": m.revive / PartyMember.REVIVE_TIME if m != null else 0.0, "alive": p.is_alive()}


func _on_attendee_joined(id: int, data: Dictionary) -> void:
	if not _hosting_here() or puppets.has(id):
		return
	_zone_force = true   # T266: el que entra recibe ya cómo está la zona
	var character := character_from(data)
	if character == null:
		# Sin un personaje que se entienda no puede pelear: se queda mirando.
		world.ui.log_event("No se pudo leer el personaje de %s." % String(session.roster.get(id, {}).get("name", "un invitado")), Color("e0a060"))
		return
	var p := world.add_puppet(character, world.zone.free_spot_near(world.player.global_position + Vector2(70, 40)))
	puppets[id] = p
	_party_data[id] = data
	world.ui.hud.flash("%s entra al combate." % character.character_name, UiStyle.ACCENT)
	_share_party()


## Los personajes de los invitados tal como llegaron, para repartirlos: {id: diccionario}.
var _party_data := {}


## (Anfitrión) Le cuenta a cada invitado quién pelea y con qué personaje (T259b): así cada
## juego tiene una copia de verdad de cada compañero y ve sus habilidades completas.
func _share_party() -> void:
	var list: Array = [{"id": 1, "character": world.character.to_dict()}]
	for id in puppets:
		if _party_data.has(id):
			list.append({"id": id, "character": _party_data[id]})
	combat.send_party(list)


## El personaje de un invitado a partir de lo que mandó (como un guardado). null si no vale.
static func character_from(data: Dictionary) -> CharacterData:
	if not (data.get("class_id") is String) or GameData.get_class_def(StringName(data["class_id"])).is_empty():
		return null
	var c := CharacterData.from_dict(data, GameData.get_class_def(StringName(data["class_id"])), GameData.passive_tree, GameData.items)
	if c == null:
		return null
	c.id = ""   # una copia de paso: nunca se guarda en este equipo
	c.level = clampi(c.level, 1, 100)
	return c


func _on_attendee_left(id: int) -> void:
	if puppets.has(id):
		var p: Player = puppets[id]
		puppets.erase(id)
		_party_data.erase(id)
		if is_instance_valid(p):
			world.ui.log_event("%s sale del combate." % p.character.character_name, UiStyle.MUTED)
			world.remove_puppet(p)
		if _hosting_here():
			_share_party()


# --- Los compañeros en la pantalla del invitado (T259b) ---

## Quiénes pelean: pongo (o quito) la copia de cada uno que no soy yo.
func _on_party_received(list: Array) -> void:
	if not world.remote_guest:
		return
	var seen := {}
	for e in list:
		var id := int(e["id"])
		if id == session.my_id() or not session.roster.has(id):
			continue
		seen[id] = true
		if puppets.has(id):
			continue
		var character := character_from(e["character"])
		if character == null:
			continue
		var at := session.presence.sample(id)
		puppets[id] = world.add_puppet(character, at["pos"] if not at.is_empty() else world.player.global_position + Vector2(60, 30))
	for id in puppets.keys():
		if not seen.has(id):
			var p: Player = puppets[id]
			puppets.erase(id)
			if is_instance_valid(p):
				world.remove_puppet(p)


## Otro jugador lanzó una habilidad: su copia de aquí la lanza también (los efectos; el
## daño lo decide el anfitrión).
func _on_cast_seen(player_id: int, index: int, target: Vector2, hold: bool) -> void:
	var p: Player = puppets.get(player_id)
	if world.remote_guest and p != null and is_instance_valid(p):
		_run_cast(p, index, target, hold)
		stats["casts_seen"] = int(stats.get("casts_seen", 0)) + 1


## Las copias de los demás tienen la vida que dice el anfitrión.
func _sync_copies() -> void:
	for id in puppets:
		var p: Player = puppets[id]
		var s: Dictionary = combat.player_states.get(id, {})
		if not is_instance_valid(p) or s.is_empty():
			continue
		var alive := bool(s["alive"])
		if alive:
			p.life = maxf(1.0, float(s["life"]) / float(s["max_life"]) * p.max_life())
		elif p.is_alive():
			p.life = 0.0
			p.died.emit()
		var m := world.member_of(p)
		if m != null:
			m.revive = float(s.get("revive", 0.0)) * PartyMember.REVIVE_TIME
			m.down = not alive


func _drop_puppets() -> void:
	for id in puppets.keys():
		_on_attendee_left(id)


func _on_cast_requested(id: int, index: int, target: Vector2, hold: bool) -> void:
	var p: Player = puppets.get(id)
	if p == null or not is_instance_valid(p):
		return
	combat.send_cast_seen(id, index, target, hold)   # los demás invitados también lo ven (T259b)
	if _run_cast(p, index, target, hold):
		stats["casts_run"] += 1


## La copia de un jugador lanza lo que él lanzó. El ritmo, el maná y los enfriamientos los
## lleva cada uno en su juego: aquí no se le hace esperar otra vez por lo que tardó el mensaje.
func _run_cast(p: Player, index: int, target: Vector2, hold: bool) -> bool:
	var theirs := world.skills_of(p)
	if index < 0:
		theirs.hold_index = -1   # soltó la que mantenía
		return false
	if not p.is_alive():
		return false
	theirs._busy = 0.0
	theirs.cooldowns[index] = 0.0
	p.mana = p.max_mana()
	p.face(target - p.global_position)
	return theirs.cast(index, target, hold)


func _on_flask_requested(id: int, index: int) -> void:
	var p: Player = puppets.get(id)
	if p != null and is_instance_valid(p):
		p.use_flask(index)


func _physics_process__body(_delta: float) -> void:
	# Cada títere está donde dice su jugador (él manda en su movimiento).
	for id in puppets:
		var p: Player = puppets[id]
		if not is_instance_valid(p) or not p.is_alive():
			continue
		var seen: Dictionary = session.presence.peers.get(id, {})
		if String(seen.get("zone", "")) != world.zone.id:
			continue
		var at := session.presence.sample(id)
		if not at.is_empty():
			p.global_position = at["pos"]
			p.face(at["facing"])
	_process_down(_delta)
	_reconnect_tick(_delta)
	_share_lobby(_delta)
	_share_zone(_delta)
	_share_story(_delta)
	_watch_quality(_delta)
	# (Invitado libre en un campamento) Por si la pregunta no se pudo hacer en su momento (una escena, un diálogo).
	_follow_check -= _delta
	if _follow_check <= 0.0:
		_follow_check = 1.0
		if combat.open_key != "" and not world.remote_guest and not prompt.showing():
			_maybe_follow()
	# (Invitado) Solté una habilidad canalizada.
	if world.remote_guest and _holding and world.skills._channel.is_empty():
		_holding = false
		combat.send_cast(-1, Vector2.ZERO)


func _on_reward_granted(member: PartyMember, experience: int, drops: Array) -> void:
	for id in puppets:
		if puppets[id] == member.player:
			var plain: Array = []
			for d in drops:
				var e: Dictionary = (d as Dictionary).duplicate()
				if e.has("item"):
					e["item"] = (e["item"] as Item).to_dict()
				plain.append(e)
			combat.send_reward(id, experience, plain)
			stats["rewards_sent"] += 1
			return


# --- Invitado ---

func _on_combat_changed(key: String) -> void:
	var host_name := String(session.roster.get(1, {}).get("name", "El anfitrión"))
	if _resume_key != "":
		# T272: acabo de volver tras un corte. Si el anfitrión sigue en el combate en el que
		# estaba, me reengancho sin moverme; si no, lo de siempre.
		var mine := _resume_key
		_resume_key = ""
		_resume_wait = -1.0
		if key == mine and world.remote_guest:
			combat.attend(world.enemies, world.character.to_dict())
			stats["resumed"] = int(stats.get("resumed", 0)) + 1
			world.ui.hud.flash("De vuelta en la partida, donde estabas.", Color("6fd36b"), 3.0)
			return
	if key == "":
		_declined = ""
		prompt.cancel()
		if world.remote_guest and _in_ladder():
			_arena_over("El anfitrión cerró el banco de oleadas: recoge lo tuyo y sal por el portal.")
		elif world.remote_guest:
			# T266: el anfitrión salió de la zona sin abrir otra (campamento, arena de jefe…).
			var to := String(combat.open_info.get("to", ""))
			var to_name := String(GameData.zones.get(to, {}).get("name", "otra zona"))
			var visited: Array = world.character.flags.get("visited", [])
			if GameData.is_town(to) and visited.has(to):
				_go(to, "%s volvió a %s: el grupo va con él." % [host_name, to_name])
			elif GameData.is_town(to):
				_go(world.remote_return(), "%s volvió a %s. Tú aún no has llegado allí: vuelves a tu campamento." % [host_name, to_name])
			else:
				_go(world.remote_return(), "%s entró en %s: ahí todavía no se puede ir en grupo. Vuelves a tu campamento." % [host_name, to_name])
	elif world.remote_guest and not _in_ladder():
		# T266: el anfitrión pasó a otra zona: la mía se queda vacía y pregunto si le sigo.
		world.enemies.clear_all()
		_drop_puppets()
		_ask_follow(host_name)
	else:
		_maybe_follow()


# --- Reconectar y relevar al anfitrión (T272) ---

## (Invitado) El combate al que asisto, y al que quiero volver si se corta la conexión.
var _attended_key := ""
var _resume_key := ""
var _resume_wait := -1.0
var _link_note := 0.0
var _offered := false


## Se cortó la conexión: me quedo donde estoy (mi zona, mi botín en el suelo) mientras la
## sesión intenta volver.
func _on_link_lost() -> void:
	stats["link_lost"] = int(stats.get("link_lost", 0)) + 1
	_offered = false
	_resume_key = _attended_key if world.remote_guest else ""
	_resume_wait = -1.0
	_link_note = 0.0
	prompt.cancel()
	world.ui.log_event("Conexión perdida con la partida. Intentando volver… Lo ganado está guardado.", Color("e0a060"))
	world.set("_dirty", true)   # que se guarde ya lo que llevo


func _on_link_restored(same: bool) -> void:
	stats["link_restored"] = int(stats.get("link_restored", 0)) + 1
	if prompt.key == "takeover":
		prompt.cancel()
	var host_name := String(session.roster.get(1, {}).get("name", "El anfitrión"))
	if not same:
		stats["new_host"] = 1
	if not world.remote_guest:
		_resume_key = ""
		world.ui.hud.flash(NetSession.restored_text(same, host_name), Color("6fd36b"), 3.0)
		return
	if not same:
		_resume_key = ""
		_go(world.remote_return(), "%s sigue ahora como anfitrión: os reunís en el campamento, con lo ganado." % host_name)
		return
	_resume_wait = 4.0   # el anfitrión me dice enseguida si sigue en esta zona


func _reconnect_tick(delta: float) -> void:
	if _resume_wait > 0.0:
		_resume_wait -= delta
		if _resume_wait <= 0.0 and _resume_key != "":
			_resume_key = ""
			if world.remote_guest:
				_go(world.remote_return(), "El anfitrión ya no está en esta zona: vuelves a tu campamento.")
	if not session.reconnecting():
		return
	_link_note -= delta
	if _link_note <= 0.0:
		_link_note = 1.0
		world.ui.hud.flash(NetSession.reconnect_text(session.reconnect_left, session.host_gone, session.last_host_name()), Color("e0a060"), 1.3)
	if not _offered and session.can_take_over():
		_offered = true
		stats["offered"] = 1
		prompt.ask("takeover", NetSession.takeover_text(session.last_host_name()), _take_over, Callable(), "Seguir yo", "Esperar")


## Sigo yo como anfitrión: a mi campamento con lo ganado, y reabro la partida para el grupo.
func _take_over() -> void:
	if not session.reconnecting():
		return
	_resume_key = ""
	if world.remote_guest:
		if not world.player.is_alive():
			world.player.refill()
			world.ui.hide_death()
		world.travel_to(world.remote_return(), "waypoint")
	var problem: String = await session.take_over()
	if problem != "":
		world.ui.hud.flash(problem, Color("e0503a"), 4.0)
		return
	stats["took_over"] = 1
	world.ui.hud.flash("Ahora eres el anfitrión. El grupo se reúne contigo aquí: viaja por un waypoint y te seguirán.", Color("6fd36b"), 5.0)


# --- Seguir al anfitrión por las zonas de la historia (T266) ---

## La pregunta «¿Vamos?».
var prompt: GroupPrompt
## Sucesos que puede activar un invitado (los demás los usa el anfitrión).
const GUEST_EVENTS := ["cache", "deploy", "bombs", "ticket", "escort"]
var _zone_time := 0.0
var _zone_force := false
var _follow_check := 0.0
var _blackout := -1.0


func _ask_follow(host_name: String) -> void:
	var key := combat.open_key
	var zone_name := String(GameData.zones.get(String(combat.open_info.get("zone", "")), {}).get("name", "otra zona"))
	stats["asked"] = int(stats.get("asked", 0)) + 1
	prompt.ask(key, follow_text(host_name, zone_name), func() -> void: _follow(key), func() -> void: _stay(key))


static func follow_text(host_name: String, zone_name: String) -> String:
	return "%s va a %s. ¿Vamos?" % [host_name, zone_name]


func _follow(key: String) -> void:
	if combat.open_key != key or session.state != NetSession.State.JOINED:
		return   # mientras lo pensaba, el anfitrión ya está en otra parte
	if not world.player.is_alive():
		world.player.refill()
		world.ui.hide_death()
	if world.enter_remote_zone(combat.open_info):
		stats["followed"] = int(stats.get("followed", 0)) + 1
		if session.player_count() > 1:
			world.ui.hud.flash(PartyMember.difficulty_text(session.player_count()), Color("ff9a4a"))
	else:
		_stay(key)


## «Me quedo» (o no contesté): no se me vuelve a preguntar por esa zona; si estaba en la
## zona que el anfitrión dejó, a mi campamento.
func _stay(key: String) -> void:
	_declined = key
	if world.remote_guest and not _in_ladder():
		_go(world.remote_return(), "Te quedas: vuelves a tu campamento.")


func _go(zone_id: String, reason: String) -> void:
	world.ui.hud.flash(reason, Color("e0a060"))
	if not world.player.is_alive():
		world.player.refill()
		world.ui.hide_death()
	world.travel_to.call_deferred(zone_id, "waypoint")


# --- La historia en grupo: misiones, escenas y niveles (T267) ---

var _flags_seen := {}
var _story_time := 0.0
## (Anfitrión) Quién está viendo la escena en curso y quién ha votado saltarla (1 = yo).
var _watchers := {}
var _votes := {}
var _scene_on := false
## (Invitado) Estoy viendo una escena del anfitrión.
var _watching := false
var _level_warned := {}


## (Anfitrión) Lo que consigo en mi historia y puede valerle a quien va por la misma misión:
## las banderas nuevas de mi personaje (objetos de misión, jefes caídos, lo que deja una
## escena). Cada invitado decide si le vale: solo si el paso en el que está pide justo eso.
func _share_story(delta: float) -> void:
	if not _hosting_here() or _in_ladder():
		return
	_story_time -= delta
	if _story_time > 0.0:
		return
	_story_time = 0.5
	var flags: Dictionary = world.character.flags
	var sent := 0
	for key in flags:
		if _flags_seen.has(key):
			continue
		_flags_seen[key] = true
		if key is String and flags[key] is bool and flags[key] and sent < 20 and not combat.attendees.is_empty():
			combat.send_story({"t": "flag", "flag": key})
			sent += 1


func _on_host_kill(rarity: int, _xp: int, _pos: Vector2, type_id: String) -> void:
	if _hosting_here() and not _in_ladder() and not combat.attendees.is_empty():
		combat.send_story({"t": "kill", "zone": world.zone.id, "rarity": rarity, "type": type_id})


## (Invitado) Algo de la historia del anfitrión: me vale si voy por la misma misión.
func _on_story(event: Dictionary) -> void:
	if not world.remote_guest or _in_ladder() or world.remote_ahead:
		return
	match String(event["t"]):
		"kill":
			if String(event["zone"]) == world.zone.id:
				world.quests.notify_kill(world.zone.id, int(event["rarity"]), String(event["type"]))
				stats["story_kills"] = int(stats.get("story_kills", 0)) + 1
		"flag":
			if world.quests.share_flag(String(event["flag"])):
				stats["story_flags"] = int(stats.get("story_flags", 0)) + 1
				world.ui.hud.flash("Tu misión avanza con la del grupo.", Color("ffd84a"))
				world._mark_dirty()


## (Lo llama el mundo) Empiezo una escena: quien está conmigo la ve a la vez, y saltarla se vota.
func scene_started(id: String) -> void:
	if not _hosting_here() or _in_ladder() or combat.attendees.is_empty():
		return
	var progress: Dictionary = world.quests.main_progress()
	_scene_on = true
	_watchers = {}
	_votes = {}
	combat.send_scene(id, String(progress["quest"]), int(progress["step"]))
	world.ui.cutscene.skip_gate = func() -> bool: return _vote(1)


func scene_finished() -> void:
	if world.remote_guest:
		if _watching:
			_watching = false
			combat.send_scene_watch(false)
		return
	if _scene_on:
		_scene_on = false
		combat.send_scene_end()


## Un voto para saltar. True si con él ya han votado todos los que la ven (y entonces se salta).
func _vote(id: int) -> bool:
	_votes[id] = true
	var total := 1 + _watchers.size()
	var votes := 0
	for who in [1] + _watchers.keys():
		votes += 1 if _votes.has(who) else 0
	if votes >= total:
		return true
	combat.send_scene_votes(votes, total)
	world.ui.cutscene.set_skip_text(skip_text(votes, total))
	return false


static func skip_text(votes: int, total: int) -> String:
	return "Saltar escena · %d de %d" % [votes, total]


func _on_scene_watch(id: int, watching: bool) -> void:
	if not _scene_on:
		return
	if watching:
		_watchers[id] = true
	else:
		_watchers.erase(id)
		_votes.erase(id)
		# Quizá el que faltaba por votar era él.
		if _votes.has(1) and world.ui.cutscene.is_playing() and _vote(1):
			world.ui.cutscene.force_skip()


func _on_scene_vote(id: int) -> void:
	if _scene_on and _watchers.has(id) and world.ui.cutscene.is_playing():
		_votes[id] = true
		if _votes.has(1) and _vote(1):
			world.ui.cutscene.force_skip()
		else:
			var total := 1 + _watchers.size()
			var votes := 0
			for who in [1] + _watchers.keys():
				votes += 1 if _votes.has(who) else 0
			combat.send_scene_votes(votes, total)
			world.ui.cutscene.set_skip_text(skip_text(votes, total))


## (Invitado) El anfitrión empieza una escena. La veo si ya la vi o si voy por su misma
## historia; si no, no (sería destriparme lo que viene) y se me dice.
func _on_scene_started(id: String, quest: String, step: int) -> void:
	if not world.remote_guest or _in_ladder():
		return
	var seen: Dictionary = world.character.flags.get(Journal.SEEN_FLAG, {}) if world.character.flags.get(Journal.SEEN_FLAG) is Dictionary else {}
	# (Si entré a esta zona yendo a su par, sus escenas de aquí también son las mías.)
	var mine := seen.has(id) or not world.remote_ahead or world.quests.reached("", quest, step)
	var host_name := String(session.roster.get(1, {}).get("name", "El anfitrión"))
	if mine and world.watch_cutscene(id, scene_finished):
		_watching = true
		stats["scenes_watched"] = int(stats.get("scenes_watched", 0)) + 1
		combat.send_scene_watch(true)
		world.ui.cutscene.skip_gate = func() -> bool:
			combat.send_scene_vote()
			world.ui.cutscene.set_skip_text("Saltar escena · has votado")
			return false
	else:
		stats["scenes_hidden"] = int(stats.get("scenes_hidden", 0)) + 1
		world.ui.hud.flash("%s está viendo una escena de su historia. Tú aún no has llegado ahí: espera un momento." % host_name, Color("c08aff"))


func _on_scene_ended() -> void:
	if _watching and world.ui.cutscene.is_playing():
		world.ui.cutscene.force_skip()   # (termina aquí también: el grupo sigue a la vez)


func _on_scene_votes(votes: int, total: int) -> void:
	stats["votes_seen"] = votes
	if _watching and world.ui.cutscene.is_playing():
		world.ui.cutscene.set_skip_text(skip_text(votes, total))


## Aviso al juntarse con alguien de un nivel muy distinto (una vez por jugador).
func _warn_levels() -> void:
	if not session.active():
		_level_warned.clear()
		return
	var mine := world.character.level
	for id in session.roster:
		if id == session.my_id() or _level_warned.has(id):
			continue
		_level_warned[id] = true
		var text := PartyMember.level_warning(mine, int(session.roster[id].get("level", mine)), String(session.roster[id].get("name", "Tu compañero")))
		if text != "":
			world.ui.hud.flash(text, Color("e0a060"), 5.0)
			world.ui.log_event(text, Color("e0a060"))
			stats["level_warnings"] = int(stats.get("level_warnings", 0)) + 1


## (Anfitrión) Cómo están los sucesos de la zona, para quien está conmigo.
func _share_zone(delta: float) -> void:
	if not _hosting_here() or _in_ladder() or combat.attendees.is_empty():
		return
	_zone_time -= delta
	if _zone_time > 0.0:
		return
	_zone_time = 0.1
	var state := {"events": world.zone.events.events}
	# T268: la barra del jefe y lo que está cargando.
	for id in world.enemies.boss_phases:
		var bp: Dictionary = world.enemies.boss_phases[id]
		var list: Array = []
		for ph in bp["list"]:
			list.append({"at": float(ph["at"]), "name": String(ph.get("name", ""))})
		state["boss"] = {"id": id, "next": int(bp["next"]), "list": list, "shield": snappedf(float(world.enemies.phase_shield.get(id, 0.0)), 0.1)}
		break
	if not world.enemies.casting.is_empty():
		var casts := {}
		for id in world.enemies.casting:
			var c: Dictionary = world.enemies.casting[id]
			var def: Dictionary = c["def"]
			casts[id] = {"def": {"name": String(def.get("name", "")), "color": String(def.get("color", "ff8c2a")), "kind": String(def.get("kind", "")), "count": int(def.get("count", 12))},
				"time": snappedf(float(c["time"]), 0.05), "total": float(c["total"]), "target": c.get("target", Vector2.ZERO), "offset": float(c.get("offset", 0.0))}
		state["casting"] = casts
	elif _had_casting:
		state["casting"] = {}
	_had_casting = not world.enemies.casting.is_empty()
	combat.send_zone_state(state, _zone_force)
	_zone_force = false


var _had_casting := false


# --- Jefes para un grupo (T268) ---

## (Lo llama el mundo, en el anfitrión) Algo del jefe que tienen que ver todos.
func boss_event(event: Dictionary) -> void:
	if _hosting_here() and not combat.attendees.is_empty():
		combat.send_boss(event)


func _on_arena_reset() -> void:
	boss_event({"t": "reset"})


## Un ataque de grupo empieza (a quién apunta), estalla («burst:tipo») o se cancela ("").
func _on_group_attack(kind: String, players: Array, total: float) -> void:
	if kind == "":
		boss_event({"t": "group_off"})
	elif kind.begins_with("burst:"):
		boss_event({"t": "burst", "kind": kind.trim_prefix("burst:")})
	else:
		var ids: Array = []
		for p in players:
			if p == world.player:
				ids.append(1)
			else:
				for id in puppets:
					if puppets[id] == p:
						ids.append(id)
		boss_event({"t": "group", "kind": kind, "targets": ids, "total": total})


## (Invitado) Lo del jefe, como pasa en el juego del anfitrión.
func _on_boss_event(event: Dictionary) -> void:
	if not world.remote_guest or _in_ladder():
		return
	stats["boss_events"] = int(stats.get("boss_events", 0)) + 1
	match String(event["t"]):
		"phase":
			world.boss_phase_seen(String(event["name"]), String(event["text"]), Color(String(event["color"])), int(event["index"]))
		"say":
			world.boss_says(String(event["type"]), String(event["moment"]))
		"intro":
			world.show_boss_intro(int(event["id"]))
		"group":
			var who: Array = []
			for id in event["targets"]:
				var p: Player = world.player if id == session.my_id() else puppets.get(id)
				if p != null and is_instance_valid(p):
					who.append(p)
			world.show_group_attack(String(event["kind"]), who, float(event["total"]))
			stats["group_attacks"] = int(stats.get("group_attacks", 0)) + 1
		"burst":
			if not world.group_attack.is_empty():
				world.group_attack["left"] = minf(float(world.group_attack["left"]), 0.0)
				world.group_attack["burst"] = true
			world.player.camera_shake(5.0, 0.2)
			Sfx.play("wave", -2.0, 0.8)
		"group_off":
			world.group_attack = {}
		"reset":
			_down_for = 0.0
			stats["arena_resets"] = int(stats.get("arena_resets", 0)) + 1
			world.arena_reset_seen()


## (Invitado) Los sucesos de la zona, como los tiene el anfitrión.
func _on_zone_state(state: Dictionary) -> void:
	if not world.remote_guest or world.zone == null or not world.zone.events.mirror:
		return
	world.zone.events.apply_state(state["events"])
	stats["zone_states"] = int(stats.get("zone_states", 0)) + 1
	# T268: la barra del jefe (sus fases y su escudo) y lo que está cargando.
	var em := world.enemies
	if state.has("boss") and em.index_of(int(state["boss"]["id"])) != -1:
		var boss: Dictionary = state["boss"]
		em.boss_phases = {int(boss["id"]): {"list": boss["list"], "next": int(boss["next"])}}
		if float(boss["shield"]) > 0.0:
			em.phase_shield[int(boss["id"])] = float(boss["shield"])
		else:
			em.phase_shield.erase(int(boss["id"]))
		stats["boss_bar"] = 1
	elif not state.has("boss"):
		em.boss_phases.clear()
	if state.has("casting"):
		var casts := {}
		for id in state["casting"]:
			if em.index_of(id) != -1:
				casts[id] = state["casting"][id]
		em.casting = casts
	for e in state["events"]:
		if e["kind"] == "blackout" and e.get("lights") is Array and not (e["lights"] as Array).is_empty():
			var lit := (e["lights"] as Array).filter(func(l: Variant) -> bool: return l is Dictionary and bool(l.get("lit", false))).size()
			var frac := float(lit) / float((e["lights"] as Array).size())
			if not is_equal_approx(frac, _blackout):
				_blackout = frac
				world._apply_blackout(frac)


## (Invitado) Quiero usar un suceso: se lo pido al anfitrión.
func _on_use_requested(index: int) -> void:
	var events: Array = world.zone.events.events
	if index < 0 or index >= events.size():
		return
	if String(events[index]["kind"]) in GUEST_EVENTS:
		combat.send_use_event(index)
	else:
		world.ui.hud.flash("Eso lo usa el anfitrión (es de su partida).", Color("e0a060"))


## (Anfitrión) Un invitado quiere usar un suceso: vale si está a su lado y es de los suyos.
func _on_event_use(id: int, index: int) -> void:
	if not _hosting_here() or _in_ladder():
		return
	var events := world.zone.events
	var p: Player = puppets.get(id)
	if index >= events.events.size() or p == null or not is_instance_valid(p) or not p.is_alive():
		return
	var e := events.events[index]
	if e["state"] == "ready" and String(e["kind"]) in GUEST_EVENTS and p.global_position.distance_to(e["pos"]) < 320.0:
		events._fire(index)
		stats["events_used"] = int(stats.get("events_used", 0)) + 1


## El combate de otro se acabó conmigo dentro (T260): la arena se queda vacía y mía, con mi
## botín en el suelo, hasta que salga por el portal.
func _arena_over(reason: String) -> void:
	combat.leave()
	_drop_puppets()
	world.enemies.clear_all()
	remote_lobby = {}
	world.ui.set_wave_text("")
	if not world.player.is_alive():
		world.player.refill()
		world.ui.hide_death()
	world.ui.hud.flash(reason, Color("e0a060"))


# --- Calidad de la conexión (T263) ---

## Tras tantos segundos seguidos yendo mal, se avisa; y no se repite antes de un minuto.
const BAD_AFTER := 6.0
const BAD_AGAIN := 60.0
var _bad_for := 0.0
var _bad_quiet := 0.0


func _watch_quality(delta: float) -> void:
	_bad_quiet = maxf(0.0, _bad_quiet - delta)
	if session.state != NetSession.State.JOINED or NetSession.quality(session.my_ping) < 2:
		_bad_for = 0.0
		return
	_bad_for += delta
	if _bad_for >= BAD_AFTER and _bad_quiet <= 0.0:
		_bad_quiet = BAD_AGAIN
		world.ui.hud.flash("La conexión va mal (%d ms): verás a los enemigos a saltos y tus golpes tardarán en notarse." % session.my_ping, Color("e0503a"))


# --- La sala de espera y el informe (T260) ---

## (Invitado) Lo último que dijo el anfitrión de su banco de oleadas.
var remote_lobby: Dictionary = {}
var _lobby_time := 0.0


func _on_ready_changed(id: int, on: bool) -> void:
	if _hosting_here() and _in_ladder():
		world.waves_ready(id, on)


func _on_lobby_received(state: Dictionary) -> void:
	if not world.remote_guest:
		return
	remote_lobby = state
	stats["lobby_seen"] = 1 if bool(state["waiting"]) else int(stats.get("lobby_seen", 0))
	world.ui.set_wave_text(World.wave_text(state))


func _on_report_received(lines: Array) -> void:
	if world.remote_guest and not lines.is_empty():
		stats["report_lines"] = lines.size()
		world.show_team_report(lines)


## (Anfitrión) Dos veces por segundo, cómo va el banco.
func _share_lobby(delta: float) -> void:
	if not _hosting_here() or combat.attendees.is_empty():
		return
	_lobby_time -= delta
	if _lobby_time <= 0.0:
		_lobby_time = 0.5
		var status := world.waves_status()
		if not status.is_empty():
			combat.send_lobby(status)


## Si el anfitrión tiene el banco abierto y yo estoy libre en un campamento, entro con él.
func _maybe_follow() -> void:
	if session.state != NetSession.State.JOINED or combat.open_key == "" or combat.open_key == _declined:
		return
	if world.remote_guest or world.zone == null or not world.zone.safe or not world.player.is_alive():
		return
	if world.ui.cutscene.visible or world.ui.dialogue_box.visible:
		return
	var host_name := String(session.roster.get(1, {}).get("name", "El anfitrión"))
	var where := String(combat.open_info.get("zone", ""))
	if where != "" and where != Ladder.ZONE_ID:
		# T266: una zona de la historia: se pregunta (el banco de oleadas sigue entrando solo).
		if prompt.key != combat.open_key:
			if World.group_zone(GameData.zones.get(where, {})):
				_ask_follow(host_name)
			else:
				_declined = combat.open_key
		return
	if world.enter_remote_arena(combat.open_info):
		world.ui.hud.flash("%s abrió el banco de oleadas: entras con el grupo.\n%s" % [host_name, PartyMember.difficulty_text(session.player_count())], Color("ff9a4a"))
	else:
		_declined = combat.open_key
		world.ui.hud.flash("%s abrió un banco de oleadas en una zona que todavía no tienes." % host_name, Color("e0a060"))


func _leave_arena(reason: String) -> void:
	world.ui.hud.flash(reason, Color("e0a060"))
	if not world.player.is_alive():
		world.player.refill()
		world.ui.hide_death()
	world.travel_to(world.remote_return(), "waypoint")


func _on_my_skill_used(index: int) -> void:
	if world.remote_guest and combat.mirror != null:
		_holding = not world.skills._channel.is_empty()
		combat.send_cast(index, world.skills._aim_target(), _holding)
		stats["casts_sent"] += 1
	elif _hosting_here() and not combat.attendees.is_empty():
		# Lo mío, a los invitados (T259b).
		combat.send_cast_seen(1, index, world.skills._aim_target(), not world.skills._channel.is_empty())


func _on_my_flask_used(index: int) -> void:
	if world.remote_guest and combat.mirror != null:
		combat.send_flask(index)


## Mi vida es la que dice el anfitrión (él simula a los enemigos que me pegan).
func _on_players_updated() -> void:
	if not world.remote_guest:
		return
	_sync_copies()
	var mine: Dictionary = combat.player_states.get(session.my_id(), {})
	if mine.is_empty():
		return
	var p := world.player
	if p.is_alive() and p.max_energy_shield() > 0.0:
		p.energy_shield = clampf(float(mine.get("shield", 0.0)), 0.0, 1.0) * p.max_energy_shield()   # el escudo, el del anfitrión (T259b)
	if bool(mine["alive"]):
		var life := clampf(float(mine["life"]) / float(mine["max_life"]), 0.0, 1.0) * p.max_life()
		if p.is_alive():
			if life < p.life - 0.5:
				p.hit_taken.emit()
			p.life = maxf(1.0, life)
		elif _down_for > 0.5:
			# Un compañero me levantó en el anfitrión (T259).
			p.life = maxf(1.0, life)
			_down_for = 0.0
			stats["revived"] = int(stats.get("revived", 0)) + 1
			world.ui.hide_death()
			world.ui.hud.flash("Reinicio en caliente: un compañero te ha levantado.", Color("6fd36b"))
	elif p.is_alive():
		p.life = 0.0
		_down_for = 0.0
		stats["downs"] = int(stats.get("downs", 0)) + 1
		p.died.emit()


## (Invitado) Cuánto llevo caído: a los 30 s sin que nadie me levante, a mi campamento.
var _down_for := 0.0


func _process_down(delta: float) -> void:
	if not world.remote_guest or world.player.is_alive():
		return
	_down_for += delta
	if _down_for >= PartyMember.DOWN_LIMIT:
		_down_for = 0.0
		world.respawn()


func _on_reward_received(experience: int, drops: Array) -> void:
	if not world.remote_guest:
		return
	stats["rewards_got"] += 1
	stats["xp_got"] += experience
	for d in drops:
		if d["kind"] == "item":
			stats["items_got"] += 1
		elif d["kind"] == "tokens":
			stats["tokens_got"] += int(d["amount"])
	world.apply_reward(experience, drops)


# --- Piloto de pruebas (tools/prueba_dos_juegos.ps1 y tools/dos_ventanas.ps1) ---
# `-- red=anfitrion prueba_red=25`: va al campamento, espera al invitado, abre el banco de
# oleadas y pelea 25 s; `-- red=invitado prueba_red=25`: va al campamento, entra con el
# anfitrión y pelea. Al acabar, cada uno escribe una línea `PRUEBA_RED …` con lo que pasó y
# cierra. `mala_red=150,2`: 150 ms de retraso y un 2 % de instantáneas perdidas (anfitrión).

var _bot_seconds := 0.0
var _bot_time := 0.0
var _bot_step := 0.0
var _bot_opened := false
var _bot_shot := ""
var _bot_downed := false
var _bot_ended := false
var _bot_shot_at := 0.0
var _bot_rescue := Vector2.INF
var _bot_report := {"kills": 0, "mirror_max": 0, "min_life": 1.0, "in_arena": false, "wave": 0}


## `historia=1` (T266): en vez del banco de oleadas, el anfitrión va a una zona de la
## historia, luego a otra y al final vuelve al campamento; el invitado dice «Vamos» cada vez.
var _bot_story := false


var _bot_scene := ""
var _bot_scene_hold := false
var _bot_scene_at := 0.0


## Una escena cualquiera que no cambie nada al acabar ni pida escribir (para probar que se
## ve a la vez y se salta por votación).
func _bot_pick_scene() -> String:
	var ids: Array = GameData.cutscenes.keys()
	ids.sort()
	for id in ids:
		var data: Dictionary = GameData.cutscenes[id]
		var steps: Array = data.get("steps", [])
		if (data.get("on_finish", {}) as Dictionary).is_empty() and steps.size() >= 2 and not steps.any(func(s: Variant) -> bool: return s is Dictionary and s.has("input")):
			return String(id)
	return ""


## Las dos primeras zonas de la historia de este acto a las que puede ir el grupo.
func _bot_story_zones(town: String) -> Array:
	var ids: Array = []
	for id in GameData.zones:
		if World.group_zone(GameData.zones[id]) and GameData.town_for_zone(String(id)) == town:
			ids.append(String(id))
	ids.sort()
	return ids.slice(0, 2)


## `historia=jefe` (T268): el anfitrión va a la arena del jefe de este acto y el invitado le
## sigue; pelean hasta ver un ataque de grupo, caen los dos (la arena se reinicia), y luego
## el anfitrión mata al jefe: a cada uno, su botín.
var _bot_boss := false
var _bot_boss_step := 0


func _bot_boss_arena(town: String) -> String:
	var ids: Array = []
	for id in GameData.zones:
		if World.boss_arena(GameData.zones[id]) and GameData.town_for_zone(String(id)) == town:
			ids.append(String(id))
	ids.sort()
	return ids[0] if not ids.is_empty() else ""


func _bot_boss_tick(town: String) -> void:
	var p := world.player
	var here := world.zone.id
	var em := world.enemies
	world.test_run = true
	if session.is_host():
		var arena := _bot_boss_arena(town)
		if not _bot_opened and (session.player_count() >= 2 or _bot_time > 10.0):
			_bot_opened = true
			_bot_time = minf(_bot_time, 6.0)
			world.arena_reset.connect(func() -> void: _bot_report["resets"] = int(_bot_report.get("resets", 0)) + 1)
		if _bot_opened and arena != "" and here != arena and _bot_boss_step < 4:
			_bot_report["boss_zone"] = arena
			world.travel_to(arena, "")
			return
		if here == arena:
			var boss := -1
			for i in em.count():
				if em.rarities[i] == Rarity.Enemy.UNIQUE:
					boss = i
			_bot_report["puppets"] = maxi(int(_bot_report.get("puppets", 0)), puppets.size())
			_bot_report["players"] = maxi(int(_bot_report.get("players", 0)), session.player_count())
			_bot_report["group_done"] = world.boss_group.done
			match _bot_boss_step:
				0:   # espero al invitado y empiezo la pelea (un golpe al jefe)
					p.invulnerable = true
					if not puppets.is_empty() and boss != -1:
						_bot_report["boss_life_mult"] = snappedf(em.party_life_mult, 0.01)
						em.lives[boss] = em.max_lives[boss] * 0.95
						_bot_boss_step = 1
				1:   # aguantamos hasta que estalle un ataque de grupo
					for id in puppets:
						var other: Player = puppets[id]
						if is_instance_valid(other) and other.is_alive() and other.life < other.max_life() * 0.5:
							other.life = other.max_life()
					if boss != -1:
						em.lives[boss] = maxf(em.lives[boss], em.max_lives[boss] * 0.6)
					if world.boss_group.done >= 1:
						_bot_boss_step = 2
				2:   # caemos los dos: la arena se reinicia
					if int(_bot_report.get("resets", 0)) == 0:
						p.invulnerable = false
						p.take_damage(1.0e9)
						for id in puppets:
							if is_instance_valid(puppets[id]):
								(puppets[id] as Player).invulnerable = false
								(puppets[id] as Player).take_damage(1.0e9)
					else:
						_bot_report["alive_after_reset"] = p.is_alive() and puppets.values().all(func(o: Variant) -> bool: return is_instance_valid(o) and (o as Player).is_alive())
						_bot_report["boss_full_after_reset"] = boss != -1 and em.lives[boss] >= em.max_lives[boss] - 0.5
						_bot_boss_step = 3
						_bot_step = 1.0
				3:   # y ahora sí: cae el jefe
					p.invulnerable = true
					if boss != -1 and _bot_step <= 0.0:
						# (Rematado por la prueba: sus fases le dan invulnerabilidad y no hay tiempo.)
						em.immune[boss] = 0
						em.phase_shield.erase(em.ids[boss])
						em._damage(boss, 1.0e12, 1.0e12, 0.0, 100.0)
					if boss == -1 and not bool(world.get("_boss_alive")):
						_bot_report["boss_dead"] = 1
						_bot_boss_step = 4
	else:
		if prompt.showing():
			prompt.accept()
			return
		if world.remote_guest and not _in_ladder():
			_bot_report["boss_zone"] = here
			_bot_report["mirror_max"] = maxi(int(_bot_report["mirror_max"]), em.count())
			_bot_report["boss_bar_seen"] = 1 if not em.boss_info().is_empty() else int(_bot_report.get("boss_bar_seen", 0))
			_bot_report["rings"] = maxi(int(_bot_report.get("rings", 0)), world._markers.attack_rings().size() if world._markers != null else 0)
	if not world.zone.safe and _bot_step <= 0.0 and p.is_alive():
		_bot_step = 0.25
		p.mana = p.max_mana()
		var near := em.nearest_index(p.global_position, 3000.0)
		if near != -1:
			var at := em.positions[near]
			if p.global_position.distance_to(at) > 320.0:
				p.move_to(world.zone.free_spot_near(at + (p.global_position - at).normalized() * 200.0))
			else:
				world.skills.try_use(0)
	if _bot_time >= _bot_seconds:
		_bot_seconds = 0.0
		var out := stats.duplicate()
		out.merge(_bot_report)
		out["end_zone"] = here
		out["town"] = town
		out["alive"] = p.is_alive()
		if session.is_host():
			var boss_def: Dictionary = GameData.zones.get(_bot_boss_arena(town), {}).get("boss", {})
			out["boss_dead"] = 1 if world.character.flags.has(String(boss_def.get("complete_flag", "act1_complete"))) else 0
		print("PRUEBA_RED %s %s" % ["anfitrion" if session.is_host() else "invitado", JSON.stringify(out)])
		get_tree().quit()


func _bot_story_tick(town: String) -> void:
	if _bot_boss:
		_bot_boss_tick(town)
		return
	var p := world.player
	var here := world.zone.id
	var relieved := _bot_drop and int(stats.get("took_over", 0)) == 1   # (el invitado que relevó al anfitrión se queda en su campamento)
	if session.is_host() and not relieved:
		p.invulnerable = true
		if not _bot_opened and (session.player_count() >= 2 or _bot_time > 10.0):
			_bot_opened = true
			_bot_time = minf(_bot_time, 6.0)   # el reloj de la ruta empieza cuando hay con quién
			world.enemies.enemy_killed.connect(func(_r: int, _xp: int, _pos: Vector2, _type: String) -> void: _bot_report["kills"] += 1)
		var zones := _bot_story_zones(town)
		if _bot_opened and not zones.is_empty():
			var f := _bot_time / _bot_seconds
			var want: String = zones[0] if f < 0.5 else (zones[zones.size() - 1] if f < 0.8 else town)
			if _bot_drop:
				want = zones[0]
			if here != want:
				world.travel_to(want, "" if want != town else "waypoint")
				return
		var seen: Array = _bot_report.get("zones", [])
		if not world.zone.safe and not seen.has(here):
			seen.append(here)
			_bot_report["zones"] = seen
		# T267: con el invitado dentro, una escena; voto saltarla y espero a que vote él.
		if _bot_scene == "" and not puppets.is_empty() and not world.zone.safe:
			_bot_scene = _bot_pick_scene()
			if _bot_scene != "":
				_bot_scene_hold = true
				_bot_scene_at = _bot_time
				world.play_cutscene(_bot_scene)
		elif _bot_scene_hold:
			var playing: bool = world.ui.cutscene.is_playing()
			if not playing:
				_bot_scene_hold = false
				_bot_report["scene_done"] = 1
			elif _bot_time - _bot_scene_at > 8.0:
				_bot_scene_hold = false
				_bot_report["scene_timeout"] = 1
				world.ui.cutscene.force_skip()
			elif _bot_time - _bot_scene_at > 1.5 and not _votes.has(1):
				_bot_report["scene_watchers"] = _watchers.size()
				world.ui.cutscene.skip()
				_bot_report["skip_waited"] = 1 if world.ui.cutscene.is_playing() else 0
			return
		for id in puppets:   # que el invitado aguante toda la prueba
			var other: Player = puppets[id]
			if is_instance_valid(other) and other.is_alive() and other.life < other.max_life() * 0.3:
				other.life = other.max_life() * 0.6
		for i in world.enemies.count():   # (enemigos blandos: que en una prueba corta haya bajas)
			world.enemies.lives[i] = minf(world.enemies.lives[i], world.enemies.max_lives[i] * 0.35)
		_bot_report["players"] = maxi(int(_bot_report.get("players", 0)), session.player_count())
		_bot_report["puppets"] = maxi(int(_bot_report.get("puppets", 0)), puppets.size())
		_bot_report["events"] = maxi(int(_bot_report.get("events", 0)), world.zone.events.events.size())
		if _bot_drop:
			# Cuántas veces ha entrado un invitado en mi zona (la segunda, al volver del corte).
			if puppets.size() > int(_bot_report.get("puppets_now", 0)):
				_bot_report["puppet_joins"] = int(_bot_report.get("puppet_joins", 0)) + 1
			_bot_report["puppets_now"] = puppets.size()
	else:
		if _bot_drop:
			_bot_report["host_now"] = session.is_host()
			_bot_report["reconnecting_seen"] = 1 if session.reconnecting() else int(_bot_report.get("reconnecting_seen", 0))
			if not _bot_dropped and world.remote_guest and combat.snaps_received > 20 and _bot_time > _bot_seconds * 0.3:
				_bot_dropped = true
				_bot_report["drop_zone"] = here
				_bot_report["snaps_at_drop"] = combat.snaps_received
				_bot_report["exp_at_drop"] = world.character.experience
				_bot_report["level_at_drop"] = world.character.level
				_bot_report["ground_at_drop"] = world.loot.drops.size()
				session.debug_drop()
				return
			if _bot_dropped and int(stats.get("resumed", 0)) >= 1 and not _bot_report.has("zone_after"):
				_bot_report["zone_after"] = here
				_bot_report["remote_after"] = world.remote_guest
				_bot_report["ground_after"] = world.loot.drops.size()
				_bot_report["back_in"] = snappedf(_bot_time - _bot_seconds * 0.3, 0.1)
			_bot_report["exp_end"] = world.character.experience
			_bot_report["level_end"] = world.character.level
		if prompt.showing():
			prompt.accept()
			return   # (acabo de cambiar de zona: lo demás, en el siguiente paso)
		_bot_scene_hold = _watching
		if _watching and world.ui.cutscene.is_playing():
			# (Voto cuando veo que el anfitrión ya votó: así se comprueba que su voto solo no basta.)
			if int(stats.get("votes_seen", 0)) >= 1 and not bool(_bot_report.get("voted", false)):
				_bot_report["voted"] = true
				world.ui.cutscene.skip()   # mi voto: con el del anfitrión, se salta
			return
		if world.remote_guest and not _in_ladder():
			var seen: Array = _bot_report.get("zones", [])
			if not seen.has(here):
				seen.append(here)
				_bot_report["zones"] = seen
			_bot_report["mirror_max"] = maxi(int(_bot_report["mirror_max"]), world.enemies.count())
			_bot_report["min_life"] = minf(float(_bot_report["min_life"]), p.life / p.max_life())
			_bot_report["copies"] = maxi(int(_bot_report.get("copies", 0)), puppets.size())
			_bot_report["events"] = maxi(int(_bot_report.get("events", 0)), world.zone.events.events.size())
			_bot_report["saved_zone"] = String(world.character.flags.get("zone", ""))
	if not world.zone.safe and _bot_step <= 0.0 and p.is_alive():
		_bot_step = 0.25
		p.mana = p.max_mana()
		var near := world.enemies.nearest_index(p.global_position, 3000.0)
		if near != -1:
			var at := world.enemies.positions[near]
			if p.global_position.distance_to(at) > 320.0:
				p.move_to(world.zone.free_spot_near(at + (p.global_position - at).normalized() * 200.0))
			else:
				world.skills.try_use(0)
	if _bot_time >= _bot_seconds:
		_bot_seconds = 0.0
		var out := stats.duplicate()
		out.merge(_bot_report)
		out["players"] = maxi(int(out.get("players", 0)), session.player_count())
		out["end_zone"] = here
		out["town"] = town
		out["remote"] = world.remote_guest
		var as_host := session.is_host() and not (_bot_drop and int(stats.get("took_over", 0)) == 1)
		if as_host:
			out["kbps"] = snappedf(combat.bytes_per_second() / 1024.0, 0.1)
		else:
			out["snaps"] = combat.snaps_received
		print("PRUEBA_RED %s %s" % ["anfitrion" if as_host else "invitado", JSON.stringify(out)])
		if _bot_drop and as_host:
			OS.kill(OS.get_process_id())   # el anfitrión se cae de verdad: sin despedirse
		get_tree().quit()


## `historia=comercio` (T270): los dos se quedan en el campamento; el anfitrión pide un
## intercambio, el invitado dice que sí, cada uno ofrece un objeto y aceptan; después cada
## uno deja un objeto para el otro.
var _bot_trade := false
## `historia=reconectar` (T272): como `historia=1`, pero el anfitrión se queda en la primera
## zona; al invitado se le corta la conexión a media pelea y tiene que volver solo a su
## sitio; después el anfitrión se cae de verdad (sin despedirse) y el invitado lo releva.
var _bot_drop := false
var _bot_dropped := false
var _bot_trade_item: Item
var _bot_trade_wired := false


func _bot_trade_tick() -> void:
	var trade := session.trade
	var inv := world.character.inventory
	if not _bot_trade_wired:
		_bot_trade_wired = true
		trade.completed.connect(func(gave: Array, got: Array) -> void:
			_bot_report["trade_done"] = int(_bot_report.get("trade_done", 0)) + 1
			_bot_report["gave"] = (gave[0] as Item).display_name() if gave.size() == 1 else ""
			_bot_report["got"] = (got[0] as Item).display_name() if got.size() == 1 else ""
			_bot_report["got_in_bag"] = got.size() == 1 and inv.bag.has(got[0])
			_bot_report["gave_gone"] = gave.size() == 1 and not inv.bag.has(gave[0]))
		trade.closed.connect(func(reason: String, _detail: String) -> void: _bot_report["trade_closed"] = reason)
		trade.gift_received.connect(func(_from: int, item: Dictionary, _pos: Vector2) -> void:
			_bot_report["gift_got"] = int(_bot_report.get("gift_got", 0)) + 1
			_bot_report["gift_name"] = Item.from_dict(item, GameData.items).display_name())
		_bot_trade_item = ItemGenerator.new(GameData.items, 5 if session.is_host() else 9).generate(10, Rarity.Item.RARE)
		if inv.free_bag_index() == -1:
			inv.bag[0] = null
		inv.add_item(_bot_trade_item)
	_bot_report["players"] = maxi(int(_bot_report.get("players", 0)), session.player_count())
	_bot_report["panel_seen"] = 1 if is_instance_valid(world.ui.trade_panel) else int(_bot_report.get("panel_seen", 0))
	_bot_report["ground"] = maxi(int(_bot_report.get("ground", 0)), world.loot.drops.size())
	if _bot_time >= _bot_seconds:
		_bot_seconds = 0.0
		var out := _bot_report.duplicate()
		out["zone"] = world.zone.id
		print("PRUEBA_RED %s %s" % ["anfitrion" if session.is_host() else "invitado", JSON.stringify(out)])
		get_tree().quit()
		return
	if _bot_step > 0.0:
		return
	_bot_step = 0.3
	var other := 0
	for p in session.players():
		if not bool(p["me"]):
			other = int(p["id"])
	if other == 0:
		return
	var done := int(_bot_report.get("trade_done", 0))
	if prompt.showing() and prompt.key.begins_with("trade:"):
		_bot_report["asked"] = 1
		prompt.accept()
	elif trade.in_deal():
		if not trade.my_offer.has(_bot_trade_item):
			trade.toggle(_bot_trade_item)
		elif not (trade.deal["offers"].get(other, []) as Array).is_empty() and not bool(trade.deal["accepted"].get(session.my_id(), false)):
			trade.accept(true)   # (durante la espera de después de un cambio no vale: se repite)
	elif done == 0 and session.is_host() and trade.asked == 0 and trade.can_trade_with(other):
		trade.request(other)
	elif done >= 1 and not bool(_bot_report.get("gift_sent", false)) and trade.here(other):
		# Y un regalo: un objeto que cae en el suelo del otro, a mis pies.
		_bot_report["gift_sent"] = true
		var gift := ItemGenerator.new(GameData.items, 21 if session.is_host() else 22).generate(8, Rarity.Item.MAGIC)
		_bot_report["gift_given"] = gift.display_name()
		trade.give(other, gift, world.player.global_position + Vector2(0, 40))


func _enter_tree() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("prueba_red="):
			_bot_seconds = maxf(5.0, arg.trim_prefix("prueba_red=").to_float())
		elif arg == "historia=comercio":
			_bot_trade = true
		elif arg == "historia=reconectar":
			_bot_story = true
			_bot_drop = true
			_bot_scene = "-"   # (sin escena: aquí se prueba el corte)
			GameData.net().offer_after = 3.0
		elif arg == "historia=1":
			_bot_story = true
		elif arg == "historia=jefe":
			_bot_story = true
			_bot_boss = true
		elif arg.begins_with("captura="):
			_bot_shot = arg.trim_prefix("captura=").validate_filename()
		elif arg.begins_with("captura_t="):
			_bot_shot_at = arg.trim_prefix("captura_t=").to_float()
		elif arg.begins_with("mala_red="):
			var parts := arg.trim_prefix("mala_red=").split(",")
			GameData.net().combat.debug_delay = parts[0].to_float() / 1000.0
			GameData.net().combat.debug_loss = parts[1].to_float() / 100.0 if parts.size() > 1 else 0.0


func _process__body(delta: float) -> void:
	if _bot_seconds <= 0.0 or world.zone == null or world.ui == null:
		return
	_bot_time += delta
	_bot_step -= delta
	var p := world.player
	var town := String(GameData.act.get("town", "campamento"))
	if _bot_time < 0.5:
		return
	if world.ui.cutscene.visible and not (_bot_scene_hold or _watching):
		world.ui.cutscene.call("_finish")
	if world.ui.dialogue_box.visible:
		world.ui.dialogue_box.close()
	get_tree().paused = false
	world.set("_since_save", -9999.0)   # la prueba no guarda nada
	if world.zone.id != town and world.zone.id != Ladder.ZONE_ID and not (_bot_story and (_bot_opened or world.remote_guest)):
		world.character.flags["tutorial_step"] = 99
		world.character.flags["tutorial_seen_done"] = true
		world.character.flags["llegada_campamento_vista"] = true
		world.character.level = maxi(world.character.level, 6)
		world.travel_to(town, "")
		return
	Gamepad.active = true   # apunta al enemigo más cercano
	if _bot_trade:
		_bot_trade_tick()
		return
	if _bot_story:
		_bot_story_tick(town)
		return
	if session.is_host():
		p.invulnerable = true
		if not _bot_opened and world.zone.id == town and (session.player_count() >= 2 or _bot_time > 10.0):
			_bot_opened = true
			world.enemies.enemy_killed.connect(func(_r: int, _xp: int, _pos: Vector2, _type: String) -> void: _bot_report["kills"] += 1)
			world.open_waves()
		for id in puppets:   # que el invitado aguante toda la prueba
			var other: Player = puppets[id]
			if not is_instance_valid(other):
				continue
			if other.is_alive() and other.life < other.max_life() * 0.3:
				other.life = other.max_life() * 0.6
			# A media prueba el invitado cae a propósito y el anfitrión va a levantarlo (T259).
			if not _bot_downed and world.zone.id == Ladder.ZONE_ID and _bot_time > _bot_seconds * 0.45:
				other.invulnerable = false
				other.take_damage(1.0e9)
				if not other.is_alive():
					_bot_downed = true
					world.revived.connect(func(_m: PartyMember) -> void: _bot_report["revived"] = int(_bot_report.get("revived", 0)) + 1)
			if not other.is_alive():
				_bot_rescue = other.global_position
		_bot_report["wave"] = maxi(int(_bot_report["wave"]), int(world.get("_waves").get("wave", 0)))
		# T260: la sala de espera (digo «Listo»), y al final cierro las oleadas para que salga el informe.
		if bool(world.get("_waves").get("waiting", false)):
			_bot_report["lobby"] = 1
			world.waves_ready(1, true)
		for i in world.enemies.count():   # (enemigos blandos: que en una prueba corta haya bajas)
			world.enemies.lives[i] = minf(world.enemies.lives[i], world.enemies.max_lives[i] * 0.35)
		if not _bot_ended and _bot_time >= _bot_seconds - 2.5 and not (world.get("_waves") as Dictionary).is_empty():
			_bot_ended = true
			world.team_report.connect(func(lines: Array) -> void: _bot_report["report_lines"] = lines.size())
			world.call("_end_waves", "Fin de la prueba.")
		_bot_report["players"] = maxi(int(_bot_report.get("players", 0)), session.player_count())
		_bot_report["puppets"] = maxi(int(_bot_report.get("puppets", 0)), puppets.size())
		if _bot_rescue != Vector2.INF:
			if p.global_position.distance_to(_bot_rescue) > PartyMember.REVIVE_RANGE * 0.5:
				p.move_to(_bot_rescue)
			_bot_rescue = Vector2.INF
			_bot_step = 0.25   # mientras reanima no pelea
	else:
		_bot_report["in_arena"] = _bot_report["in_arena"] or world.remote_guest
		if world.remote_guest:
			_bot_report["mirror_max"] = maxi(int(_bot_report["mirror_max"]), world.enemies.count())
			_bot_report["min_life"] = minf(float(_bot_report["min_life"]), p.life / p.max_life())
			_bot_report["copies"] = maxi(int(_bot_report.get("copies", 0)), puppets.size())
			if bool(remote_lobby.get("waiting", false)) and not bool((remote_lobby.get("ready", {}) as Dictionary).get(session.my_id(), false)) and _bot_step <= 0.0:
				combat.send_ready(true)   # T260: «Listo»
				_bot_step = 0.25
	if world.zone.id == Ladder.ZONE_ID and _bot_step <= 0.0 and p.is_alive():
		_bot_step = 0.25
		p.mana = p.max_mana()
		var near := world.enemies.nearest_index(p.global_position, 3000.0)
		if near != -1:
			var at := world.enemies.positions[near]
			if p.global_position.distance_to(at) > 320.0:
				p.move_to(world.zone.free_spot_near(at + (p.global_position - at).normalized() * 200.0))
			else:
				world.skills.try_use(0)
	if _bot_shot != "" and _bot_time >= (_bot_shot_at if _bot_shot_at > 0.0 else _bot_seconds - 2.5):
		# Una captura de esta ventana en plena pelea (`captura=nombre`).
		var dir := "user://capturas"
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [dir, _bot_shot, "anfitrion" if session.is_host() else "invitado"])
		_bot_shot = ""
	if _bot_time >= _bot_seconds:
		_bot_seconds = 0.0
		var out := stats.duplicate()
		out.merge(_bot_report)
		out["players"] = maxi(int(out.get("players", 0)), session.player_count())
		out["level"] = world.character.level
		out["exp"] = world.character.experience
		if session.is_host():
			out["puppets"] = maxi(int(out.get("puppets", 0)), puppets.size())
			out["puppet_kills"] = int(stats["rewards_sent"])   # (cada baja cerca del invitado es un premio enviado)
			out["kbps"] = snappedf(combat.bytes_per_second() / 1024.0, 0.1)
			out["attendees"] = combat.attendees.size()
		else:
			out["snaps"] = combat.snaps_received
			out["ground"] = world.loot.drops.size()
		print("PRUEBA_RED %s %s" % ["anfitrion" if session.is_host() else "invitado", JSON.stringify(out)])
		get_tree().quit()


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(delta)
	Prof.add(&"world_net._process", prof_t)


func _physics_process(_delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_physics_process__body(_delta)
	Prof.add(&"world_net._physics_process", prof_t)
