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
	session.roster_changed.connect(_on_roster_changed)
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
			[combat.reward_received, _on_reward_received], [session.roster_changed, _on_roster_changed]]:
		if (sig[0] as Signal).is_connected(sig[1]):
			(sig[0] as Signal).disconnect(sig[1])


func _hosting_here() -> bool:
	return session.is_host() and world.zone != null and world.zone.id == Ladder.ZONE_ID and not world.remote_guest


## El mundo acaba de cargar una zona.
func on_zone_changed() -> void:
	if world.zone == null:
		return
	if world.remote_guest:
		# Entro como invitado: mi gestor pasa a ser el espejo y le doy mi personaje al anfitrión.
		combat.attend(world.enemies, world.character.to_dict())
		return
	if combat.mirror != null:
		_declined = combat.open_key   # salí yo (portal, caída): no me vuelve a meter solo
		combat.leave()
	if _hosting_here():
		combat.players_provider = _player_states
		combat.host_begin(world.enemies, "%s:%d" % [world.zone.id, world.zone._seed_base],
			{"from": String(world.zone.def.get("waves_mode", {}).get("from", "")), "level": int(world.zone.def.get("level", 1)), "seed": world.zone._seed_base})
	elif combat.source != null:
		combat.host_end()
		_drop_puppets()
	elif session.state == NetSession.State.JOINED:
		_maybe_follow()


func _on_roster_changed() -> void:
	if not session.active():
		_drop_puppets()
		if world.remote_guest:
			_leave_arena("La partida se cerró: vuelves a tu campamento.")
	elif session.is_host() and combat.source == null and _hosting_here():
		on_zone_changed()   # abrí la partida estando ya en el banco


# --- Anfitrión ---

func _player_states() -> Array:
	var out: Array = [{"id": 1, "life": world.player.life, "max_life": world.player.max_life(), "alive": world.player.is_alive()}]
	for id in puppets:
		var p: Player = puppets[id]
		if is_instance_valid(p):
			out.append({"id": id, "life": p.life, "max_life": p.max_life(), "alive": p.is_alive()})
	return out


func _on_attendee_joined(id: int, data: Dictionary) -> void:
	if not _hosting_here() or puppets.has(id):
		return
	var character := character_from(data)
	if character == null:
		# Sin un personaje que se entienda no puede pelear: se queda mirando.
		world.ui.log_event("No se pudo leer el personaje de %s." % String(session.roster.get(id, {}).get("name", "un invitado")), Color("e0a060"))
		return
	var p := world.add_puppet(character, world.zone.free_spot_near(world.player.global_position + Vector2(70, 40)))
	puppets[id] = p
	world.ui.hud.flash("%s entra al combate." % character.character_name, UiStyle.ACCENT)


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
		if is_instance_valid(p):
			world.ui.log_event("%s sale del combate." % p.character.character_name, UiStyle.MUTED)
			world.remove_puppet(p)


func _drop_puppets() -> void:
	for id in puppets.keys():
		_on_attendee_left(id)


func _on_cast_requested(id: int, index: int, target: Vector2, hold: bool) -> void:
	var p: Player = puppets.get(id)
	if p == null or not is_instance_valid(p):
		return
	var theirs := world.skills_of(p)
	if index < 0:
		theirs.hold_index = -1   # soltó la que mantenía
		return
	# El ritmo y los enfriamientos los lleva el invitado en su juego; aquí no se le hace
	# esperar otra vez por lo que tardó el mensaje.
	theirs._busy = 0.0
	theirs.cooldowns[index] = 0.0
	p.mana = p.max_mana()
	p.face(target - p.global_position)
	if theirs.cast(index, target, hold):
		stats["casts_run"] += 1


func _on_flask_requested(id: int, index: int) -> void:
	var p: Player = puppets.get(id)
	if p != null and is_instance_valid(p):
		p.use_flask(index)


func _physics_process(_delta: float) -> void:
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
	if key == "":
		_declined = ""
		if world.remote_guest:
			_leave_arena("El anfitrión cerró el banco de oleadas: vuelves a tu campamento.")
	else:
		_maybe_follow()


## Si el anfitrión tiene el banco abierto y yo estoy libre en un campamento, entro con él.
func _maybe_follow() -> void:
	if session.state != NetSession.State.JOINED or combat.open_key == "" or combat.open_key == _declined:
		return
	if world.remote_guest or world.zone == null or not world.zone.safe or not world.player.is_alive():
		return
	if world.ui.cutscene.visible or world.ui.dialogue_box.visible:
		return
	var host_name := String(session.roster.get(1, {}).get("name", "El anfitrión"))
	if world.enter_remote_arena(combat.open_info):
		world.ui.hud.flash("%s abrió el banco de oleadas: entras con el grupo." % host_name, Color("ff9a4a"))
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


func _on_my_flask_used(index: int) -> void:
	if world.remote_guest and combat.mirror != null:
		combat.send_flask(index)


## Mi vida es la que dice el anfitrión (él simula a los enemigos que me pegan).
func _on_players_updated() -> void:
	if not world.remote_guest:
		return
	var mine: Dictionary = combat.player_states.get(session.my_id(), {})
	if mine.is_empty():
		return
	var p := world.player
	if bool(mine["alive"]):
		var life := clampf(float(mine["life"]) / float(mine["max_life"]), 0.0, 1.0) * p.max_life()
		if p.is_alive():
			if life < p.life - 0.5:
				p.hit_taken.emit()
			p.life = maxf(1.0, life)
	elif p.is_alive():
		p.life = 0.0
		p.died.emit()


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
var _bot_report := {"kills": 0, "mirror_max": 0, "min_life": 1.0, "in_arena": false, "wave": 0}


func _enter_tree() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("prueba_red="):
			_bot_seconds = maxf(5.0, arg.trim_prefix("prueba_red=").to_float())
		elif arg.begins_with("captura="):
			_bot_shot = arg.trim_prefix("captura=").validate_filename()
		elif arg.begins_with("mala_red="):
			var parts := arg.trim_prefix("mala_red=").split(",")
			GameData.net().combat.debug_delay = parts[0].to_float() / 1000.0
			GameData.net().combat.debug_loss = parts[1].to_float() / 100.0 if parts.size() > 1 else 0.0


func _process(delta: float) -> void:
	if _bot_seconds <= 0.0 or world.zone == null or world.ui == null:
		return
	_bot_time += delta
	_bot_step -= delta
	var p := world.player
	var town := String(GameData.act.get("town", "campamento"))
	if _bot_time < 0.5:
		return
	if world.ui.cutscene.visible:
		world.ui.cutscene.call("_finish")
	if world.ui.dialogue_box.visible:
		world.ui.dialogue_box.close()
	get_tree().paused = false
	world.set("_since_save", -9999.0)   # la prueba no guarda nada
	if world.zone.id != town and world.zone.id != Ladder.ZONE_ID:
		world.character.flags["tutorial_step"] = 99
		world.character.flags["tutorial_seen_done"] = true
		world.character.flags["llegada_campamento_vista"] = true
		world.character.level = maxi(world.character.level, 6)
		world.travel_to(town, "")
		return
	Gamepad.active = true   # apunta al enemigo más cercano
	if session.is_host():
		p.invulnerable = true
		if not _bot_opened and world.zone.id == town and (session.player_count() >= 2 or _bot_time > 10.0):
			_bot_opened = true
			world.enemies.enemy_killed.connect(func(_r: int, _xp: int, _pos: Vector2, _type: String) -> void: _bot_report["kills"] += 1)
			world.open_waves()
		for id in puppets:   # que el invitado aguante toda la prueba
			var other: Player = puppets[id]
			if is_instance_valid(other) and other.life < other.max_life() * 0.3:
				other.life = other.max_life() * 0.6
		_bot_report["wave"] = int(world.get("_waves").get("wave", 0))
	else:
		_bot_report["in_arena"] = _bot_report["in_arena"] or world.remote_guest
		if world.remote_guest:
			_bot_report["mirror_max"] = maxi(int(_bot_report["mirror_max"]), world.enemies.count())
			_bot_report["min_life"] = minf(float(_bot_report["min_life"]), p.life / p.max_life())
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
	if _bot_shot != "" and _bot_time >= _bot_seconds - 2.5:
		# Una captura de esta ventana en plena pelea (`captura=nombre`).
		var dir := "user://capturas"
		DirAccess.make_dir_recursive_absolute(dir)
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [dir, _bot_shot, "anfitrion" if session.is_host() else "invitado"])
		_bot_shot = ""
	if _bot_time >= _bot_seconds:
		_bot_seconds = 0.0
		var out := stats.duplicate()
		out.merge(_bot_report)
		out["players"] = session.player_count()
		out["level"] = world.character.level
		out["exp"] = world.character.experience
		if session.is_host():
			out["puppets"] = puppets.size()
			out["puppet_kills"] = 0
			for m in world.members:
				if not m.local:
					out["puppet_kills"] += m.kills
			out["kbps"] = snappedf(combat.bytes_per_second() / 1024.0, 0.1)
			out["attendees"] = combat.attendees.size()
		else:
			out["snaps"] = combat.snaps_received
			out["ground"] = world.loot.drops.size()
		print("PRUEBA_RED %s %s" % ["anfitrion" if session.is_host() else "invitado", JSON.stringify(out)])
		get_tree().quit()
