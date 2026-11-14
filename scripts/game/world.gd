class_name World
extends Node2D
## Escena de juego: la zona actual del acto (Zone), jugador, enemigos, botín,
## habilidades y UI. Viaja entre zonas por las salidas y por waypoints; al
## morir se reaparece en el campamento. Juega con GameData.current_character y
## lo guarda automáticamente. Ejecutada sola (F6) usa un personaje temporal.
## Teclas de depuración: F1 +30 enemigos, F2 limpiar, F3 jefe único,
## F4 soltar botín de prueba, R reaparecer.

const PLAYER_SCENE := preload("res://scenes/game/player.tscn")
## Clase del personaje temporal al ejecutar esta escena sola.
const DEV_CLASS := &"guerrero"
const RARITY_BY_NAME := {"normal": Rarity.Item.NORMAL, "magic": Rarity.Item.MAGIC, "rare": Rarity.Item.RARE,
	"ultra_rare": Rarity.Item.ULTRA_RARE, "unique": Rarity.Item.UNIQUE, "set": Rarity.Item.SET}
## Tras un cambio (nivel, objetos, pasivas), se guarda como mucho cada X segundos.
const AUTOSAVE_DELAY := 5.0
## Y, aunque no cambie nada, cada X segundos (para el tiempo jugado).
const AUTOSAVE_INTERVAL := 60.0

var character: CharacterData
var player: Player
var enemies: EnemyManager
var loot: LootManager
var skills: SkillController
var zone: Zone
var item_generator: ItemGenerator
var ui: GameUI
## Filtro de pixel art del mundo (debajo de la interfaz).
var post: WorldPost
var peers: PeerAvatars
var big_fx: BigFx
var quests: QuestLog

var _dirty := false
var _since_save := 0.0
var _boss_alive := false
## Fases de jefe ya iniciadas en esta zona (la música acelera con cada una).
var _boss_phase := 0
## Visita en curso a la zona, para la telemetría local (Telemetry).
var _visit: Dictionary = {}
## Cuándo apareció el jefe de la zona (play_time), para su récord de tiempo.
var _boss_started := 0.0
## Banco de oleadas en curso (Ladder): {wave, ids, next_in, time, base_level}.
var _waves: Dictionary = {}
## Prueba de estrés en curso: {def, wave, total, ids, next_in, rewards}.
var _challenge: Dictionary = {}
## Recompensas ya enseñadas por prueba (para no cambiarlas al volver a mirar).
var _challenge_previews: Dictionary = {}
## Subjefe de los gemelos: {ids, turn, timer, swap, flag}.
var _twins: Dictionary = {}
var _immune_warning := 0.0
## Alijo de la cuenta (compartido por todos los personajes).
var stash: Stash
## Mercancía de Nacho y el nivel para el que se generó.
var _shop_stock: Array[Item] = []
## Cajas que Nacho ha sacado desde que entraste a la zona (cada una cuesta más).
var _shop_refreshes := 0
var _shop_level := 0
var _rng := RandomNumberGenerator.new()
## Los jugadores de la partida que están en esta zona (T255), el de este equipo primero.
## Los demás son, de momento, títeres: un `Player` sin teclado ni cámara que los enemigos
## persiguen y golpean como a cualquiera (sus habilidades y su botín llegan en T256-T257).
var players: Array[Player] = []


## Mete a otro jugador en la zona. Devuelve su `Player`.
func add_puppet(p_character: CharacterData, at: Vector2) -> Player:
	var other := PLAYER_SCENE.instantiate() as Player
	other.puppet = true
	other.name = "Titere%d" % players.size()
	var cam := other.get_node_or_null("Camera2D")
	if cam != null:
		other.remove_child(cam)   # la cámara es del jugador local
		cam.queue_free()
	add_child(other)
	other.setup(p_character, enemies)
	other.global_position = at
	players.append(other)
	enemies.add_player(other)
	# Sus habilidades son suyas (T256): su maná, sus enfriamientos, sus invocaciones.
	var theirs := SkillController.new()
	theirs.remote = true
	theirs.name = "Habilidades%d" % players.size()
	add_child(theirs)
	theirs.setup(other, enemies, p_character)
	theirs.spot_fixer = skills.spot_fixer
	_controllers[other] = theirs
	# Y lo demás que es suyo (T257): su racha, su informe, su botín.
	var member := PartyMember.new()
	member.player = other
	member.character = p_character
	member.skills = theirs
	member.rng.seed = Sim.derive()
	member.generator = ItemGenerator.new(GameData.items, Sim.derive())
	_begin_member_visit(member)
	members.append(member)
	theirs.skill_used.connect(func(_index: int) -> void: member.idle = 0.0)   # T267: lanzar también cuenta como jugar
	other.died.connect(_on_other_died.bind(member))
	_ensure_markers()
	_apply_party_difficulty()
	other.tree_exiting.connect(func() -> void:
		members.erase(member)
		_apply_party_difficulty.call_deferred()
		players.erase(other)
		enemies.remove_player(other)
		_controllers.erase(other)
		if is_instance_valid(theirs):
			enemies.drop_owner(theirs)
			theirs.queue_free())
	return other


## Las habilidades de cada jugador que no es el local: {Player: SkillController}.
var _controllers := {}
## Lo que es de cada jugador (T257): el local primero. Jugando solo, solo él.
var members: Array[PartyMember] = []
## A un jugador que no es el local le tocó botín (el anfitrión se lo entrega; con la red, T258).
signal loot_granted(member: PartyMember, drops: Array)
## La parte entera de una baja de un jugador que no es el local: experiencia y botín (T258b).
signal reward_granted(member: PartyMember, experience: int, drops: Array)
var net_link: WorldNet
## Estoy de invitado en el combate de otro (T258b): esta zona es la suya, los enemigos son un
## espejo de los del anfitrión y aquí no se simula ni se guarda nada de ella.
var remote_guest := false
var _remote_pending := false
var _forced_seed := -1
## T274: para cuántos jugadores hizo el anfitrión su zona (viaja con la semilla).
var _forced_players := 1
var _remote_return := ""


## Cuántos juegan ahora mismo en la sesión (1 sin sesión), para el mapa que se genera (T274).
func group_size() -> int:
	var net := GameData.net()
	return clampi(net.player_count(), 1, ZoneLayout.MAX_PLAYERS) if net != null and net.active() else 1


## Entro al banco de oleadas del anfitrión: la misma zona (`from`), con su nivel y su
## semilla. False si no tengo esa zona.
func enter_remote_arena(info: Dictionary) -> bool:
	var from := String(info.get("from", ""))
	if from == "" or not GameData.zones.has(from) or zone == null:
		return false
	var def := Ladder.build_arena(GameData.zones, int(info.get("level", 1)), zone.id, _rng, from)
	if def.is_empty():
		return false
	def["level"] = int(info.get("level", def["level"]))
	GameData.zones[Ladder.ZONE_ID] = def
	if not remote_guest:
		_remote_return = zone.id
	_remote_pending = true
	_forced_seed = int(info.get("seed", 0))
	_remote_mechanic = {}
	travel_to(Ladder.ZONE_ID, "")
	return true


## ¿Una zona de la historia a la que puede venir el grupo? Las generadas (T266) y las
## arenas de jefe (T268).
static func group_zone(def: Dictionary) -> bool:
	if def.is_empty() or bool(def.get("safe", false)):
		return false
	return boss_arena(def) or (def.get("enemies") is Dictionary and not def.has("boss") and ZoneLayout.applies_to(def))


static func boss_arena(def: Dictionary) -> bool:
	return def.get("boss") is Dictionary and not bool(def.get("safe", false))


## Entro en la zona de la historia donde está el anfitrión (T266): la misma zona, con su
## semilla y su mecánica, por la entrada que usó él. Los enemigos y los sucesos son un
## espejo de los suyos. False si no es una zona a la que se pueda ir en grupo.
func enter_remote_zone(info: Dictionary) -> bool:
	var id := String(info.get("zone", ""))
	if zone == null or id == Ladder.ZONE_ID or not group_zone(GameData.zones.get(id, {})):
		return false
	if not remote_guest:
		_remote_return = zone.id if zone.safe else GameData.town_for_zone(zone.id)
	_remote_pending = true
	_forced_seed = int(info.get("seed", 0))
	_forced_players = clampi(int(info.get("players", 1)), 1, ZoneLayout.MAX_PLAYERS)
	_remote_mechanic = (info.get("mechanic", {}) as Dictionary).duplicate() if info.get("mechanic") is Dictionary else {}
	# T267: ¿voy por la misma historia que el anfitrión (o ya pasé por aquí)? Si no, voy «por delante»: no me avanza nada.
	remote_ahead = not quests.reached(id, String(info.get("quest", "")), int(info.get("step", 0)))
	travel_to(id, String(info.get("entry", "")))
	return true


## Por dónde iba mi historia justo antes de entrar en esta zona ({quest, step}). Es lo que
## el anfitrión le cuenta a quien le sigue: quien iba a su par antes de entrar, va con él
## (al entrar, la misión del anfitrión puede haber avanzado ya un paso).
var story_before := {"quest": "", "step": 0}


## (Invitado) Estoy en una zona de la historia del anfitrión a la que yo aún no he llegado:
## aquí no avanzan mis misiones, ni se apuntan zonas o waypoints, ni veo sus escenas.
var remote_ahead := false


## (Invitado, T267) Veo una escena de la partida del anfitrión: solo se mira; lo que la
## escena cambia en la historia llega por las misiones compartidas. False si no se pudo.
func watch_cutscene(id: String, done := Callable()) -> bool:
	var data: Dictionary = GameData.cutscenes.get(id, {})
	if data.is_empty() or ui.cutscene.is_playing():
		return false
	player.stop_auto_move()
	Journal.mark_seen(character.flags, id)
	ui.play_cutscene(data, func() -> void:
		if done.is_valid():
			done.call())
	return true


## (Invitado) La mecánica de la zona del anfitrión, para que la mía sea la misma.
var _remote_mechanic := {}
## (Invitado) Lo que llevo explorado de cada zona del anfitrión, por «zona:semilla»: al
## volver a entrar, mi mapa sigue como lo dejé.
var _remote_maps := {}
var _remote_key := ""
## Por dónde entré a esta zona (el anfitrión se lo dice a quien le sigue).
var last_entry := ""


## A dónde vuelvo al salir del combate de otro.
func remote_return() -> String:
	return _remote_return if GameData.zones.has(_remote_return) else GameData.town_for_zone("")


## (Invitado) Mi parte de una baja, que decide el anfitrión: mi experiencia, y mi botín en
## mi suelo, con mi filtro.
func apply_reward(experience: int, drops: Array) -> void:
	if experience > 0:
		character.add_experience(experience)
		character.flags["stat_kills"] = int(character.flags.get("stat_kills", 0)) + 1
	for d in drops:
		var at: Vector2 = d["pos"] if (d["pos"] as Vector2).is_finite() else player.global_position
		match String(d["kind"]):
			"tokens":
				if int(d["amount"]) > 0:
					loot.drop_tokens(int(d["amount"]), zone.free_spot_near(at + Vector2(Sim.fx.randf_range(-24.0, 24.0), Sim.fx.randf_range(-16.0, 16.0))))
			"patch":
				if Crafting.NAMES.has(d["id"]):
					Crafting.add(character, d["id"])
					ui.hud.flash("+1 %s (mesa de crafteo de Mario)." % Crafting.NAMES[d["id"]].to_lower(), Crafting.COLORS[d["id"]])
			"item":
				var item := Item.from_dict(d["item"], GameData.items)
				if item != null:
					loot.drop_item(item, zone.free_spot_near(at + Vector2(Sim.fx.randf_range(-30.0, 30.0), Sim.fx.randf_range(-20.0, 20.0))))
	_mark_dirty()
var _markers: PartyMarkers


func member_of(who: Player) -> PartyMember:
	for m in members:
		if m.player == who:
			return m
	return null


func _add_local_member() -> void:
	var me := PartyMember.new()
	me.player = player
	me.character = character
	me.skills = skills
	me.local = true
	me.streak = _streak
	me.rng = _rng
	me.generator = item_generator
	members = [me]


## Los nombres y las barras de vida de los compañeros, sobre el mundo.
func _ensure_markers() -> void:
	if _markers == null:
		_markers = PartyMarkers.new()
		_markers.world = self
		_markers.z_index = 60
		add_child(_markers)


## Los compañeros en el minimapa (los del campamento los pone `peers`).
func party_marks() -> Array:
	var out: Array = []
	for m in members:
		if not m.local and is_instance_valid(m.player):
			out.append({"pos": m.player.global_position, "kind": "peer",
				"color": String(m.character.class_def.get("color", "2dd4bf")) if m.player.is_alive() else "6b7280"})
	return out


func _begin_member_visit(m: PartyMember) -> void:
	m.kills = 0
	m.deaths = 0
	m.experience = 0
	m.visit = {}
	if zone != null:
		m.visit = Telemetry.begin(m.character, enemies, zone.id, enemies.area_level)
		m.visit["start"] = character.play_time   # (el reloj de la partida es el del anfitrión)
		m.visit["own_damage"] = enemies.damage_of(m.player)


## El informe de la zona de un jugador (T257): lo suyo, no lo del grupo.
## {name, level, seconds, kills, deaths, experience, damage, dps, items, tokens}.
func member_report(m: PartyMember) -> Dictionary:
	var seconds := character.play_time - float(m.visit.get("start", character.play_time))
	var damage := enemies.damage_of(m.player) - float(m.visit.get("own_damage", 0.0))
	var combat := enemies.combat_time - float(m.visit.get("combat", enemies.combat_time))
	var got := m.loot_summary()
	return {"name": m.character.character_name, "level": m.character.level, "seconds": snappedf(seconds, 0.1),
		"kills": m.kills, "deaths": m.deaths, "experience": m.experience, "damage": roundi(damage),
		"dps": roundi(damage / combat) if combat > 1.0 else 0, "items": got["items"], "tokens": got["tokens"]}


## Cayó un compañero: es su muerte, no la mía (ni pantalla de muerte ni némesis).
func _on_other_died(m: PartyMember) -> void:
	m.deaths += 1
	m.character.flags["stat_deaths"] = int(m.character.flags.get("stat_deaths", 0)) + 1
	if is_instance_valid(m.skills):
		m.skills.clear_auras()
	ui.log_event("%s ha caído (core dump)." % m.character.character_name, Color("e0503a"))
	if bool(_waves.get("group", false)) and not bool(_waves.get("waiting", false)):
		_waves["death"] = CoopReport.dumbest(_waves.get("death", {}), m.character.character_name,
			enemies.last_hitter_by.get(m.player.get_instance_id(), {}), int(_waves["wave"]))


## La parte de una baja que es de un jugador que no es el local: su experiencia, sus
## cargas, su racha y **su** botín, tirado con sus dados (no cae en mi suelo).
func _kill_for_other(m: PartyMember, rarity: int, experience: int, pos: Vector2) -> void:
	var xp := m.earned_experience(experience, enemies.area_level, m.player == enemies.last_killer)   # T267: según su nivel y lo que juega
	m.character.add_experience(xp)
	m.experience += xp
	m.kills += 1
	m.character.flags["stat_kills"] = int(m.character.flags.get("stat_kills", 0)) + 1
	m.player.add_flask_charges(rarity)
	m.player.notify_kill()
	var n := m.streak.add_kill(character.play_time)
	var bonus := KillStreak.speed_bonus(n)
	if bonus > 0.0:
		m.character.add_timed_effect("racha", [Modifier.new(Stat.MOVEMENT_SPEED, Modifier.Type.INCREASED, bonus, [], "racha")] as Array[Modifier],
			KillStreak.WINDOW + 0.3)
	var got: Array = []
	var patch := Crafting.roll_drop(rarity, m.rng)
	if patch != "":
		got.append({"kind": "patch", "id": patch, "pos": pos})
	var coins := Economy.drop_amount(enemies.area_level, rarity, m.rng)
	if coins > 0:
		got.append({"kind": "tokens", "amount": coins, "pos": pos})
	var info: Dictionary = Rarity.ENEMY_INFO[rarity]
	var drop_mult := float(zone.def.get("drop_multiplier", 1.0)) * (1.0 + float(Difficulty.LOOT[Difficulty.current(m.character)]))
	for k in int(info["drop_count"]):
		if m.rng.randf() < float(info["drop_chance"]) * drop_mult:
			got.append({"kind": "item", "item": m.generator.roll_drop(enemies.area_level, info["item_rarity_bonus"]), "pos": pos})
	if m.rng.randf() < [0.004, 0.015, 0.06, 0.25][clampi(rarity, 0, 3)] * drop_mult:
		got.append({"kind": "item", "item": ExpansionChip.roll(enemies.area_level, m.rng), "pos": pos})
	if not got.is_empty():
		m.drops.append_array(got)
		loot_granted.emit(m, got)
	reward_granted.emit(m, xp, got)


## El controlador de habilidades de un jugador (el del local, `skills`).
func skills_of(who: Player) -> SkillController:
	return _controllers.get(who, skills) as SkillController


func remove_puppet(other: Player) -> void:
	if other != player and is_instance_valid(other):
		other.queue_free()


## En grupo el golpe no congela el tiempo: sacude la cámara estos píxeles.
const HITSTOP_SHARED_SHAKE := 2.5
## Hitstop: hasta cuándo no puede repetirse (ms) y la pausa mínima entre dos.
var _hitstop_ready_at := 0
const HITSTOP_GAP_MS := 250


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color("0b0a0e"))
	tree_exiting.connect(func() -> void: MusicPlayer.set_intensity(0))
	# Detector de cuelgues (escribe en user://logs/congelado.log si el juego se para).
	if not get_tree().process_frame.is_connected(FreezeWatch.beat):
		get_tree().process_frame.connect(FreezeWatch.beat)
	FreezeWatch.start()
	tree_exiting.connect(FreezeWatch.stop)
	character = GameData.current_character
	if character == null:
		character = GameData.create_character("Desarrollador", DEV_CLASS, CharacterAppearance.default(), false)
	GameData.activity_source = activity_text   # T264: lo que ven mis amigos
	# T254: todo el azar de la partida sale de la semilla de la sesión (la del anfitrión en
	# una partida en red; una al azar jugando solo).
	Sim.begin(GameData.net().session_seed if GameData.net().active() else 0)
	item_generator = ItemGenerator.new(GameData.items, Sim.derive())
	_rng.seed = Sim.derive()
	stash = Stash.load_from(CharacterSaves.stash_path(), GameData.items)   # cada espacio de guardado tiene el suyo
	ItemTransfer.stash = stash
	tree_exiting.connect(func() -> void: ItemTransfer.stash = null)
	character.leveled_up.connect(_on_leveled_up)
	character.board_leveled.connect(func(b: Motherboard) -> void:
		ui.hud.flash("%s sube a nivel %d." % [b.skill_def.get("name", "La placa"), b.level], Color("1ba29b")))
	character.inventory.changed.connect(_mark_dirty)
	character.tokens_changed.connect(func(_t: int) -> void: _mark_dirty())
	character.passives.changed.connect(_mark_dirty)
	character.stats_changed.connect(_mark_dirty)  # incluye cambio de ascendencia

	enemies = EnemyManager.new()
	add_child(enemies)
	player = PLAYER_SCENE.instantiate() as Player
	add_child(player)
	var numbers := DamageNumbers.new()   # números de daño (T97), encima de los enemigos
	numbers.enemies = enemies
	numbers.z_index = 50
	add_child(numbers)
	big_fx = BigFx.new()   # ráfagas de partículas de las explosiones y novas (T98)
	add_child(big_fx)
	player.setup(character, enemies)
	enemies.player = player
	players = [player]
	enemies.enemy_killed.connect(_on_enemy_killed)
	enemies.nemesis_killed.connect(_on_nemesis_killed)
	enemies.immune_hit.connect(_on_immune_hit)
	enemies.crit_dealt.connect(func() -> void:
		player.camera_shake(1.5, 0.06)
		Haptics.pulse("crit")
		hitstop(0.035))
	tree_exiting.connect(func() -> void:
		Engine.time_scale = 1.0
		MusicPlayer.set_combat(false))
	enemies.phase_started.connect(func(id: int, phase_name: String, text: String, color: Color) -> void:
		ui.hud.flash("%s\n%s" % [phase_name, text], color)
		Sfx.play("wave")
		_boss_phase += 1
		MusicPlayer.set_intensity(_boss_phase)
		if net_link != null:
			net_link.boss_event({"t": "phase", "name": phase_name, "text": text, "color": color.to_html(false), "index": _boss_phase})   # T268: la fase, para todos
		var bp: Dictionary = enemies.boss_phases.get(id, {})
		_boss_talk(id, int(bp.get("next", 0)) + 1))
	skills = SkillController.new()
	add_child(skills)
	skills.setup(player, enemies, character)
	skills.spot_fixer = func(p: Vector2) -> Vector2: return p if zone == null else zone.free_spot_near(p, 18.0)
	_add_local_member()
	net_link = WorldNet.new()   # el combate por la red (T258b)
	net_link.world = self
	net_link.name = "Red"
	add_child(net_link)
	# Después del jugador: reciben los clicks antes que él (recoger, hablar).
	loot = LootManager.new()
	loot.player = player
	loot.inventory = character.inventory
	add_child(loot)
	loot.picked_up.connect(_on_item_picked_up)
	loot.tokens_picked.connect(func(amount: int) -> void:
		character.add_tokens(amount)
		Sfx.play("coin", -8.0)
		_mark_dirty())
	# El botín solo cae donde se puede llegar a recogerlo.
	loot.placement_check = func(p: Vector2) -> bool: return zone == null or zone.is_walkable(p, 18.0)
	loot.spot_fixer = func(p: Vector2) -> Vector2: return p if zone == null else zone.free_spot_near(p, 24.0)
	loot.dropped.connect(func(item: Item) -> void:   # el botín que merece la pena, al registro (T128)
		if item.is_equipment() and item.rarity >= Rarity.Item.RARE:
			ui.log_event("Ha caído: %s" % item.display_name(), item.display_color())
			if enemies and enemies.impact and not loot.drops.is_empty():   # y bits entre corchetes (T172)
				enemies.impact.loot((loot.drops.back()["rect"] as Rect2).get_center(), item.display_color()))

	quests = QuestLog.new(character)
	quests.quest_started.connect(_on_quest_started)
	quests.quest_completed.connect(_on_quest_completed)

	post = WorldPost.new()
	post.player = player
	post.skills = skills
	big_fx.skills = skills
	post.enemies = enemies
	post.loot = loot
	add_child(post)
	# Los compañeros de la sesión en red (T250): se cuelgan de cada zona al entrar.
	peers = PeerAvatars.new()
	peers.presence = GameData.net().presence
	peers.local_pos = func() -> Vector2: return player.global_position   # mi propio bocadillo de gesto (T252)
	# T271: mis frases suenan con mi voz, y en combate el bocadillo sale sobre el títere del compañero.
	peers.local_voice = func() -> int: return int(CharacterAppearance.sanitize(character.appearance).get("voice", 0))
	peers.fallback_pos = func(id: int) -> Vector2:
		var other: Variant = net_link.puppets.get(id) if net_link != null else null
		return (other as Player).global_position if is_instance_valid(other) else Vector2.INF
	# Lo que enseño si un compañero quiere ver mi equipo: lo puesto y las placas con sus RAM.
	GameData.net().presence.inspect_provider = func() -> Dictionary:
		var inv: Dictionary = character.inventory.to_dict()
		return {"equipment": inv.get("equipment", {}), "boards": inv.get("boards", [])}
	ui = GameUI.new()
	ui.layer = 5   # encima del filtro de pixel art (capa 1)
	add_child(ui)
	ui.setup(player, enemies, character, loot, skills, quests)
	# T252: tocar a un compañero enseña su equipo; él y las señales salen en el minimapa.
	peers.peer_clicked.connect(ui.inspect_peer)
	ui.minimap.net_marks = func() -> Array: return peers.map_marks() + party_marks()
	ui.hud.use_target = touch_use_target   # botón táctil de usar (T134)
	ui.touch_controls.use_action = touch_use
	ui.respawn_requested.connect(func() -> void:
		if not player.is_alive():
			respawn())
	player.died.connect(_on_player_died)
	player.flask_used.connect(func(_i: int) -> void: _player_line("flask"))
	skills.not_enough_mana.connect(func() -> void: _player_line("no_mana"))
	ui.return_to_menu_requested.connect(_return_to_menu)
	ui.quit_requested.connect(_quit_game)
	ui.perf_test_requested.connect(_run_perf_test)
	ui.dialogue_action.connect(_on_dialogue_action)
	ui.shop_refresh_requested.connect(_refresh_shop)
	ui.waypoint_selected.connect(func(zone_id: String) -> void: travel_to(zone_id, "waypoint"))

	# Se vuelve a la última zona; los personajes de antes del acto, al campamento.
	var start_zone: String = character.flags.get("zone", GameData.act.get("town", "campamento"))
	if not GameData.zones.has(start_zone):
		start_zone = GameData.act.get("town", "campamento")
	_grant_town_waypoints(start_zone)
	travel_to(start_zone, "waypoint" if GameData.zones[start_zone].get("waypoint") != null else "")
	quests.start_auto()
	_grant_unlocks.call_deferred()   # personajes que ya pasaron esos niveles antes del cambio
	# Partidas cortas (T154): un objetivo a la vista al entrar.
	var goal := QuestLog.entry_goal(quests.short_goal(), zone.safe, enemies.count())
	if goal != "":
		ui.hud.flash.call_deferred(goal, UiStyle.ACCENT, ENTRY_GOAL_TIME)

	if character.flags.has("ascendancy_reset"):
		character.flags.erase("ascendancy_reset")
		ui.hud.flash.call_deferred("Las ascendencias ahora se eligen al nivel 20: tu elección se ha reiniciado.", UiStyle.ACCENT)
	if character.flags.has("ascendancy_removed"):
		character.flags.erase("ascendancy_removed")
		ui.hud.flash.call_deferred("Las ascendencias ahora son dos por clase: tu elección ya no existe, elige otra en el árbol (P).", UiStyle.ACCENT)
	if character.flags.has("ascendancy_refunded"):
		character.flags.erase("ascendancy_refunded")
		ui.hud.flash.call_deferred("Tu ascendencia tiene un árbol nuevo de 20 nodos: te devolvimos los puntos (P → medallón).", UiStyle.ACCENT)
	if character.flags.has("passives_refunded"):
		character.flags.erase("passives_refunded")
		ui.hud.flash.call_deferred("El árbol pasivo es nuevo: tienes %d puntos para repartir (P). Hasta que cierres el árbol, quitar nodos es gratis." % character.passive_points_available(), UiStyle.ACCENT)


## Segundos que se ve el objetivo al entrar (T154).
const ENTRY_GOAL_TIME := 6.0


## Voz del personaje (Barks): un quejido al bajar de LOW_LIFE_BARK de vida, como
## mucho cada LOW_LIFE_BARK_COOLDOWN segundos.
const LOW_LIFE_BARK := 0.3
const LOW_LIFE_BARK_COOLDOWN := 25.0
var _low_life_wait := 0.0
var _was_low := false


func _update_low_life_bark(delta: float) -> void:
	_low_life_wait = maxf(0.0, _low_life_wait - delta)
	var low := player.is_alive() and player.life < player.max_life() * LOW_LIFE_BARK
	if low and not _was_low and _low_life_wait <= 0.0:
		_low_life_wait = LOW_LIFE_BARK_COOLDOWN
		_player_line("low_life", "hurt")
	_was_low = low


## Lo que ya dijo cada jefe (T224): id del enemigo → {momento: true}.
var _boss_said := {}


## El jefe habla si le toca (al despertar, al entrar en la fase `phase` o con poca
## vida): su voz grabada y un subtítulo bajo su barra. Nunca durante una escena.
func _boss_talk(id: int, phase := 0) -> void:
	var i := enemies.index_of(id)
	if i == -1 or ui.cutscene.visible:
		return
	var types := EnemyManager.enemy_types()
	var boss_type := String((types[enemies.types[i]] as Dictionary).get("id", "")) if enemies.types[i] < types.size() else ""
	if not _boss_said.has(id):
		_boss_said[id] = {}
	var said: Dictionary = _boss_said[id]
	var moment := BossLines.due(boss_type, said, phase, enemies.lives[i] / enemies.max_lives[i])
	if moment == "":
		return
	said[moment] = true
	boss_says(boss_type, moment)
	if net_link != null:
		net_link.boss_event({"t": "say", "type": boss_type, "moment": moment})   # T268: sus frases, para todos


## Entrada de jefe (T103): su nombre y su pose, una vez por jefe. En grupo (T268) la ven
## todos cuando la ve el primero.
func show_boss_intro(id: int) -> void:
	var i := enemies.index_of(id)
	if i == -1 or _intro_shown.has(id):
		return
	_intro_shown[id] = true
	_sighted[id] = true
	if not BossIntro.enabled:
		return
	var intro := BossIntro.new()
	intro.boss_name = String(enemies.names[i])
	intro.region = enemies.sprite_region(i)
	intro.color = Rarity.enemy_color(enemies.rarities[i])
	add_child(intro)


var _intro_shown := {}


## El jefe dice una frase: su voz y el subtítulo bajo su barra.
func boss_says(boss_type: String, moment: String) -> void:
	if ui.cutscene.visible:
		return
	VoiceLines.play(BossLines.id_for(boss_type, moment))
	ui.hud.boss_say(BossLines.text_for(boss_type, moment))


## Empieza una fase del jefe en el juego del anfitrión (T268, de invitado).
func boss_phase_seen(phase_name: String, text: String, color: Color, index: int) -> void:
	ui.hud.flash("%s\n%s" % [phase_name, text], color)
	Sfx.play("wave")
	_boss_phase = maxi(_boss_phase, index)
	MusicPlayer.set_intensity(_boss_phase)


## Despertar y poca vida del jefe (las fases llegan con phase_started).
func _update_boss_talk() -> void:
	var info := enemies.boss_info()
	if info.is_empty() or player == null or remote_guest:   # (de invitado, lo que dice el jefe lo decide el anfitrión)
		return
	if (info["pos"] as Vector2).distance_to(player.global_position) > 1300.0 and float(info["frac"]) >= 0.999:
		return   # aún no ha despertado (como la barra del HUD)
	_boss_talk(int(info["id"]))


## Frase de combate con la voz del personaje (T223); sin audio, el murmullo de siempre.
func _player_line(moment: String, bark := "") -> void:
	var voice := int(CharacterAppearance.sanitize(character.appearance).get("voice", 0))
	if not PlayerLines.play(moment, voice) and bark != "":
		Barks.play(bark, player_voice_pitch())


## Tono de la voz del personaje según su complexión (más grave cuanto más ancho).
func player_voice_pitch() -> float:
	return [1.15, 1.0, 0.85][clampi(int(character.appearance.get("body", 1)), 0, 2)]


## Capa de batería de combate: entra con COMBAT_ON enemigos cerca (o un raro y
## media manada) y sale tras COMBAT_CALM segundos con menos de COMBAT_OFF.
const COMBAT_RANGE := 700.0
const COMBAT_ON := 15
const COMBAT_OFF := 6
const COMBAT_CALM := 4.0
var _combat_check := 0.0
var _combat_calm := 0.0


## Élites y jefes que ya se anunciaron con su aviso (por id; se vacía al cambiar de zona).
var _sighted := {}


func _update_combat_music(delta: float) -> void:
	_combat_check -= delta
	if _combat_check > 0.0:
		return
	_combat_check = 0.5
	if zone == null or zone.safe or _boss_phase > 0 or not player.is_alive():
		MusicPlayer.set_combat(false)
		return
	var near := 0
	var strong := false
	var pp := player.global_position
	for i in enemies.count():
		if enemies.positions[i].distance_to(pp) <= COMBAT_RANGE:
			near += 1
			strong = strong or enemies.rarities[i] >= Rarity.Enemy.ELITE
			# Aviso al ver por primera vez un élite o un jefe (T78).
			var sting := SoundMap.sighting_stinger(enemies.rarities[i])
			if sting != "" and not _sighted.has(enemies.ids[i]):
				_sighted[enemies.ids[i]] = true
				SoundMap.stinger(sting)
				if enemies.rarities[i] == Rarity.Enemy.UNIQUE:
					show_boss_intro(enemies.ids[i])
					if net_link != null:
						net_link.boss_event({"t": "intro", "id": enemies.ids[i]})   # T268: la entrada, a la vez para todos
	if near >= COMBAT_ON or (strong and near >= COMBAT_ON / 2):
		_combat_calm = COMBAT_CALM
		MusicPlayer.set_combat(true)
		ui.quest_tracker.in_combat = true   # en el celular, el registro se pliega (T146)
	elif near < COMBAT_OFF:
		_combat_calm -= 0.5
		if _combat_calm <= 0.0:
			MusicPlayer.set_combat(false)
			ui.quest_tracker.in_combat = false


func _process__body(delta: float) -> void:
	character.play_time += delta
	_share_presence()
	if zone:   # el NPC con el que hablas gesticula (T103)
		zone.talking_npc = _talking_npc if ui.dialogue_box.visible else ""
	_update_combat_music(delta)
	_update_twins(delta)
	_update_challenge(delta)
	_check_expiring(delta)
	_update_waves(delta)
	_update_low_life_bark(delta)
	_update_boss_talk()
	_update_training_panel()
	if not _event_fights.is_empty():
		_update_event_fights()
	_immune_warning = maxf(0.0, _immune_warning - delta)
	_measure_fps(delta)
	if zone != null and not zone.encounters.is_empty() and player.is_alive() and zone.encounter_sighted(player.global_position) != -1:
		ui.hud.flash("Un nido: varias manadas juntas, con su élite.", Color("ffb347"), 2.5)   # (T286) el encuentro grande se anuncia
	_update_streak()
	_update_downed(delta)
	_update_boss_group(delta)
	if members.size() > 1:   # T267: quién está jugando y quién mirando
		for m in members:
			if is_instance_valid(m.player):
				m.tick_effort(delta, enemies.damage_of(m.player))
	_since_save += delta
	if (_dirty and _since_save >= AUTOSAVE_DELAY) or _since_save >= AUTOSAVE_INTERVAL:
		save_now()


## Límite de FPS automático (T144): una vez por partida, la media de FPS de
## FPS_SAMPLE segundos con pelea (10 enemigos o más); si va lento, 30 y un aviso.
const FPS_SAMPLE := 10.0
var _fps_time := 0.0
var _fps_frames := 0
var _fps_done := false


## Calidad automática (T281): avisa la primera vez que baja y si acaba pasando a 30 FPS.
var _adaptive_told := false


func _watch_quality(delta: float) -> void:
	var change := GraphicsQuality.watch(delta)
	if change == 2:
		ui.hud.flash("Esto va justo: 30 FPS para cuidar la batería (Pausa → Gráficos → FPS).", UiStyle.ACCENT)
	elif change == 1 and not _adaptive_told:
		_adaptive_told = true
		ui.hud.flash("Bajo un poco los efectos para ir fluido (Pausa → Gráficos → Calidad automática).", UiStyle.ACCENT, 3.0)


func _measure_fps(delta: float) -> void:
	if GraphicsQuality.adaptive_on:   # con la calidad automática, primero se quitan efectos (T281)
		_watch_quality(delta)
		return
	if _fps_done or not GameSettings.is_mobile() or GraphicsQuality.fps_choice() != -1 or enemies.count() < 10 or delta <= 0.0:
		return
	_fps_time += delta
	_fps_frames += 1
	if _fps_time < FPS_SAMPLE:
		return
	_fps_done = true
	if GraphicsQuality.auto_measured(_fps_frames / _fps_time):
		ui.hud.flash("Esto va justo: 30 FPS para cuidar la batería (Pausa → Gráficos → FPS).", UiStyle.ACCENT)

## Con una sesión en red abierta (T250), cuenta a los demás dónde estoy y cómo me veo.
## (El envío lo dosifica NetPresence; el aspecto solo viaja cuando cambia.)
func _share_presence() -> void:
	var session := GameData.net()
	if not session.active() or zone == null or player == null:
		return
	session.presence.set_local(zone.id, player.global_position, player.net_state()["facing"], player.net_state())
	session.presence.set_look(character.appearance, player.net_equipped(), String(character.class_def.get("color", "2dd4bf")))
	# Mi ficha en la lista de jugadores: el nivel y la zona pueden cambiar jugando.
	var me := GameData.net_identity()
	me["zone"] = zone.id   # donde estoy de verdad (de invitado en la zona de otro no es donde me quedé: T266)
	session.set_me(me)


## Cerrar la ventana también guarda. En el celular (T141), salir de la app (inicio,
## una llamada, apagar la pantalla) guarda y deja la pausa abierta para la vuelta.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_now()
	elif what == NOTIFICATION_APPLICATION_PAUSED or (what == NOTIFICATION_APPLICATION_FOCUS_OUT and GameSettings.is_mobile() and not background_ok):
		app_left()


## La app pasó a segundo plano: guardar y pausar (si no había ya algo encima).
## Las herramientas de prueba corren con la ventana oculta y sin foco (tools/fondo.ps1): con esto a
## true, perder el foco no pausa la partida (en un teléfono de verdad sigue pausando).
static var background_ok := false


const AWAY_GUARD := 8.0


func app_left() -> void:
	if character == null or ui == null:
		return
	save_now()
	GameData.auto_sync().run(false)   # T243: al salir de la app se sube lo guardado (sin traer nada a media partida)
	if (members.size() > 1 or remote_guest) and player and player.is_alive():
		# (T292) En grupo el mundo no se para: unos segundos a salvo y los demás lo saben.
		player.guard(AWAY_GUARD)
		GameData.net().presence.send_chat("(sale un momento de la app)")
	if not get_tree().paused and player and player.is_alive():
		ui.toggle_pause_menu()


func save_now() -> void:
	if ui and ui.world_map:
		ui.world_map.save_explored()
	GameData.save_character(character)
	if stash:
		stash.save()
	_dirty = false
	_since_save = 0.0


func _mark_dirty() -> void:
	_dirty = true


## Prueba de rendimiento (T277): como volver al menú, pero a PerfTest.
func _run_perf_test() -> void:
	_close_visit()
	save_now()
	GameData.net().presence.leave_world()
	Sfx.ambient("")
	get_tree().paused = false
	GameData.current_character = null
	get_tree().change_scene_to_file("res://scenes/game/perf_test.tscn")


func _return_to_menu() -> void:
	_close_visit()
	save_now()
	GameData.net().presence.leave_world()   # T251: los compañeros dejan de verme en el campamento
	Sfx.ambient("")
	get_tree().paused = false
	GameData.current_character = null
	get_tree().change_scene_to_file(GameData.MAIN_MENU_SCENE)


func _quit_game() -> void:
	_close_visit()
	save_now()
	get_tree().quit()


## Apunta la visita a la zona que termina (telemetría local) y, al cambiar de zona,
## enseña su informe si fue una zona de combate con algo que contar (T214).
func _close_visit(report := false) -> void:
	if zone and not _visit.is_empty():
		var record := Telemetry.finish(_visit, character, enemies)
		if members.size() > 1 and not record.is_empty():
			# En grupo, mi informe cuenta mi daño, no el de todos (T257).
			var mine := enemies.damage_of(player) - float(_visit.get("own_damage", 0.0))
			var combat := float(record.get("combat_seconds", 0.0))
			record["damage"] = roundi(mine)
			record["dps"] = roundi(mine / combat) if combat > 1.0 else 0
		Telemetry.write(record, character)
		if report and ui and ui.zone_report and ZoneReport.worth_showing(record, zone.safe):
			ui.zone_report.show_report(ZoneReport.lines(record, _visit, zone.zone_name, character.experience, character.level))
	_visit = {}


# --- Zonas ---

## Carga una zona y coloca al jugador en la entrada indicada ("" = la primera).
func travel_to(zone_id: String, entry := "") -> void:
	FreezeWatch.mark("viaje: " + zone_id)
	var def: Dictionary = GameData.zones.get(zone_id, {})
	if def.is_empty():
		push_error("Zona desconocida: %s" % zone_id)
		return
	if LoadingCard.enabled:
		# Pantalla de carga (T96): ilustración de la zona, su nombre y un consejo.
		var card := LoadingCard.new()
		card.zone_name = String(def.get("name", zone_id))
		card.subtitle = ("Acto %s  ·  " % def["act"] if def.has("act") else "") + ("Nivel de zona %d" % int(def.get("level", 1)))
		card.style = String(def.get("style", ""))
		add_child(card)
	story_before = quests.main_progress() if quests != null else {"quest": "", "step": 0}   # T267: por dónde iba al llegar
	if not _challenge.is_empty():
		_fail_challenge("Has salido de la zona: la prueba de estrés se cancela.")
	if not _waves.is_empty():
		_end_waves("Sales del banco de oleadas.")
	_close_visit(true)
	_shop_refreshes = 0
	if zone:
		if not remote_guest:   # (la zona de otro no se guarda aquí)
			_store_instance()   # antes de olvidar a los gemelos: no se guardan (ver _spawn_race_condition)
		elif _remote_key != "":
			_remote_maps[_remote_key] = ui.world_map.explored.duplicate()   # T266: mi mapa de la zona del anfitrión
			if _remote_maps.size() > 24:
				_remote_maps.erase(_remote_maps.keys()[0])
		if peers.get_parent() != null:
			peers.get_parent().remove_child(peers)   # los compañeros no se van con la zona vieja
		remove_child(zone)
		zone.queue_free()
	_twins = {}
	enemies.clear_all()
	loot.clear_all()
	# La instancia de la zona (T118): la misma si volvemos antes de que caduque.
	remote_guest = _remote_pending   # T258b: ¿esta zona es la del anfitrión?
	_remote_pending = false
	var saved: Dictionary = {} if remote_guest else instances.peek(zone_id, _now())
	zone = Zone.new()
	var zone_seed := int(saved["seed"]) if saved.has("seed") else Sim.randi() & 0x7fffffff
	# T274: el tamaño del grupo se fija al crear la zona (y se conserva con su instancia):
	# quien entra o sale a mitad no cambia el mapa.
	var zone_players := int(saved["players"]) if saved.has("seed") and saved.has("players") else group_size()
	if remote_guest and _forced_seed >= 0:
		zone_seed = _forced_seed
		zone_players = _forced_players
	_forced_seed = -1
	_forced_players = 1
	last_entry = entry
	zone.setup(def, player, character, quests, zone_seed, zone_players)
	_remote_key = "%s:%d" % [zone_id, zone_seed] if remote_guest and zone_id != Ladder.ZONE_ID else ""
	if _remote_key != "" and not _remote_mechanic.is_empty():
		# T266: la mecánica es la que le salió al anfitrión (la mía dependería de mi historial).
		zone.mechanic = {"main": String(_remote_mechanic.get("main", "")), "minor": String(_remote_mechanic.get("minor", "")), "fixed": bool(zone.mechanic.get("fixed", false))}
	_remote_mechanic = {}
	add_child(zone)
	move_child(zone, 0)  # debajo de todo lo demás
	# T250: en los campamentos (sin enemigos) se ve a los compañeros de la sesión, dentro
	# de la zona como los NPC. En las de combate, todavía cada juego tiene su instancia.
	peers.zone_id = zone_id
	# (En el combate, cada compañero es un títere con su personaje —también en la pantalla
	# del invitado, T259b—, no un dibujo de la presencia.)
	peers.enabled = GameData.is_town(zone_id)
	zone.add_child(peers)
	var emitters := AmbientEmitters.new()   # racks, goteo y viento que suenan cerca
	zone.add_child(emitters)
	emitters.setup(zone)
	var weather := Weather.new()   # lluvia de datos o niebla, según el estilo
	zone.add_child(weather)
	weather.setup(zone.style, zone, zone.layout.ambience if zone.layout else {})   # el tiempo de la instancia (T117)
	SoundMap.floor_style = zone.style   # pasos según el suelo (T77)
	_sighted.clear()
	_intro_shown.clear()
	boss_group.reset()
	group_attack = {}
	post.attach(self, zone)   # el pixelado justo después de la zona; la luz, encima
	post.set_style(zone.style, float(zone.layout.ambience.get("dark", 0.0)) if zone.layout else 0.0)   # apagón parcial (T117)
	zone.npc_interacted.connect(_on_npc_interacted)
	zone.events.triggered.connect(_on_zone_event)
	zone.events.resolved.connect(_on_zone_event_resolved)
	zone.events.exploded.connect(_on_logic_bomb_exploded)
	zone.events.gc_warning.connect(_on_gc_warning)
	zone.events.friday_wave.connect(_on_friday_wave)
	zone.events.hot_cache_hit.connect(_on_hot_cache_hit)
	zone.events.blackout_changed.connect(func(_e: Dictionary, frac: float) -> void: _apply_blackout(frac))
	zone.events.escort_wave.connect(func(e: Dictionary) -> void:
		ui.hud.flash("¡Emboscada en el camino! Despeja al proceso para que siga.", Color("ff6a5a"))
		_spawn_event_wave(e["walker"], 7, 0.3, 0.08, 240.0))
	zone.events.enemies = enemies
	if remote_guest:
		zone.events.events.clear()   # los sucesos de la zona los lleva el anfitrión: aquí, su espejo (T266)
		zone.events.mirror = true
	_event_fights.clear()
	zone.exit_reached.connect(_on_exit_reached)
	zone.quest_item_picked.connect(_on_quest_item_picked)
	zone.key_item_picked.connect(_on_key_item_picked)
	zone.lore_picked.connect(_on_lore_picked)
	zone.container_opened.connect(_on_container_opened)
	zone.challenge_touched.connect(_on_challenge_touched)
	zone.exit_blocked.connect(func(e: Dictionary) -> void: ui.hud.flash(zone.exit_blocked_reason(e), Color("e06c6c")))
	zone.waypoint_clicked.connect(func() -> void: ui.open_waypoints(zone.id, instances.times(_now()), instances.values("mechanic", _now())))
	zone.stash_clicked.connect(func() -> void: ui.open_stash(stash))
	zone.waypoint_touched.connect(_discover_waypoint)

	player.global_position = zone.entry_point(entry)
	player.stop_auto_move()
	_refresh_companion()
	var cam := player.get_node("Camera2D") as Camera2D
	cam.limit_left = int(zone.rect.position.x - 200)
	cam.limit_top = int(zone.rect.position.y - 200)
	cam.limit_right = int(zone.rect.end.x + 200)
	cam.limit_bottom = int(zone.rect.end.y + 200)
	player.apply_world_zoom()
	cam.reset_smoothing()

	var difficulty := Difficulty.current(character)
	enemies.difficulty = difficulty
	enemies.area_level = Difficulty.zone_level(character, zone.level, String(GameData.act_of_zone(zone.id).get("id", zone.def.get("act", ""))), zone.safe)
	enemies.forced_affixes = Incidents.forced_affixes(zone.def)
	var incident_mods := Incidents.player_mods(zone.def)
	if incident_mods.is_empty():
		character.remove_timed_effect("incident")
	else:
		character.set_timed_effect("incident", incident_mods)
	enemies.aggro_range = float(zone.def.get("aggro_range", EnemyManager.AGGRO_RANGE))
	enemies.bounds = zone.rect
	enemies.walk_clamp = zone.clamp_to_walkable
	enemies.obstacles.clear()
	for o in zone.obstacles:
		enemies.obstacles.append(Vector3(o["pos"].x, o["pos"].y, o["radius"]))
	# (T284) En las zonas generadas de la historia las manadas duermen hasta que te ven y pegan por turnos.
	enemies.crowd_rules = zone.layout != null and not zone.safe and not zone.def.has("boss") and not zone.def.has("incident") and not zone.def.has("waves_mode")
	if remote_guest:
		pass   # los enemigos llegan del anfitrión (NetCombat → espejo)
	elif zone.layout and saved.has("enemies"):
		# Instancia viva (T119): los que quedaban, donde estaban; los muertos no vuelven.
		enemies.restore(saved["enemies"])
		_spawn_race_condition()
		_boss_alive = false
	else:
		enemies.spawn_asleep = enemies.crowd_rules
		_spawn_zone_enemies()   # en la arena del jefe, siempre: vuelve a la fase 1 con toda la vida
		enemies.spawn_asleep = false
	_place_training_dummy()
	_visit = Telemetry.begin(character, enemies, zone.id, enemies.area_level)
	ZoneReport.begin(_visit, character)   # y lo que necesita el informe al salir (T214)
	_visit["own_damage"] = enemies.damage_of(player)
	skills.on_zone_changed()
	for m in members:   # T257: los compañeros llegan conmigo, con su visita nueva
		if not m.local and is_instance_valid(m.player):
			m.player.global_position = zone.free_spot_near(player.global_position + Vector2(60, 30))
			m.skills.on_zone_changed()
			m.drops.clear()
			_begin_member_visit(m)

	# T266: de invitado en una zona de la historia de otro no avanza nada mío (ni dónde me
	# quedé, ni zonas visitadas, ni misiones): lo de las misiones en grupo es T267.
	# T267: salvo que vaya por la misma historia que él (o ya hubiera pasado por aquí): entonces
	# la zona cuenta como visitada y mis misiones avanzan; dónde me quedé sigue siendo mi campamento.
	var visiting := _remote_key != ""
	var ahead := visiting and remote_ahead
	if not visiting:
		character.flags["zone"] = zone.id
	if not ahead:
		var visited: Array = character.flags.get("visited", [])   # para los nombres del mapa de waypoints (T126)
		if not visited.has(zone.id):
			visited.append(zone.id)
			character.flags["visited"] = visited
	if zone.safe and zone.has_waypoint:
		_discover_waypoint()   # el del campamento, al entrar (T112)
	_check_achievements()
	ui.on_zone_changed(zone)
	if not saved.is_empty() and (zone.layout or zone.def.has("boss")):
		_restore_instance(saved)
	if visiting and _remote_maps.has(_remote_key):
		var mine: PackedByteArray = _remote_maps[_remote_key]
		if mine.size() == ui.world_map.explored.size():
			ui.world_map.explored = mine.duplicate()
			ui.world_map.queue_redraw()
	_announce_mechanic()
	if not ahead:
		quests.notify_zone(zone.id)
	_mark_dirty()
	Sfx.ambient(String(zone.def.get("style", "ruins")))
	Sfx.play("portal", -8.0)
	_boss_phase = 0
	_boss_said.clear()   # en cada zona los jefes vuelven a hablar (T224)
	MusicPlayer.set_intensity(0)
	MusicPlayer.play_zone(String(zone.def.get("incident", {}).get("from", zone.id)))   # el incidente suena como su zona
	_check_zone_cutscene.call_deferred()
	if net_link != null:
		net_link.on_zone_changed()


## Instancias que duran 10 minutos (T118, ZoneInstances): solo las zonas generadas.
var instances := ZoneInstances.new()
## Aviso 1 min antes de que caduque una instancia con botín en el suelo (T128).
const EXPIRY_WARNING := 60.0
var _expiry_warned := {}   # "zona@salida" -> true (una vez por instancia)
var _expiry_check := 0.0


func _check_expiring(delta: float) -> void:
	_expiry_check -= delta
	if _expiry_check > 0.0:
		return
	_expiry_check = 1.0
	for row in instances.expiring(_now(), EXPIRY_WARNING):
		var key := "%s@%d" % [row[0], int(row[2])]
		if _expiry_warned.has(key) or (zone and zone.id == row[0]):
			continue
		_expiry_warned[key] = true
		var zname := String(GameData.zones.get(row[0], {}).get("name", row[0]))
		ui.hud.flash("Lo que dejaste en %s se pierde en %s. Vuelve por waypoint si lo quieres." % [zname, ZoneInstances.clock(float(row[1]))], Color("ff9a4a"))
		ui.log_event("%s caduca en %s (con botín en el suelo)" % [zname, ZoneInstances.clock(float(row[1]))], Color("ff9a4a"))


## Reloj de las instancias: segundos desde que se abrió el juego (corre también en pausa).
func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Al salir de una zona generada: su semilla, el botín y los tokens del suelo, las
## cajas abiertas, lo explorado del mapa, los enemigos vivos y los eventos (T119). De
## la arena del jefe solo el botín del suelo: el jefe vuelve entero (fase 1, toda la vida).
func _store_instance() -> void:
	if zone == null:
		return
	var boss_arena: bool = zone.def.has("boss") and zone.layout == null
	if zone.layout == null and not boss_arena:
		return
	var drops := []
	for d in loot.drops:
		var copy: Dictionary = d.duplicate()
		copy["age"] = 9.0   # al volver ya está en el suelo (sin el vuelo en arco)
		drops.append(copy)
	var opened := []
	for i in zone.containers.size():
		if zone.containers[i]["opened"]:
			opened.append(i)
	var coins := loot.coins.map(func(c: Dictionary) -> Dictionary: return c.duplicate())
	if boss_arena:
		instances.store(zone.id, {"drops": drops, "coins": coins}, _now())
		return
	var events := []
	for e in zone.events.events:
		var copy: Dictionary = e.duplicate(true)
		if copy["state"] == "active" and ZoneEvents.INTERRUPTIBLE.has(copy["kind"]):
			copy["state"] = "done"   # a medias: su pelea apuntaba a enemigos que ya no existirán con esos ids
		events.append(copy)
	instances.store(zone.id, {"seed": int(zone.def.get("_layout_seed", 0)), "players": zone.layout.players, "drops": drops, "coins": coins,
		"opened": opened, "explored": ui.world_map.explored.duplicate(),
		"enemies": enemies.snapshot(_twins.get("ids", [])), "events": events,
		"stains": zone.stains.duplicate(true),
		"mechanic": String(ZoneMechanics.info(String(zone.mechanic.get("main", ""))).get("name", ""))}, _now())


## Al volver a una instancia viva: lo que quedó en el suelo, las cajas abiertas y el mapa.
func _restore_instance(saved: Dictionary) -> void:
	for d in saved.get("drops", []):
		loot.drops.append(d.duplicate())
	for c in saved.get("coins", []):
		loot.coins.append(c.duplicate())
	loot.queue_redraw()
	for st in saved.get("stains", []):   # las manchas del suelo (T124)
		zone.stains.append((st as Dictionary).duplicate())
	if zone.get("_stain_layer"):
		(zone.get("_stain_layer") as CanvasItem).queue_redraw()   # su capa solo se redibuja al cambiar (T278)
	if saved.has("events"):
		zone.events.events.clear()
		for e in saved["events"]:
			zone.events.events.append((e as Dictionary).duplicate(true))
		zone.events.queue_redraw()
	for i in saved.get("opened", []):
		if int(i) < zone.containers.size():
			zone.containers[int(i)]["opened"] = true
			zone.containers[int(i)]["t"] = 99.0
	var explored: PackedByteArray = saved.get("explored", PackedByteArray())
	if explored.size() == ui.world_map.explored.size():
		for k in explored.size():
			ui.world_map.explored[k] = maxi(ui.world_map.explored[k], explored[k])
		ui.world_map.queue_redraw()


## Escena al entrar en la zona (una sola vez, según sus banderas). `cutscene_on_enter`
## puede ser una escena o una lista (T130: la llegada al campamento y la reunión del
## Acto I): se pone la primera que toque. `unless_flag` puede ser una lista.
func _check_zone_cutscene() -> void:
	if _remote_key != "":
		return   # de invitado, las escenas de la zona son del anfitrión (T267)
	var c := Zone.pick_entry_cutscene(zone.def.get("cutscene_on_enter"), character.flags)
	if c.is_empty():
		return
	if c.has("set_flag"):
		character.flags[c["set_flag"]] = true
	play_cutscene(c["id"])


# --- Escenas ---

func play_cutscene(id: String) -> void:
	var data: Dictionary = GameData.cutscenes.get(id, {})
	if data.is_empty():
		push_warning("Escena desconocida: %s" % id)
		return
	player.stop_auto_move()
	enemies.frozen = true
	Journal.mark_seen(character.flags, id)   # para el diario del egresado (T225)
	ui.play_cutscene(data, func() -> void: _on_cutscene_finished(data.get("on_finish", {})))
	if net_link != null:
		net_link.scene_started(id)   # T267: el grupo la ve a la vez


func _on_cutscene_finished(on_finish: Dictionary) -> void:
	enemies.frozen = false
	if net_link != null:
		net_link.scene_finished()
	if on_finish.has("set_flag"):
		character.flags[on_finish["set_flag"]] = true
		quests.refresh()
		_mark_dirty()
	if on_finish.has("travel"):
		var t: Dictionary = on_finish["travel"]
		travel_to(t.get("zone", ""), t.get("entry", ""))
	elif on_finish.has("cutscene"):   # una escena que sigue a otra (T130: los epílogos de los jefes)
		play_cutscene.call_deferred(String(on_finish["cutscene"]))


func _on_exit_reached(e: Dictionary) -> void:
	if _remote_key != "":
		# T266: de invitado, el grupo cambia de zona cuando pasa el anfitrión.
		ui.hud.flash("El grupo cambia de zona cuando pasa el anfitrión. Para irte por tu cuenta, usa un waypoint.", Color("c08aff"))
		return
	if e.has("cutscene"):
		play_cutscene(e["cutscene"])   # la escena decide a dónde se viaja
		return
	if e["target"] == "" or not GameData.zones.has(e["target"]):
		ui.hud.flash(e.get("message", "Esta salida todavía no lleva a ningún sitio."), Color("c08aff"))
		return
	travel_to.call_deferred(e["target"], e["entry"])


func _on_quest_item_picked(q: Dictionary) -> void:
	character.flags["item_" + String(q["id"])] = true
	ui.hud.flash("Objeto de misión: %s" % q["name"], UiStyle.ACCENT)
	quests.refresh()
	_mark_dirty()
	if q.has("cutscene"):
		play_cutscene(q["cutscene"])


## Logros (Achievements): al conseguir uno, aviso con su cosmético.
func _check_achievements() -> void:
	for def in Achievements.check(character):
		ui.hud.flash("¡Logro: %s! Premio: %s (Pausa → Logros y cosméticos)." % [def["name"], Achievements.COSMETICS[def["reward"][0]][def["reward"][1]]], Color("ffd24a"))
		Sfx.play("level_up", -6.0, 1.4)


## Incidente (Incidents): al azar, o el de un mapa (`map`: {zone, mods}). Usa el
## nivel del atlas (Atlas) para su dificultad y su botín.
func open_incident(map: Dictionary = {}) -> void:
	var def := Incidents.build(GameData.zones, character.level, GameData.town_for_zone(zone.id), _rng, -1,
		String(map.get("zone", "")), map.get("mods", []), Atlas.level_bonus(character), Atlas.loot_bonus(character))
	if def.is_empty():
		ui.hud.flash("No hay incidentes para tu nivel todavía.", Color("e0a060"))
		return
	GameData.zones[Incidents.ZONE_ID] = def
	travel_to(Incidents.ZONE_ID, "")
	ui.hud.flash("%s · nivel %d (+%d %% de botín)\n%s\nLimpia la zona para completarlo en el atlas." % [def["name"], int(def["level"]),
		roundi((float(def["drop_multiplier"]) - 1.0) * 100.0), Incidents.describe(def)], Color("ff8a5a"))


## Incidente limpio: se marca en el atlas, suelta un mapa y un botín extra.
func _check_incident_done() -> void:
	if zone == null or zone.id != Incidents.ZONE_ID or zone.def.get("incident_done", false) or enemies.count() > 0:
		return
	zone.def["incident_done"] = true
	var src := String(zone.def["incident"]["from"])
	var up := Atlas.mark_done(character, src)
	var m := Atlas.roll_map(GameData.zones, character.level, Atlas.tier(character), _rng)
	var got_map := not m.is_empty() and Atlas.add_map(character, m)
	for k in 3:
		loot.drop_item(item_generator.roll_drop(enemies.area_level, 2.0), zone.free_spot_near(player.global_position + Vector2.from_angle(TAU * k / 3.0) * 80.0))
	ui.hud.flash("Incidente resuelto. %s%s" % ["¡El atlas sube a nivel %d! " % Atlas.tier(character) if up else "",
		("Nuevo %s en el atlas." % m["name"]) if got_map else ""], Color("6fd36b"))
	Sfx.play("level_up", -4.0, 1.1)
	_mark_dirty()


## Mejoras del campamento (se abren al terminar cada acto): puesto de Aída,
## mesa de crafteo de Mario y antena de Rafa.
const CAMP_ANTENNA_SECONDS := 180.0
var _gear_stock: Array[Item] = []
var _gear_level := -1


## Mesa de Mario: el arma equipada sale con afijos nuevos (misma base, nivel y rareza).
func _reforge_weapon() -> void:
	var weapon: Item = character.inventory.equipped("weapon")
	if not Economy.can_reforge(weapon):
		ui.hud.flash("Mario: «Eso no se puede reforjar». Hace falta un arma mágica o rara equipada.", Color("e0a060"))
		return
	var cost := Economy.reforge_price(weapon)
	if not character.spend_tokens(cost):
		ui.hud.flash("Mario: «Son %d fichas. Yo también tengo que comer». Te faltan %d." % [cost, cost - character.tokens], Color("e0a060"))
		return
	var fresh := item_generator.generate(weapon.item_level, weapon.rarity, String(weapon.base.get("id", "")))
	character.inventory.set_equipped("weapon", fresh)
	character.recalculate()
	ui.hud.flash("Mario reforjó tu arma (%d fichas): %s." % [cost, fresh.display_name()], Color("8fe08a"))
	Sfx.play("coin")
	_mark_dirty()


## Muñeco de prácticas (T212): en los campamentos con `training_dummy` (su sitio), un
## servidor de pruebas para comparar placas y RAM sin salir; sus cifras, en el panel
## de arriba mientras estás cerca.
var training_dummy: TrainingDummy


func _place_training_dummy() -> void:
	if training_dummy:
		training_dummy.enemies = null   # que no se vuelva a poner en la zona nueva antes de irse
		training_dummy.queue_free()
		training_dummy = null
	ui.training_panel.dummy = null
	if not zone.def.get("training_dummy") is Array:
		return
	training_dummy = TrainingDummy.new()
	add_child(training_dummy)
	move_child(training_dummy, enemies.get_index() + 1)   # encima del candado, debajo del jugador
	training_dummy.setup(enemies, Zone._v(zone.def["training_dummy"]))
	ui.training_panel.dummy = training_dummy


func _update_training_panel() -> void:
	ui.training_panel.wanted = training_dummy != null and player.is_alive() \
		and player.global_position.distance_to(training_dummy.spot) <= TrainingDummy.PANEL_RANGE


## El acompañante (Companions): su bono y, en las zonas de combate, el que te sigue.
## En los campamentos se queda en su sitio como NPC.
var _companion_node: CompanionFollower


func _refresh_companion() -> void:
	Companions.apply(character)
	var id := Companions.current(character)
	var want := id != "" and zone != null and not zone.safe
	if _companion_node and (not want or _companion_node.npc_id != id):
		_companion_node.queue_free()
		_companion_node = null
	if want and _companion_node == null:
		_companion_node = CompanionFollower.new()
		add_child(_companion_node)
		_companion_node.setup(player, id)


func _on_lore_picked(n: Dictionary) -> void:
	if not LoreNotes.mark_found(character, String(n["id"])):
		return
	ui.hud.flash("%s encontrado: «%s» (%d/%d). Léelo en Pausa → Archivos encontrados." % [LoreNotes.KIND_NAMES.get(n["kind"], "Archivo"),
		n["title"], LoreNotes.found_ids(character).size(), LoreNotes.all().size()], LoreNotes.KIND_COLORS.get(n["kind"], UiStyle.ACCENT))
	Sfx.play("pickup")
	_mark_dirty()


func _on_key_item_picked(k: Dictionary) -> void:
	var key := KeyItem.new(k["id"])
	if not character.inventory.add_item(key):
		ui.hud.flash("Bolsa llena: haz sitio para %s." % key.display_name())
		return
	character.flags["got_key_" + String(k["id"])] = true
	ui.hud.flash("Objeto clave: %s. %s" % [key.display_name(), key.description()], KeyItem.COLOR)
	_mark_dirty()


func _spawn_zone_enemies() -> void:
	var cfg: Dictionary = zone.def.get("enemies", {}) if zone.def.get("enemies") is Dictionary else {}
	var rng := RandomNumberGenerator.new()
	rng.seed = Sim.derive()   # (T254: de la semilla de la sesión, no del azar global)
	if not cfg.is_empty():
		var type_ids: Array = cfg.get("types", [])
		var size_range: Array = cfg.get("pack_size", [3, 6])
		# Zonas generadas (T117): el tema de la instancia decide qué tipo abunda y cuántos élites.
		var weights: Array[float] = zone.layout.type_weights if zone.layout else ([] as Array[float])
		var elite_chance := float(cfg.get("elite_chance", 0.0)) * (zone.layout.elite_mult if zone.layout else 1.0)
		# (T275) en los mapas anchos, más manadas: la misma densidad por superficie que antes.
		for center in zone.pack_centers(zone.scaled_packs(int(cfg.get("packs", 0))), rng, float(cfg.get("keep_away", 0.0))):
			var type := enemies.type_index_of(type_ids[ZoneLayout.pick_weighted(weights, type_ids.size(), rng)]) if not type_ids.is_empty() else -1
			var pack := rng.randi_range(int(size_range[0]), int(size_range[1]))
			var pack_ids: Array[int] = []
			for k in pack:
				var rarity := Rarity.Enemy.NORMAL
				if k == 0 and (rng.randf() < elite_chance or zone.is_encounter(center)):   # el encuentro (T286), siempre con un élite al frente
					rarity = Rarity.Enemy.ELITE
				elif rng.randf() < float(cfg.get("special_chance", 0.0)):
					rarity = Rarity.Enemy.SPECIAL
				var p := zone.free_spot_near(center + Vector2(rng.randf_range(-70, 70), rng.randf_range(-70, 70)))
				pack_ids.append(enemies.spawn(p, rarity, type))
			_assign_role(pack_ids, center, type, cfg, rng)
	_spawn_zone_specials()
	_boss_alive = false
	var boss: Dictionary = zone.def.get("boss", {}) if zone.def.get("boss") is Dictionary else {}
	if not boss.is_empty() and not character.flags.has(Difficulty.boss_flag(boss.get("complete_flag", "act1_complete"), Difficulty.current(character))):
		enemies.spawn(Zone._v(boss["pos"]), Rarity.Enemy.UNIQUE, enemies.type_index_of(boss.get("type", "daemon")),
			boss.get("name", ""), float(boss.get("life_mult", 1.0)), boss.get("abilities", []))
		enemies.set_phases(enemies.ids[enemies.ids.size() - 1], boss.get("phases", []))
		_boss_alive = true
		_boss_started = character.play_time


## Roles en las manadas (desde el nivel de zona 2): a veces un guardián, un
## sanador o un francotirador entre los normales, o un enjambre que se suma.
## La zona puede limitarlos con enemies.roles (lista) y role_chance.
const ROLE_CHANCE := 0.4
const SWARM_SIZE := 4
const ELITE_ROLE_CHANCE := 0.35


func _assign_role(pack_ids: Array[int], center: Vector2, type: int, cfg: Dictionary, rng: RandomNumberGenerator) -> void:
	if zone.level < 2 or rng.randf() >= float(cfg.get("role_chance", ROLE_CHANCE)):
		return
	var allowed: Array = cfg.get("roles", EnemyManager.ROLES)
	if allowed.is_empty():
		return
	var role := String(allowed[rng.randi_range(0, allowed.size() - 1)])
	if role == "swarm":
		for k in SWARM_SIZE:
			var p := zone.free_spot_near(center + Vector2.from_angle(TAU * k / SWARM_SIZE) * 90.0)
			enemies.set_role(enemies.spawn(p, Rarity.Enemy.NORMAL, type), "swarm")
		return
	# A veces el rol va al élite que encabeza la manada (con su rol en el nombre);
	# si no, a un normal.
	if rng.randf() < ELITE_ROLE_CHANCE:
		for id in pack_ids:
			var i := enemies.index_of(id)
			if i != -1 and enemies.rarities[i] == Rarity.Enemy.ELITE:
				enemies.set_role(id, role)
				return
	for id in pack_ids:
		var i := enemies.index_of(id)
		if i != -1 and enemies.rarities[i] != Rarity.Enemy.ELITE:
			enemies.set_role(id, role)
			return


## Némesis (Nemesis): el élite que te mató vuelve, con tu nombre y más fuerte.
func _spawn_nemesis() -> void:
	if zone.safe or zone.def.has("boss") or not zone.def.get("enemies") is Dictionary:
		return
	if not Nemesis.should_spawn(character, zone.id, String(GameData.act_of_zone(zone.id).get("id", "")), _rng.randf()):
		return
	var n := Nemesis.current(character)
	var r := zone.rect
	var p := zone.free_spot_near(Vector2(_rng.randf_range(r.position.x + r.size.x * 0.4, r.end.x - 200.0), _rng.randf_range(r.position.y + 200.0, r.end.y - 200.0)))
	var id := enemies.spawn(p, Rarity.Enemy.ELITE, enemies.type_index_of(String(n.get("type", "bug"))), Nemesis.title(character), Nemesis.life_mult(character),
		[], n.get("affixes", []))
	var i := enemies.index_of(id)
	if i != -1:
		enemies.traits[i]["nemesis"] = true
		enemies.damages[i] *= 1.0 + 0.15 * int(n.get("kills", 1))
	ui.hud.flash("Tu némesis está en esta zona: %s." % Nemesis.title(character), Color("e0503a"))


func _on_nemesis_killed(pos: Vector2) -> void:
	Nemesis.defeated(character)
	for k in 4:
		loot.drop_item(item_generator.roll_drop(enemies.area_level, 3.0 if k < 2 else 1.5), zone.free_spot_near(pos + Vector2.from_angle(TAU * k / 4.0) * 70.0))
	loot.drop_tokens(maxi(10, Economy.drop_amount(enemies.area_level, Rarity.Enemy.UNIQUE, _rng)), zone.free_spot_near(pos))
	ui.hud.flash("¡Venganza! Tu némesis cayó: botín de sobra.", Color("ffd24a"))
	Sfx.play("level_up", -4.0, 0.9)
	_mark_dirty()


## Subjefes, candados y enemigos raros definidos en la zona.
func _spawn_zone_specials() -> void:
	_spawn_nemesis()
	_spawn_race_condition()
	var mx: Dictionary = zone.def.get("mutex", {}) if zone.def.get("mutex") is Dictionary else {}
	if not mx.is_empty() and not character.flags.has(mx.get("flag", "")):
		for pos in mx.get("positions", []):
			enemies.spawn(Zone._v(pos), Rarity.Enemy.ELITE, enemies.type_index_of("mutex_lock"), "Candado Mutex")
	for r in zone.def.get("rare_spawns", []):
		if r.has("requires_flag") and not character.flags.has(r["requires_flag"]):
			continue
		if r.has("unless_flag") and character.flags.has(r["unless_flag"]):
			continue
		var rid := enemies.spawn(Zone._v(r["pos"]), Rarity.Enemy.UNIQUE, enemies.type_index_of(r["type"]), r.get("name", ""), float(r.get("life_mult", 1.0)))
		enemies.set_phases(rid, r.get("phases", []))   # subjefes raros con fases y barra


## Carrera Crítica: los dos gemelos (World los sigue por id en `_twins`, así que al
## volver a una instancia no se restauran: se crean de nuevo).
func _spawn_race_condition() -> void:
	var rc: Dictionary = zone.def.get("race_condition", {}) if zone.def.get("race_condition") is Dictionary else {}
	if not rc.is_empty() and not character.flags.has(rc.get("flag", "")):
		var p := Zone._v(rc["pos"])
		var names: Array = rc.get("names", ["Hilo Alfa", "Hilo Beta"])
		var t := enemies.type_index_of("hilo_gemelo")
		var a := enemies.spawn(p + Vector2(0, -90), Rarity.Enemy.UNIQUE, t, names[0], float(rc.get("life_mult", 4.0)))
		var b := enemies.spawn(p + Vector2(0, 90), Rarity.Enemy.UNIQUE, t, names[1], float(rc.get("life_mult", 4.0)))
		# Cada gemelo con sus fases (y su barra de jefe mientras pelea).
		enemies.set_phases(a, rc.get("phases", []))
		enemies.set_phases(b, rc.get("phases", []))
		enemies.set_immune(b, true)
		_twins = {"ids": [a, b], "names": names, "turn": 0, "timer": float(rc.get("swap", 4.0)),
			"swap": float(rc.get("swap", 4.0)), "flag": rc.get("flag", ""), "pos": p}


# --- Carrera Crítica: los gemelos se turnan la vulnerabilidad ---

func _update_twins(delta: float) -> void:
	if _twins.is_empty() or enemies.frozen:
		return
	var ids: Array = _twins["ids"]
	var alive := ids.filter(func(id: int) -> bool: return enemies.is_alive_id(id))
	if alive.is_empty():
		character.flags[_twins["flag"]] = true
		var p: Vector2 = _twins["pos"]
		for r in [Rarity.Item.UNIQUE, Rarity.Item.RARE, Rarity.Item.RARE]:
			loot.drop_item(item_generator.generate(enemies.area_level, r), zone.free_spot_near(p + Vector2(Sim.randf_range(-80, 80), Sim.randf_range(-60, 60))))
		ui.hud.flash("Carrera Crítica resuelta: ya no hay condición de carrera. La compuerta se abre.", UiStyle.ACCENT)
		_twins = {}
		quests.refresh()
		save_now()
		return
	if alive.size() == 1:
		enemies.set_immune(alive[0], false)   # sin rival, ya no hay turnos
		return
	_twins["timer"] -= delta
	if _twins["timer"] <= 0.0:
		_twins["timer"] = _twins["swap"]
		_twins["turn"] = 1 - int(_twins["turn"])
		for k in 2:
			enemies.set_immune(ids[k], k != int(_twins["turn"]))
		ui.hud.flash("¡Cambio de turno! Ahora es vulnerable: %s" % _twins["names"][_twins["turn"]], Color("8ab0e0"))


func _on_immune_hit(_pos: Vector2) -> void:
	if _immune_warning > 0.0 or _twins.is_empty():
		return
	_immune_warning = 2.5
	ui.hud.flash("¡Fuera de turno! Ese hilo es inmune: ataca a %s." % _twins["names"][_twins["turn"]], Color("8ab0e0"))


# --- Pruebas de estrés (oleadas) ---

func _on_challenge_touched(c: Dictionary) -> void:
	if not _challenge.is_empty() or ui.cutscene.is_playing():
		return
	if remote_guest:
		ui.hud.flash("La prueba de estrés la abre el anfitrión (y de momento, la pelea él).", Color("e0a060"))
		return
	if not _challenge_previews.has(c["id"]):
		_challenge_previews[c["id"]] = _make_challenge_rewards(c)
	var rewards: Array = _challenge_previews[c["id"]]
	player.stop_auto_move()
	for con in ui.challenge_panel.accepted.get_connections():
		ui.challenge_panel.accepted.disconnect(con["callable"])
	ui.challenge_panel.accepted.connect(func() -> void: _start_challenge(c, rewards), CONNECT_ONE_SHOT)
	ui.challenge_panel.open(c, rewards)


func _make_challenge_rewards(c: Dictionary) -> Array:
	var level := enemies.area_level + 2
	var result: Array = []
	for r in c.get("rewards", ["rare"]):
		match String(r):
			"ram":
				result.append(item_generator.generate_ram(level))
			"flask":
				var f := item_generator.generate_flask(level)
				if f:
					result.append(f)
			"board":
				result.append(item_generator.generate_motherboard(level, "", 5))
			_:
				result.append(item_generator.generate(level, RARITY_BY_NAME.get(r, Rarity.Item.RARE)))
	return result


func _start_challenge(c: Dictionary, rewards: Array) -> void:
	_challenge = {"def": c, "wave": 0, "total": int(c.get("waves", 4)), "ids": [], "next_in": 1.5, "rewards": rewards}
	zone.active_challenge = c
	ui.hud.flash("¡Prueba de estrés iniciada! Resiste %d oleadas." % _challenge["total"], Color("ff9a4a"))
	MusicPlayer.play_track(STRESS_TRACK, 1.0)


func _update_challenge(delta: float) -> void:
	if _challenge.is_empty() or enemies.frozen:
		return
	if not player.is_alive():
		_fail_challenge("Has caído: la prueba de estrés se reinicia. Puedes volver a intentarlo.")
		return
	var ids: Array = _challenge["ids"]
	_challenge["ids"] = ids.filter(func(id: int) -> bool: return enemies.is_alive_id(id))
	var left: int = _challenge["ids"].size()
	if left > 0:
		ui.set_wave_text("PRUEBA DE ESTRÉS · Oleada %d/%d · Enemigos: %d" % [_challenge["wave"], _challenge["total"], left])
		return
	if _challenge["wave"] >= _challenge["total"]:
		_complete_challenge()
		return
	_challenge["next_in"] -= delta
	ui.set_wave_text("PRUEBA DE ESTRÉS · Oleada %d/%d en %d…" % [_challenge["wave"] + 1, _challenge["total"], ceili(maxf(0.0, _challenge["next_in"]))])
	if _challenge["next_in"] <= 0.0:
		_challenge["wave"] += 1
		_challenge["next_in"] = 2.5
		_spawn_wave(_challenge["def"], _challenge["wave"], _challenge["total"])


func _spawn_wave(c: Dictionary, wave: int, total: int) -> void:
	var center: Vector2 = c["pos"]
	var types: Array = c.get("types", ["bug"])
	var count := 5 + wave * 3
	for k in count:
		var rarity := Rarity.Enemy.NORMAL
		if wave == total and k < 2:
			rarity = Rarity.Enemy.ELITE
		elif Sim.randf() < 0.1 + 0.06 * wave:
			rarity = Rarity.Enemy.SPECIAL
		var p := zone.free_spot_near(center + Vector2.from_angle(TAU * k / count + Sim.randf() * 0.3) * Sim.randf_range(280.0, 460.0))
		_challenge["ids"].append(enemies.spawn(p, rarity, enemies.type_index_of(types[Sim.randi() % types.size()])))
	ui.hud.flash("Oleada %d de %d" % [wave, total], Color("ff9a4a"))
	Sfx.play("wave")


func _complete_challenge() -> void:
	var c: Dictionary = _challenge["def"]
	var center: Vector2 = c["pos"]
	character.flags["challenge_done_" + String(c["id"])] = true
	character.flags["challenge_any_done"] = true
	for item: Item in _challenge["rewards"]:
		loot.drop_item(item, zone.free_spot_near(center + Vector2(Sim.randf_range(-60, 60), Sim.randf_range(40, 90))))
	# Botín adicional: más cuantas más oleadas.
	for k in 3 + int(_challenge["total"]):
		loot.drop_item(item_generator.roll_drop(enemies.area_level, 0.4), zone.free_spot_near(center + Vector2(Sim.randf_range(-120, 120), Sim.randf_range(-60, 120))))
	ui.hud.flash("¡Prueba de estrés superada! El servidor aguantó. Y tú también.", Color("6fd36b"))
	_challenge = {}
	_challenge_previews.erase(c["id"])
	zone.active_challenge = {}
	ui.set_wave_text("")
	_restore_zone_music()
	quests.refresh()
	save_now()


func _fail_challenge(message: String) -> void:
	_challenge = {}
	if zone:
		zone.active_challenge = {}
		_restore_zone_music()
	ui.set_wave_text("")
	ui.hud.flash(message, Color("e06c6c"))


## Música de las pruebas de estrés y del banco de oleadas (data/music.json → estres).
const STRESS_TRACK := "estres"


## Al acabar una prueba u oleadas: vuelve la música de la zona (la del incidente, la de su zona de origen).
func _restore_zone_music() -> void:
	if zone and MusicPlayer.current_track() == STRESS_TRACK:
		MusicPlayer.play_zone(String(zone.def.get("incident", zone.def.get("waves_mode", {})).get("from", zone.id)))


# --- Banco de oleadas sin fin y récords (Ladder) ---

func open_waves() -> void:
	var def := Ladder.build_arena(GameData.zones, character.level, GameData.town_for_zone(zone.id), _rng)
	if def.is_empty():
		ui.hud.flash("Todavía no hay ninguna zona para el banco de oleadas.", Color("e0a060"))
		return
	GameData.zones[Ladder.ZONE_ID] = def
	travel_to(Ladder.ZONE_ID, "")
	_waves = {"wave": 0, "ids": [], "next_in": 3.0, "time": 0.0, "base_level": enemies.area_level}
	MusicPlayer.play_track(STRESS_TRACK, 1.5)
	if GameData.net().is_host() and GameData.net().shared():
		# Incidente cooperativo (T260): sala de espera hasta que todos digan «Listo».
		_waves["group"] = true
		_waves["waiting"] = true
		_waves["ready"] = {}
		_waves["countdown"] = -1.0
		ui.hud.flash("%s\nIncidente cooperativo: las oleadas empiezan cuando estéis todos listos." % def["name"], Color("ff9a4a"))
		return
	var best := int(Ladder.personal(character).get("best_wave", 0))
	ui.hud.flash("%s\nOleadas sin fin: aguanta todo lo que puedas.%s" % [def["name"], " Tu récord: %d." % best if best > 0 else ""], Color("ff9a4a"))


# --- Incidente cooperativo (T260): sala de espera e informe de equipo ---

const LOBBY_COUNTDOWN := 3.0
## Acabó una partida de oleadas en grupo: las líneas de su informe (CoopReport).
signal team_report(lines: Array)


## Quiénes están en la sala: el anfitrión (1) y cada invitado que ya entró, por id de sesión.
func lobby_ids() -> Array:
	var out: Array = [1]
	if net_link != null:
		var guests := net_link.puppets.keys()
		guests.sort()
		out.append_array(guests)
	return out


## Un jugador dice que está listo (o que ya no). Manda el anfitrión.
func waves_ready(id: int, on: bool) -> void:
	if bool(_waves.get("waiting", false)):
		_waves["ready"][id] = on


## El anfitrión empieza sin esperar a nadie.
func waves_start_now() -> void:
	if bool(_waves.get("waiting", false)) and float(_waves["countdown"]) < 0.0:
		_waves["countdown"] = LOBBY_COUNTDOWN
		for id in lobby_ids():
			_waves["ready"][id] = true


## El botón «Listo» de este juego: el anfitrión lo apunta; el invitado se lo dice.
func lobby_ready(on: bool) -> void:
	if remote_guest:
		GameData.net().combat.send_ready(on)
	else:
		waves_ready(1, on)


## Lo que ven mis amigos que estoy haciendo (T264): «Incidente, oleada 12» o la zona.
func activity_text() -> String:
	var status: Dictionary = net_link.remote_lobby if remote_guest and net_link != null else waves_status()
	return Friends.activity(zone.zone_name if zone != null else "", int(status.get("wave", 0)), bool(status.get("waiting", false)))


## Cómo va el banco, para los invitados y para el texto de arriba.
func waves_status() -> Dictionary:
	if _waves.is_empty():
		return {}
	return {"waiting": bool(_waves.get("waiting", false)), "ready": (_waves.get("ready", {}) as Dictionary).duplicate(), "countdown": float(_waves.get("countdown", -1.0)),
		"wave": int(_waves["wave"]), "left": (_waves["ids"] as Array).size(), "clock": float(_waves["time"]), "next_in": float(_waves["next_in"])}


## Lo que enseña la sala de espera en este juego: {waiting, countdown, host, rows}.
func lobby_view() -> Dictionary:
	var session := GameData.net()
	var status: Dictionary = net_link.remote_lobby if remote_guest and net_link != null else waves_status()
	if status.is_empty() or not bool(status.get("waiting", false)):
		return {}
	var ready: Dictionary = status.get("ready", {})
	var ids: Array = lobby_ids() if not remote_guest else ready.keys()
	if remote_guest:
		ids.sort()
	var rows: Array = []
	for id in ids:
		rows.append({"name": String(session.roster.get(id, {}).get("name", "Jugador %d" % id)), "ready": bool(ready.get(id, false)), "me": id == session.my_id()})
	return {"waiting": true, "countdown": float(status.get("countdown", -1.0)), "host": not remote_guest, "rows": rows}


static func wave_text(status: Dictionary) -> String:
	var clock := Ladder.format_time(float(status.get("clock", 0.0)))
	if bool(status.get("waiting", false)):
		return "INCIDENTE COOPERATIVO · sala de espera"
	if int(status.get("left", 0)) > 0:
		return "OLEADAS · %d · Enemigos: %d · %s" % [int(status.get("wave", 0)), int(status["left"]), clock]
	return "OLEADAS · %d en %d… · %s" % [int(status.get("wave", 0)) + 1, ceili(maxf(0.0, float(status.get("next_in", 0.0)))), clock]


func _update_lobby(delta: float) -> void:
	ui.set_wave_text(wave_text(waves_status()))
	var ids := lobby_ids()
	var ready: Dictionary = _waves["ready"]
	for id in ready.keys():
		if not ids.has(id):
			ready.erase(id)   # se fue de la sala
	var all := true
	for id in ids:
		all = all and bool(ready.get(id, false))
	if not all:
		_waves["countdown"] = -1.0
		return
	if float(_waves["countdown"]) < 0.0:
		_waves["countdown"] = LOBBY_COUNTDOWN
		Sfx.play("ui_buy", -6.0, 1.2)
	_waves["countdown"] = float(_waves["countdown"]) - delta
	if float(_waves["countdown"]) <= 0.0:
		_begin_group_run()


func _begin_group_run() -> void:
	_waves["waiting"] = false
	_waves["countdown"] = -1.0
	_waves["next_in"] = 1.0
	_waves["time"] = 0.0
	_waves["my_deaths"] = 0
	_waves["death"] = {}
	_waves["kills0"] = int(character.flags.get("stat_kills", 0))
	var damage0 := {}
	for m in members:
		m.revives = 0
		m.deaths = 0
		m.kills = 0
		if is_instance_valid(m.player):
			damage0[m.player.get_instance_id()] = enemies.damage_of(m.player)
	_waves["damage0"] = damage0
	ui.hud.flash("¡Incidente abierto! %s" % PartyMember.difficulty_text(members.size()), Color("ff9a4a"))


## El informe de equipo al acabar (CoopReport) y la tabla local de equipos.
func _finish_group_run(done: int, seconds: float, reason: String, data: Dictionary) -> void:
	var players: Array = []
	var damage0: Dictionary = data.get("damage0", {})
	for m in members:
		if not is_instance_valid(m.player):
			continue
		players.append({"name": m.character.character_name, "revives": m.revives,
			"damage": enemies.damage_of(m.player) - float(damage0.get(m.player.get_instance_id(), 0.0)),
			"kills": int(character.flags.get("stat_kills", 0)) - int(data.get("kills0", 0)) if m.local else m.kills,
			"deaths": int(data.get("my_deaths", 0)) if m.local else m.deaths})
	var rank := 0
	if done > 0 and players.size() > 1:
		var teams := Ladder.load_team_board()
		rank = Ladder.submit_team(teams, Ladder.team_entry(players.map(func(p: Dictionary) -> String: return String(p["name"])), done, seconds))
		Ladder.save_team_board(teams)
	var lines := CoopReport.lines({"waves": done, "seconds": seconds, "reason": reason, "rank": rank, "players": players, "death": data.get("death", {})})
	show_team_report(lines)
	team_report.emit(lines)


## Enseña un informe de equipo (el mío o el que manda el anfitrión): en la consola de
## arriba y, para que no se pierda, en el registro.
func show_team_report(lines: Array) -> void:
	ui.zone_report.show_report(lines)
	for l in lines:
		ui.log_event(String(l[0]), Color("6fd36b") if l[1] == "ok" else (Color("e0503a") if l[1] == "fail" else UiStyle.MUTED))


func _update_waves(delta: float) -> void:
	if _waves.is_empty() or enemies.frozen or zone == null or zone.id != Ladder.ZONE_ID:
		return
	if bool(_waves.get("waiting", false)):
		_update_lobby(delta)
		return
	_waves["time"] += delta
	var ids: Array = _waves["ids"]
	_waves["ids"] = ids.filter(func(id: int) -> bool: return enemies.is_alive_id(id))
	var left: int = _waves["ids"].size()
	var clock := Ladder.format_time(_waves["time"])
	if left > 0:
		ui.set_wave_text("OLEADAS · %d · Enemigos: %d · %s" % [_waves["wave"], left, clock])
		return
	if _waves["wave"] > 0 and _waves.get("cleared", 0) < _waves["wave"]:
		_waves["cleared"] = _waves["wave"]
		if Ladder.wave_plan(_waves["wave"])["boss"]:   # botín por cada jefe de oleada
			for k in 2:
				loot.drop_item(item_generator.roll_drop(enemies.area_level, 1.0), zone.free_spot_near(player.global_position + Vector2.from_angle(PI * k) * 70.0))
	_waves["next_in"] -= delta
	ui.set_wave_text("OLEADAS · %d en %d… · %s" % [_waves["wave"] + 1, ceili(maxf(0.0, _waves["next_in"])), clock])
	if _waves["next_in"] <= 0.0:
		_waves["wave"] += 1
		_waves["next_in"] = 3.0
		_spawn_endless_wave(_waves["wave"])


func _spawn_endless_wave(wave: int) -> void:
	var plan := Ladder.wave_plan(wave)
	enemies.area_level = int(_waves["base_level"]) + int(plan["level_bonus"])
	var types: Array = zone.def.get("enemies", {}).get("types", [])
	var center := player.global_position
	var count := PartyMember.scaled_count(int(plan["count"]), members.size())   # T259: más enemigos en grupo (los élites, los mismos)
	for k in count:
		var rarity := Rarity.Enemy.NORMAL
		if k < int(plan["elites"]):
			rarity = Rarity.Enemy.ELITE
		elif _rng.randf() < float(plan["special_chance"]):
			rarity = Rarity.Enemy.SPECIAL
		var type := enemies.type_index_of(types[_rng.randi_range(0, types.size() - 1)]) if not types.is_empty() else -1
		var p := zone.free_spot_near(center + Vector2.from_angle(TAU * k / count + _rng.randf() * 0.3) * _rng.randf_range(300.0, 480.0))
		_waves["ids"].append(enemies.spawn(p, rarity, type))
	if plan["boss"]:
		var type := enemies.type_index_of(types[_rng.randi_range(0, types.size() - 1)]) if not types.is_empty() else -1
		_waves["ids"].append(enemies.spawn(zone.free_spot_near(center + Vector2(0, -360)), Rarity.Enemy.UNIQUE, type,
			"Jefe de oleada %d" % wave, Ladder.boss_life_mult(wave)))
	ui.hud.flash("Oleada %d%s" % [wave, " · ¡jefe de oleada!" if plan["boss"] else ""], Color("ff9a4a"))
	Sfx.play("wave")


## Fin de la partida de oleadas (caída o salida): récord personal y tabla local.
func _end_waves(reason: String) -> void:
	var done := int(_waves.get("cleared", 0))
	var seconds := float(_waves["time"])
	var was := _waves
	_waves = {}
	ui.set_wave_text("")
	_restore_zone_music()
	if bool(was.get("group", false)):
		# En grupo: informe y tabla de equipos; las marcas en grupo no van a las individuales (T247).
		if not bool(was.get("waiting", false)):
			_finish_group_run(done, seconds, reason, was)
		return
	if done <= 0:
		return
	var best := Ladder.record_waves(character, done, seconds)
	var board := Ladder.load_board()
	var rank := Ladder.submit_waves(board, Ladder.entry(character, done, seconds))
	Ladder.save_board(board)
	ui.hud.flash("%s %d oleadas en %s.%s%s" % [reason, done, Ladder.format_time(seconds), " ¡Récord personal!" if best else "",
		" Puesto %d en la tabla local." % rank if rank > 0 else ""], Color("ffd24a") if best else Color("ff9a4a"))
	_mark_dirty()


## Una prueba automática: nada de lo que pase aquí entra en los récords de este equipo.
var test_run := false


func _record_boss_time(boss_id: String, seconds: float) -> void:
	if test_run:
		return
	var best := Ladder.record_boss(character, boss_id, seconds)
	var board := Ladder.load_board()
	var rank := Ladder.submit_boss(board, boss_id, Ladder.entry(character, 0, seconds))
	Ladder.save_board(board)
	if best:
		ui.hud.flash("Récord contra este jefe: %s.%s" % [Ladder.format_time(seconds), " Puesto %d en la tabla local." % rank if rank > 0 else ""], Color("ffd24a"))


## Guardados de antes de T113: el waypoint de cada campamento alcanzado, aunque
## nunca se tocara (antes se volvía por los túneles).
func _grant_town_waypoints(start_zone: String) -> void:
	var found: Array = character.flags.get("waypoints", [])
	for town in Zone.reached_towns(GameData.acts, character.flags, String(GameData.act_of_zone(start_zone).get("id", ""))):
		if not found.has(town):
			found.append(town)
	character.flags["waypoints"] = found
	# Y las zonas de los actos terminados cuentan como visitadas (T126: su nombre en el mapa).
	var visited: Array = character.flags.get("visited", [])
	for a in GameData.acts:
		if character.flags.has(String(a.get("id", "")) + "_complete"):
			for z in a.get("zones", []):
				if not visited.has(z["id"]):
					visited.append(z["id"])
	character.flags["visited"] = visited


func _discover_waypoint() -> void:
	if _remote_key != "" and remote_ahead:
		return   # de invitado, por delante de mi historia, no se descubren waypoints (T267)
	var found: Array = character.flags.get("waypoints", [])
	if not found.has(zone.id):
		found.append(zone.id)
		character.flags["waypoints"] = found
		ui.hud.flash("Waypoint descubierto: %s. Ya puedes viajar aquí." % zone.zone_name, Color("5cd0ff"))
		ui.log_event("Waypoint descubierto: %s" % zone.zone_name, Color("5cd0ff"))
		_mark_dirty()


## En grupo, lo que se le dice a quien cae.
const DOWN_NOTE := "core dump · un compañero puede reanimarte quedándose 3 s a tu lado (tienes 30 s).\nO vuelve ya al campamento."


## ¿Queda algún compañero en pie (aparte de mí)?
func others_standing() -> bool:
	if remote_guest:
		for id in GameData.net().combat.player_states:
			if id != GameData.net().my_id() and bool(GameData.net().combat.player_states[id]["alive"]):
				return true
		return false
	for m in members:
		if not m.local and is_instance_valid(m.player) and m.player.is_alive():
			return true
	return false


## Pone la dificultad del grupo (T259): más vida a los enemigos que nazcan desde ahora.
func _apply_party_difficulty() -> void:
	if not is_inside_tree():
		return
	var n := members.size()
	var mult := PartyMember.life_mult(n)
	if is_equal_approx(mult, enemies.party_life_mult):
		return
	enemies.rescale_fresh_bosses(mult / enemies.party_life_mult)   # T268: el jefe que aún no ha recibido un golpe, con la vida del grupo
	enemies.party_life_mult = mult
	if ui != null and ui.hud != null:
		ui.hud.flash(PartyMember.difficulty_text(n) if n > 1 else "Vuelves a estar solo: los enemigos, como siempre.", Color("ff9a4a"))


## Los caídos (T259, manda quien simula): un compañero vivo a su lado los reanima; a los
## 30 s, o si cae todo el grupo, se acabó.
var _wiped := false


func _update_downed(delta: float) -> void:
	if members.size() <= 1 or remote_guest:
		return
	var standing := 0
	for m in members:
		if is_instance_valid(m.player) and m.player.is_alive():
			standing += 1
	for m in members:
		if not is_instance_valid(m.player):
			continue
		if m.player.is_alive():
			if m.down:
				m.stand_up()
			continue
		var helped := false
		for o in members:
			if o != m and is_instance_valid(o.player) and o.player.is_alive() and o.player.global_position.distance_to(m.player.global_position) <= PartyMember.REVIVE_RANGE:
				helped = true
		match m.tick_down(delta, helped):
			"revive":
				revive_member(m)
			"give_up":
				if m.local:
					respawn()
	if standing > 0:
		_wiped = false
	elif not _wiped:
		_wiped = true
		ui.log_event("Ha caído todo el grupo.", Color("e0503a"))
		if not _waves.is_empty():
			_end_waves("Cayó todo el grupo en el banco de oleadas.")
		elif zone != null and boss_arena(zone.def) and _boss_alive:
			reset_boss_arena.call_deferred()   # T268: la arena se reinicia para todos


# --- Jefes para un grupo (T268) ---

## Los ataques que el jefe solo hace contra un grupo (los lleva quien simula).
var boss_group := BossGroup.new()
## El ataque de grupo a la vista: {kind, left, total, players: [Player]} o vacío. Lo pinta
## PartyMarkers (en el anfitrión y en cada invitado).
var group_attack := {}
## Se reinició la arena del jefe (cayó todo el grupo).
signal arena_reset
## Empieza o estalla un ataque de grupo: `players`, a quién apunta.
signal group_attack_changed(kind: String, players: Array, total: float)


## Cayó todo el grupo ante el jefe: todos en pie en la entrada y el jefe, entero y en su
## primera fase. (En el anfitrión; los invitados se enteran por `arena_reset`.)
func reset_boss_arena() -> void:
	if zone == null or not boss_arena(zone.def):
		return
	enemies.clear_all()
	_boss_phase = 0
	_boss_said.clear()
	_sighted.clear()
	_intro_shown.clear()
	boss_group.reset()
	group_attack = {}
	MusicPlayer.set_intensity(0)
	_spawn_zone_enemies()
	var at := zone.entry_point(last_entry)
	for m in members:
		if not is_instance_valid(m.player):
			continue
		m.stand_up()
		m.player.refill()
		m.player._iframes = 2.0
		m.player.global_position = zone.free_spot_near(at + Vector2(46.0 * members.find(m), 20.0))
	_wiped = false
	ui.hide_death()
	ui.hud.flash("Cayó todo el grupo: la arena se reinicia. El jefe vuelve entero.", Color("e0503a"))
	Sfx.play("portal", -6.0)
	arena_reset.emit()


## (Invitado) El anfitrión reinició la arena: yo también vuelvo a la entrada, en pie.
func arena_reset_seen() -> void:
	_boss_phase = 0
	_sighted.clear()
	_intro_shown.clear()
	group_attack = {}
	MusicPlayer.set_intensity(0)
	player.refill()
	player.global_position = zone.free_spot_near(zone.entry_point(last_entry) + Vector2(46.0, 20.0))
	player.stop_auto_move()
	ui.hide_death()
	ui.hud.flash("Cayó todo el grupo: la arena se reinicia. El jefe vuelve entero.", Color("e0503a"))


## Los ataques de grupo del jefe: solo con dos o más jugadores, en su arena y con la pelea
## empezada.
func _update_boss_group(delta: float) -> void:
	if not group_attack.is_empty():
		group_attack["left"] = float(group_attack["left"]) - delta
		if float(group_attack["left"]) < -0.6:
			group_attack = {}
	if remote_guest or zone == null or members.size() < 2 or not _boss_alive or not boss_arena(zone.def) or enemies.frozen or not enemies.boss_engaged():
		if boss_group.kind != "" and not remote_guest:
			boss_group.reset()
			group_attack = {}
			group_attack_changed.emit("", [], 0.0)
		return
	var alive: Array = []
	var positions: Array = []
	var max_lives: Array = []
	for m in members:
		var ok := is_instance_valid(m.player)
		alive.append(ok and m.player.is_alive())
		positions.append(m.player.global_position if ok else Vector2.INF)
		max_lives.append(m.player.max_life() if ok else 1.0)
	match boss_group.tick(delta, alive, _rng):
		"start":
			var who: Array = []
			for t in boss_group.targets:
				who.append(members[t].player)
			show_group_attack(boss_group.kind, who, BossGroup.WARN)
			group_attack_changed.emit(boss_group.kind, who, BossGroup.WARN)
		"resolve":
			var kind := boss_group.kind
			var hits: Array = boss_group.resolve(positions, alive, max_lives)
			for k in members.size():
				if float(hits[k]) > 0.0 and is_instance_valid(members[k].player):
					members[k].player.take_damage(float(hits[k]))
			Sfx.play("wave", -2.0, 0.8)
			player.camera_shake(5.0, 0.2)
			group_attack["left"] = minf(float(group_attack.get("left", 0.0)), 0.0)
			group_attack["burst"] = true
			group_attack_changed.emit("burst:" + kind, [], 0.0)


## Enseña el aviso de un ataque de grupo (en el anfitrión y, cuando llega, en cada invitado).
func show_group_attack(kind: String, who: Array, total: float) -> void:
	group_attack = {"kind": kind, "left": total, "total": total, "players": who}
	var target_name := ""
	if kind == BossGroup.STACK and not who.is_empty() and is_instance_valid(who[0]):
		target_name = "ti" if who[0] == player else String((who[0] as Player).character.character_name)
	ui.hud.flash(BossGroup.announce(kind, target_name), Color(String(BossGroup.COLORS.get(kind, "ffffff"))), BossGroup.WARN)
	Sfx.play("aura_on", -2.0, 0.7)
	_ensure_markers()


## Un compañero levanta a un caído: vuelve con parte de la vida y un momento de respiro.
func revive_member(m: PartyMember) -> void:
	m.stand_up()
	# Se lo apunta quien estaba más cerca (para el informe de equipo, T260).
	var helper: PartyMember = null
	for o in members:
		if o != m and is_instance_valid(o.player) and o.player.is_alive() \
				and (helper == null or o.player.global_position.distance_to(m.player.global_position) < helper.player.global_position.distance_to(m.player.global_position)):
			helper = o
	if helper != null:
		helper.revives += 1
	m.player.life = m.player.max_life() * PartyMember.REVIVE_LIFE
	m.player._iframes = 1.5
	revived.emit(m)
	Sfx.play("heal", -6.0)
	if m.local:
		ui.hide_death()
		ui.hud.flash("Reinicio en caliente: un compañero te ha levantado.", Color("6fd36b"))
	else:
		ui.log_event("%s vuelve a estar en pie." % m.character.character_name, Color("6fd36b"))


## Un compañero levantó a `member` (T259).
signal revived(member: PartyMember)


func _on_player_died() -> void:
	skills.clear_auras()
	var in_group := members.size() > 1 or remote_guest
	if bool(_waves.get("group", false)) and not bool(_waves.get("waiting", false)):
		_waves["my_deaths"] = int(_waves.get("my_deaths", 0)) + 1
		_waves["death"] = CoopReport.dumbest(_waves.get("death", {}), character.character_name, enemies.last_hitter, int(_waves["wave"]))
	if not _waves.is_empty() and not (in_group and others_standing()):
		_end_waves("Caíste en el banco de oleadas.")
	character.flags["stat_deaths"] = int(character.flags.get("stat_deaths", 0)) + 1
	_player_line("death")
	ZoneReport.note_death(_visit, enemies.last_hitter)   # para «la muerte más tonta» del informe (T214)
	if zone and Nemesis.record(character, enemies.last_hitter, zone.id, String(GameData.act_of_zone(zone.id).get("id", "")), Time.get_ticks_msec()):
		ui.hud.flash("%s te recordará. Y tú a él: ahora es tu némesis." % Nemesis.current(character).get("name", "Ese élite"), Color("e0503a"))
	ui.show_death(DOWN_NOTE if in_group and others_standing() else "")
	_mark_dirty()


## Al reaparecer se vuelve al campamento (como en PoE, al último pueblo).
func respawn() -> void:
	player.refill()
	ui.hide_death()
	# (De invitado en el combate de otro, a mi campamento, no al del anfitrión: T258b.)
	travel_to(remote_return() if remote_guest else GameData.town_for_zone(zone.id if zone else ""), "waypoint")


## Botón de usar táctil (T134): alcance y, al mantenerlo, hasta dónde recoge todo.
const TOUCH_USE_RANGE := 160.0
const TOUCH_GATHER_RANGE := 320.0


## Lo que usaría el botón táctil: el objeto del suelo más raro cerca o, si no hay,
## un NPC, el waypoint, el alijo o un suceso. {kind, pos, text} o vacío.
func touch_use_target() -> Dictionary:
	if player == null or not player.is_alive() or zone == null:
		return {}
	var i := loot.best_near(player.global_position, TOUCH_USE_RANGE)
	if i != -1:
		return {"kind": "loot", "index": i, "pos": (loot.drops[i]["rect"] as Rect2).get_center(), "text": "Recoger",
			"item": loot.drops[i]["item"]}
	return zone.use_near(player.global_position, TOUCH_USE_RANGE)


## Tocar el botón: usa lo de touch_use_target. Mantenerlo (`all`): recoge todo lo
## visible cerca, de más raro a menos.
func touch_use(all: bool) -> void:
	var t := touch_use_target()
	if t.is_empty():
		return
	if t["kind"] == "loot":
		if all:
			loot.pick_all_near(player.global_position, TOUCH_GATHER_RANGE)
		else:
			loot.pick_index(int(t["index"]))
	else:
		zone.use(t)


func _unhandled_input(event: InputEvent) -> void:
	# Mando: A es contextual. Con un objeto, un NPC, el waypoint o el alijo cerca,
	# los usa; si no, es la habilidad 1 (SkillController la lee aparte).
	var pad := event as InputEventJoypadButton
	if pad and pad.pressed and pad.button_index == JOY_BUTTON_A and player.is_alive():
		if loot.pick_near(player.global_position, Gamepad.INTERACT_RANGE) or zone.interact_near(player.global_position, Gamepad.INTERACT_RANGE):
			Gamepad.block_skill_1()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed(&"debug_spawn_wave"):
		for k in 30:
			enemies.spawn(zone.free_spot_near(player.global_position + Vector2.from_angle(Sim.randf() * TAU) * Sim.randf_range(300, 600)),
				Rarity.Enemy.NORMAL)
	elif event.is_action_pressed(&"debug_clear_enemies"):
		enemies.clear_all()
	elif event.is_action_pressed(&"debug_spawn_boss"):
		enemies.spawn(zone.free_spot_near(player.global_position + Vector2(450, 0)), Rarity.Enemy.UNIQUE)
	elif event.is_action_pressed(&"debug_drop_items"):
		drop_test_loot()
	elif event.is_action_pressed(&"respawn") and not player.is_alive():
		respawn()


## Una muestra de cada rareza alrededor del jugador, para probar la UI.
func drop_test_loot() -> void:
	var item_level := enemies.area_level
	var rarities := [Rarity.Item.NORMAL, Rarity.Item.MAGIC, Rarity.Item.RARE, Rarity.Item.RARE,
		Rarity.Item.UNIQUE, Rarity.Item.SET, Rarity.Item.ULTRA_RARE]
	var items: Array[Item] = []
	for r in rarities:
		items.append(item_generator.generate(item_level, r))
	items.append(item_generator.generate_motherboard(item_level, "", 6))
	items.append(item_generator.generate_ram(item_level))
	items.append(item_generator.generate_ram(item_level))
	for i in items.size():
		var offset := Vector2.from_angle(TAU * i / items.size()) * 140.0
		loot.drop_item(items[i], player.global_position + offset)


# --- Eventos de zona (ZoneEvents) ---

## Peleas de evento en curso: {event, ids: Array[int], waves_left, reward}.
var _event_fights: Array[Dictionary] = []


func _on_zone_event(e: Dictionary) -> void:
	var p: Vector2 = e["pos"]
	match String(e["kind"]):
		"shrine":
			var info: Dictionary = ZoneEvents.SHRINES[e["shrine"]]
			if e["shrine"] == "overclock":
				for t in Charges.TYPES:
					for k in character.max_charges(t):
						character.gain_charge(t)
			else:
				var mods: Array[Modifier] = []
				for md in info["mods"]:
					mods.append(Modifier.from_dict(md, "shrine"))
				character.add_timed_effect("shrine:" + String(e["shrine"]), mods, ZoneEvents.SHRINE_SECONDS)
			ui.hud.flash(info["text"], Color(info["color"]))
			Sfx.play("aura_on", -2.0, 1.2)
		"cache":
			ui.hud.flash("¡Datos huérfanos! Sus dueños vienen a reclamarlos: aguanta dos oleadas.", Color("f2c14e"))
			Sfx.play("wave")
			_event_fights.append({"event": e, "ids": _spawn_event_wave(p, 9, 0.25, 0.0), "waves_left": 1, "reward": 3})
		"ambush":
			ui.hud.flash("¡Emboscada! Era un honeypot.", Color("ff6a5a"))
			Sfx.play("wave")
			var ids := _spawn_event_wave(player.global_position, 12, 0.2, 0.12, 320.0)
			_event_fights.append({"event": e, "ids": ids, "waves_left": 0, "reward": 1})
		"deploy":
			ui.hud.flash("Deploy fallido: dos procesos raros se escaparon a producción.", Color("ff6a5a"))
			Sfx.play("wave")
			var ids := _spawn_event_wave(p, 4, 0.0, 0.0)
			var cfg: Dictionary = zone.def.get("enemies", {})
			var types: Array = cfg.get("types", [])
			for k in 2:
				var t := enemies.type_index_of(types[Sim.randi() % types.size()]) if not types.is_empty() else -1
				ids.append(enemies.spawn(zone.free_spot_near(p + Vector2.from_angle(PI * k) * 90.0), Rarity.Enemy.ELITE, t))
			_event_fights.append({"event": e, "ids": ids, "waves_left": 0, "reward": 3})
		"bombs":
			ui.hud.flash("¡Bombas lógicas! Quédate junto a cada una para desactivarla antes de %d s." % int(ZoneEvents.BOMB_TIME), Color("ff9a3a"))
			Sfx.play("wave")
			_spawn_event_wave(p, 8, 0.25, 0.05, 260.0)
		"escort":
			ui.hud.flash("Un proceso perdido quiere llegar a su salida. Solo avanza si estás cerca y no hay enemigos a su lado.", Color("8ad8ff"))
			Sfx.play("aura_on", -4.0, 1.1)
		"ticket":
			e["ids"] = _mark_ticket_targets()
			ui.hud.flash("Ticket P1 abierto: %d élites marcados por la zona. Tienes %s." % [(e["ids"] as Array).size(), ZoneInstances.clock(ZoneEvents.TICKET_TIME)], Color("ff9a5a"))
			Sfx.play("wave", -2.0, 1.15)
		"merchant":
			var price := zone.events.merchant_price(e)
			if character.spend_tokens(price):
				e["state"] = "done"
				loot.drop_item(item_generator.roll_drop(enemies.area_level, 2.5), zone.free_spot_near(p + Vector2(0, 60)))
				ui.hud.flash("«Sin devoluciones.» Pagaste %d fichas: el objeto misterioso está en el suelo." % price, Color("f2c14e"))
				Sfx.play("coin")
			else:
				e["state"] = "ready"
				ui.hud.flash("«Vuelve cuando tengas %d fichas.» Te faltan %d." % [price, price - character.tokens], Color("e0a060"))


## Mecánica principal de la zona (T120): aviso con su nombre y su frase al entrar, y el
## consejo de primera vez. Si ya se completó en esta instancia, no se repite.
func _announce_mechanic() -> void:
	var main := String(zone.mechanic.get("main", ""))
	if main == "":
		return
	for e in zone.events.events:
		if e.get("main", false) and e["state"] == "done":
			return
	var m := ZoneMechanics.info(main)
	ui.hud.flash("%s — %s" % [m.get("name", main), m.get("text", "")], Color("ffd24a"))
	for e in zone.events.events:   # el apagón oscurece desde que entras (lo encendido de la instancia cuenta)
		if e["kind"] == "blackout" and e["state"] == "active":
			var lights: Array = e["lights"]
			_apply_blackout(float(lights.filter(func(l: Dictionary) -> bool: return l["lit"]).size()) / maxf(1.0, lights.size()))
	if ui.tips:
		ui.tips.show_tip("zone_mechanic")
		ui.tips.show_tip("mech_" + main)   # si la mecánica tiene consejo propio (T121)


## La principal salió bien: su recompensa del catálogo, además del botín del evento.
func _mechanic_reward(e: Dictionary) -> void:
	if not e.get("main", false):
		return
	var r: Dictionary = ZoneMechanics.info(String(e["kind"])).get("reward", {})
	var at: Vector2 = e.get("walker", e["pos"]) if e["kind"] == "escort" else e["pos"]
	var n := int(r.get("items", 0))
	for k in n:
		loot.drop_item(item_generator.roll_drop(enemies.area_level, float(r.get("rarity", 1.5))), zone.free_spot_near(at + Vector2.from_angle(TAU * k / maxf(1.0, n) + 0.5) * 110.0))
	if float(r.get("tokens_mult", 0.0)) > 0.0:
		loot.drop_tokens(int(Economy.drop_amount(enemies.area_level, Rarity.Enemy.ELITE, _rng) * float(r["tokens_mult"])), zone.free_spot_near(at + Vector2(0, 80)))
	ui.hud.flash("Mecánica completada: %s. Botín extra." % ZoneMechanics.info(String(e["kind"])).get("name", ""), Color("ffd24a"))
	ui.log_event("Mecánica completada en %s: %s" % [zone.zone_name, ZoneMechanics.info(String(e["kind"])).get("name", "")], Color("ffd24a"))


## Ticket urgente (T121): marca a unos élites repartidos por la zona, lejos de ti (con
## escolta). Sus ids van al evento para la cuenta atrás.
func _mark_ticket_targets() -> Array:
	var ids := []
	var cfg: Dictionary = zone.def.get("enemies", {})
	var types: Array = cfg.get("types", [])
	for center in zone.pack_centers(ZoneEvents.TICKET_MARKS, _rng):   # repartidos y lejos de entradas y salidas
		var t := enemies.type_index_of(types[_rng.randi_range(0, types.size() - 1)]) if not types.is_empty() else -1
		var id := enemies.spawn(center, Rarity.Enemy.ELITE, t)
		var i := enemies.index_of(id)
		enemies.names[i] = "[P1] " + enemies.names[i]
		ids.append(id)
		_spawn_event_wave(center, 3, 0.2, 0.0, 120.0)
	return ids


## Garbage Collector (T121): la alarma antes de cada barrido; la primera vez, qué hacer.
func _on_gc_warning(e: Dictionary) -> void:
	Sfx.play("aura_on", -2.0, 0.55)
	if int(e["sweeps"]) == 0:
		ui.hud.flash("El Garbage Collector va a pasar: apártate de la línea o esquívala. A los enemigos también los recoge.", ZoneEvents.GC_COLOR)


## Apagón del CPD (T121): la oscuridad de más mientras no estén todas las luces encendidas.
func _apply_blackout(lit_frac: float) -> void:
	var base := float(zone.layout.ambience.get("dark", 0.0)) if zone.layout else 0.0
	post.set_style(zone.style, base + ZoneEvents.BLACKOUT_DARK * (1.0 - lit_frac))
	if lit_frac > 0.0 and lit_frac < 1.0:
		Sfx.play("ui_open", -6.0, 1.4)


## Deploy de viernes (T122): entra una oleada por una salida.
func _on_friday_wave(e: Dictionary, at: Vector2) -> void:
	_spawn_event_wave(at, 8, 0.25, 0.06, 150.0)
	Sfx.play("wave", -3.0, 0.9)
	ui.hud.flash("Deploy %d de %d: llegan por la salida. Cierra el pipeline en su terminal." % [int(e["waves"]), ZoneEvents.FRIDAY_MAX_WAVES], Color("ff9a5a"))


## Caché caliente (T122): el bono de la baldosa, unos segundos.
func _on_hot_cache_hit(_e: Dictionary, buff: String) -> void:
	var info: Dictionary = ZoneEvents.HOT_CACHE_BUFFS[buff]
	var mods: Array[Modifier] = []
	for md in info["mods"]:
		mods.append(Modifier.from_dict(md, "hot_cache"))
	character.add_timed_effect("hot_cache:" + buff, mods, ZoneEvents.HOT_CACHE_SECONDS)
	ui.hud.flash("%s: %s (%d s)" % [info["name"], info["text"], int(ZoneEvents.HOT_CACHE_SECONDS)], Color(info["color"]))
	Sfx.play("aura_on", -4.0, 1.5)


const RESOLVED_TEXT := {
	"merge": ["Conflicto resuelto: las ramas se han mergeado (a golpes).", ""],
	"friday": ["Pipeline cerrado. Nadie más despliega en viernes.", ""],
	"hot_cache": ["La caché se enfrió: rendimiento extraído.", ""],
	"bombs": ["¡Bombas desactivadas!", "Las bombas lógicas estallaron. Algo se salvó entre los escombros."],
	"escort": ["El proceso llegó a su salida: exit code 0.", ""],
	"gc": ["El Garbage Collector terminó su pasada. Memoria liberada... y botín.", ""],
	"blackout": ["Luces de emergencia encendidas: el CPD vuelve a verse.", ""],
	"ticket": ["Ticket P1 resuelto antes del SLA.", "Ticket cerrado como «won't fix». Los marcados se quedan sin su etiqueta."],
}


## Una mecánica con objetivo terminó (bombas, escolta, GC, apagón, ticket): buen botín
## si salió bien, un consuelo si no.
func _on_zone_event_resolved(e: Dictionary, success: bool) -> void:
	var at: Vector2 = e.get("walker", e["pos"]) if e["kind"] == "escort" else (player.global_position if ZoneEvents.ZONE_WIDE.has(e["kind"]) else e["pos"])
	var count := 3 if success else 1
	for k in count:
		loot.drop_item(item_generator.roll_drop(enemies.area_level, 1.5 if success and k == 0 else 0.5), zone.free_spot_near(at + Vector2.from_angle(TAU * k / count) * 70.0))
	var texts: Array = RESOLVED_TEXT.get(e["kind"], ["Mecánica completada.", "Mecánica fallida."])
	if success:
		loot.drop_tokens(Economy.drop_amount(enemies.area_level, Rarity.Enemy.ELITE, _rng) * 2, zone.free_spot_near(at))
		ui.hud.flash(texts[0], Color("6fd36b"))
		Sfx.play("level_up", -6.0, 1.3)
		_mechanic_reward(e)
	else:
		ui.hud.flash(texts[1], Color("ff6a5a"))
	if e["kind"] == "blackout":
		_apply_blackout(1.0)
	elif e["kind"] == "ticket" and not success:
		for id in e.get("ids", []):
			var i := enemies.index_of(int(id))
			if i != -1:
				enemies.names[i] = enemies.names[i].trim_prefix("[P1] ")


## Una bomba lógica sin desactivar: explota y hace mucho daño si estás cerca.
func _on_logic_bomb_exploded(pos: Vector2) -> void:
	Sfx.play("explosion", -2.0)
	if player.is_alive() and player.global_position.distance_to(pos) <= ZoneEvents.BOMB_BLAST:
		player.take_damage(player.max_life() * 0.35)
	skills._effects.append({"type": "burst", "pos": pos, "radius": ZoneEvents.BOMB_BLAST, "time": 0.0, "duration": 0.5, "color": Color("ff9a3a")})


## Una oleada alrededor de `center`: `count` enemigos de los tipos de la zona.
func _spawn_event_wave(center: Vector2, count: int, magic_chance: float, rare_chance: float, ring := 160.0) -> Array[int]:
	var cfg: Dictionary = zone.def.get("enemies", {})
	var types: Array = cfg.get("types", [])
	var ids: Array[int] = []
	for k in count:
		var rarity := Rarity.Enemy.NORMAL
		if Sim.randf() < rare_chance:
			rarity = Rarity.Enemy.ELITE
		elif Sim.randf() < magic_chance:
			rarity = Rarity.Enemy.SPECIAL
		var t := enemies.type_index_of(types[Sim.randi() % types.size()]) if not types.is_empty() else -1
		var q := center + Vector2.from_angle(TAU * k / count + Sim.randf() * 0.4) * ring * Sim.randf_range(0.8, 1.2)
		ids.append(enemies.spawn(zone.free_spot_near(q), rarity, t))
	return ids


## Comprueba cada fotograma si se limpió una pelea de evento (siguiente oleada o botín).
func _update_event_fights() -> void:
	for f in _event_fights.duplicate():
		var alive: Array = f["ids"].filter(func(id: int) -> bool: return enemies.index_of(id) != -1)
		f["ids"] = alive
		if not alive.is_empty():
			continue
		var e: Dictionary = f["event"]
		if int(f["waves_left"]) > 0:
			f["waves_left"] = int(f["waves_left"]) - 1
			f["ids"] = _spawn_event_wave(e["pos"], 11, 0.35, 0.12, 200.0)
			ui.hud.flash("Segunda oleada: vienen con refuerzos.", Color("f2c14e"))
			continue
		_event_fights.erase(f)
		e["state"] = "done"
		var at: Vector2 = e["pos"] if e["kind"] != "ambush" else player.global_position
		for k in int(f["reward"]):
			var bonus := 1.5 if k == 0 else 0.5   # el primero, con más rareza
			loot.drop_item(item_generator.roll_drop(enemies.area_level, bonus), zone.free_spot_near(at + Vector2.from_angle(TAU * k / maxf(1.0, f["reward"])) * 70.0))
		loot.drop_tokens(Economy.drop_amount(enemies.area_level, Rarity.Enemy.ELITE, _rng) * 2, zone.free_spot_near(at))
		ui.hud.flash("Evento superado: botín en el suelo.", Color("6fd36b"))
		Sfx.play("level_up", -6.0, 1.3)
		_mechanic_reward(e)


## Hitstop: el juego se congela unos milisegundos (tiempo real) para dar peso al
## golpe. Con pausa entre uno y otro para que una lluvia de críticos no tartamudee.
func hitstop(seconds: float) -> void:
	if not hitstop_enabled() or Engine.time_scale < 1.0 or get_tree().paused:
		return
	var now := Time.get_ticks_msec()
	if now < _hitstop_ready_at:
		return
	_hitstop_ready_at = now + HITSTOP_GAP_MS + int(seconds * 1000.0)
	if GameData.net().shared():
		# T254: con alguien más en la partida el tiempo es de todos y no se frena; el peso
		# del golpe queda en mi cámara (y en los efectos, que ya van aparte).
		if is_instance_valid(player):
			player.camera_shake(HITSTOP_SHARED_SHAKE, seconds + 0.05)
		return
	Engine.time_scale = 0.05
	await get_tree().create_timer(seconds, true, false, true).timeout
	Engine.time_scale = 1.0


static var _hitstop_on := bool(GameSettings.get_value("interface", "hitstop", true))


static func hitstop_enabled() -> bool:
	return _hitstop_on


static func set_hitstop(on: bool) -> void:
	_hitstop_on = on
	GameSettings.set_value("interface", "hitstop", on)


func _on_enemy_killed(rarity: int, experience: int, pos: Vector2, type_id: String = "") -> void:
	Sfx.play("enemy_death", -6.0 + 2.0 * rarity, 1.0 - 0.08 * rarity)
	if zone:   # su mancha en el suelo, según el material (T124)
		var ti := enemies.type_index_of(type_id) if type_id != "" else -1
		var types_list := enemies.enemy_types()
		zone.add_stain(pos, String(types_list[ti].get("material", "digital")) if ti >= 0 and ti < types_list.size() else "digital")
	if rarity >= Rarity.Enemy.ELITE:
		hitstop(0.06 if rarity == Rarity.Enemy.ELITE else 0.1)
		player.camera_shake(3.0 if rarity == Rarity.Enemy.ELITE else 6.0, 0.15)
	if rarity == Rarity.Enemy.UNIQUE and _boss_phase > 0 and not _boss_alive and enemies.boss_info().is_empty():
		_boss_phase = 0   # cayó el subjefe con fases: vuelve la música de la zona
		MusicPlayer.set_intensity(0)
	# T257: la experiencia y el botín de una baja son de cada jugador que esté cerca (y de
	# quien la hizo): entera para cada uno, su botín con sus dados. Jugando solo, todo mío.
	var mine := true
	var group := members.size() > 1
	if group:
		mine = false
		for m in members:
			if not m.shares(pos, enemies.last_killer):
				continue
			if m.local:
				mine = true
			else:
				_kill_for_other(m, rarity, experience, pos)
	if mine:
		character.add_experience(members[0].earned_experience(experience, enemies.area_level, player == enemies.last_killer) if group else experience)
		character.flags["stat_kills"] = int(character.flags.get("stat_kills", 0)) + 1
		_check_achievements()
		var patch := Crafting.roll_drop(rarity, _rng)
		if patch != "":
			Crafting.add(character, patch)
			ui.hud.flash("+1 %s (mesa de crafteo de Mario)." % Crafting.NAMES[patch].to_lower(), Crafting.COLORS[patch])
	if zone.id == Incidents.ZONE_ID:
		if mine and rarity == Rarity.Enemy.ELITE and _rng.randf() < Atlas.ELITE_MAP_CHANCE:
			var m := Atlas.roll_map(GameData.zones, character.level, Atlas.tier(character), _rng)
			if not m.is_empty() and Atlas.add_map(character, m):
				ui.hud.flash("El élite soltó un %s (atlas)." % m["name"], Color("ff8a5a"))
		_check_incident_done.call_deferred()
	if mine:
		player.add_flask_charges(rarity)
		player.notify_kill()
		_on_streak_kill()
	skills_of(enemies.last_killer).on_enemy_killed(pos)   # (T256: la baja es de quien la hizo)
	ui.tutorial.notify("kill")
	quests.notify_kill(zone.id, rarity, type_id)   # (la historia es la del anfitrión: cuenta siempre)
	if mine:
		var coins := Economy.drop_amount(enemies.area_level, rarity, _rng)
		if coins > 0:
			loot.drop_tokens(coins, zone.free_spot_near(pos + Vector2(Sim.randf_range(-24.0, 24.0), Sim.randf_range(-16.0, 16.0))))
		var info: Dictionary = Rarity.ENEMY_INFO[rarity]
		var drop_mult := float(zone.def.get("drop_multiplier", 1.0)) * (1.0 + float(Difficulty.LOOT[Difficulty.current(character)]))
		for k in int(info["drop_count"]):
			if Sim.randf() < float(info["drop_chance"]) * drop_mult:
				var item := item_generator.roll_drop(enemies.area_level, info["item_rarity_bonus"])
				loot.drop_item(item, zone.free_spot_near(pos + Vector2(Sim.randf_range(-30.0, 30.0), Sim.randf_range(-20.0, 20.0))))
		# Chips de expansión (para las ranuras del árbol pasivo): raros, más de los enemigos fuertes.
		if Sim.randf() < [0.004, 0.015, 0.06, 0.25][clampi(rarity, 0, 3)] * drop_mult:
			loot.drop_item(ExpansionChip.roll(enemies.area_level, _rng), zone.free_spot_near(pos + Vector2(Sim.randf_range(-30.0, 30.0), 20.0)))
	# Enemigos raros con kill_flag (p. ej. el Centinela del Cargador): que no reaparezcan.
	if rarity == Rarity.Enemy.UNIQUE:
		for r in zone.def.get("rare_spawns", []):
			if r.get("type", "") == type_id and r.has("kill_flag"):
				character.flags[r["kill_flag"]] = true
	if type_id == "mutex_lock":
		_on_mutex_broken()
	elif type_id == "puntero_salvaje":
		character.flags["puntero_cazado"] = true
	if _boss_alive and enemies.count_type(zone.def.get("boss", {}).get("type", "daemon")) == 0:
		_on_boss_defeated(pos)


## Racha de bajas (T153, KillStreak): velocidad mientras dure y tokens al cortarse.
var _streak := KillStreak.new()


func _on_streak_kill() -> void:
	var n := _streak.add_kill(character.play_time)
	ui.hud.streak = n
	var bonus := KillStreak.speed_bonus(n)
	if bonus > 0.0:   # se renueva con cada baja; se apaga sola si la racha se corta
		character.add_timed_effect("racha", [Modifier.new(Stat.MOVEMENT_SPEED, Modifier.Type.INCREASED, bonus, [], "racha")] as Array[Modifier],
			KillStreak.WINDOW + 0.3)


func _update_streak() -> void:
	for m in members:   # las de los compañeros: su premio va a su botín
		if not m.local and m.streak.expired(character.play_time):
			var theirs := KillStreak.reward_tokens(m.streak.end())
			if theirs > 0 and is_instance_valid(m.player):
				var got := [{"kind": "tokens", "amount": theirs, "pos": m.player.global_position}]
				m.drops.append_array(got)
				loot_granted.emit(m, got)
	ui.hud.streak_left = _streak.time_left(character.play_time)
	if not _streak.expired(character.play_time):
		return
	var n := _streak.end()
	ui.hud.streak = 0
	var tokens := KillStreak.reward_tokens(n)
	if tokens > 0 and zone:
		loot.drop_tokens(tokens, zone.free_spot_near(player.global_position + Vector2(Sim.randf_range(-30.0, 30.0), 24.0)))
		ui.hud.flash("Racha de %d: +%d tokens" % [n, tokens], UiStyle.ACCENT)


func _on_boss_defeated(pos: Vector2) -> void:
	_boss_alive = false
	MusicPlayer.set_intensity(0)
	MusicPlayer.play_track(String(GameData.music.get("zones", {}).get(GameData.town_for_zone(zone.id), "camp1")), 3.0)
	var boss: Dictionary = zone.def.get("boss", {})
	_record_boss_time(String(boss.get("type", "daemon")), character.play_time - _boss_started)
	var done_flag: String = boss.get("complete_flag", "act1_complete")
	var newly_unlocked := Difficulty.unlocked(character)
	character.flags[done_flag] = true
	character.flags[Difficulty.boss_flag(done_flag, Difficulty.current(character))] = true   # se puede repetir en cada dificultad
	if Difficulty.unlocked(character) > newly_unlocked:
		var d := Difficulty.unlocked(character)
		ui.hud.flash("Nueva dificultad: %s. Habla con Rafa en el campamento para cambiarla." % Difficulty.NAMES[d], Difficulty.COLORS[d])
	# El servidor se congela: lo que quedaba vivo se detiene y desaparece. Diferido:
	# el jefe puede morir dentro de un bucle del EnemyManager (degenerativos, área)
	# y vaciar sus listas en mitad del recorrido lo haría leer fuera de rango.
	enemies.clear_all.call_deferred()
	# Botín de jefe: algo bueno seguro.
	for r in [Rarity.Item.UNIQUE, Rarity.Item.RARE, Rarity.Item.RARE, Rarity.Item.ULTRA_RARE]:
		loot.drop_item(item_generator.generate(enemies.area_level, r), zone.free_spot_near(pos + Vector2(Sim.randf_range(-80, 80), Sim.randf_range(-60, 60))))
	loot.drop_item(item_generator.generate_motherboard(enemies.area_level, "", 6), zone.free_spot_near(pos + Vector2(0, 70)))
	# T268: el botín de jefe es de cada uno: a cada compañero, el suyo, tirado con sus dados.
	for m in members:
		if m.local or not is_instance_valid(m.player):
			continue
		var theirs: Array = []
		for r in [Rarity.Item.UNIQUE, Rarity.Item.RARE, Rarity.Item.RARE, Rarity.Item.ULTRA_RARE]:
			theirs.append({"kind": "item", "item": m.generator.generate(enemies.area_level, r), "pos": pos + Vector2(m.rng.randf_range(-80, 80), m.rng.randf_range(-60, 60))})
		theirs.append({"kind": "item", "item": m.generator.generate_motherboard(enemies.area_level, "", 6), "pos": pos + Vector2(0, 70)})
		m.drops.append_array(theirs)
		reward_granted.emit(m, 0, theirs)
	boss_group.reset()
	group_attack = {}
	quests.refresh()
	save_now()
	if boss.has("death_cutscene"):
		play_cutscene(boss["death_cutscene"])


func _on_mutex_broken() -> void:
	var mx: Dictionary = zone.def.get("mutex", {}) if zone.def.get("mutex") is Dictionary else {}
	if mx.is_empty():
		return
	var left := enemies.count_type("mutex_lock")
	if left > 0:
		ui.hud.flash("Candado Mutex liberado. Quedan %d." % left, Color("8ab0e0"))
		return
	character.flags[mx["flag"]] = true
	quests.refresh()
	save_now()
	if mx.has("cutscene"):
		play_cutscene(mx["cutscene"])


## Los monstruos tienen el nivel de su zona; subir de nivel solo avisa.
func _on_leveled_up(new_level: int) -> void:
	Haptics.pulse("level")
	if not SoundMap.stinger("level"):   # el aviso de música; sin música, el efecto de siempre
		Sfx.play("level_up")
	_player_line("level", "level")
	ui.hud.attention["passives"] = true   # punto nuevo: «!» en el botón P
	if new_level == CharacterData.ASCENDANCY_LEVEL:
		ui.hud.flash("¡Nivel %d! Ya puedes elegir tu ascendencia: abre el árbol (P) y pulsa el medallón junto a tu clase." % new_level, Color("ffd84a"))
	elif new_level > CharacterData.ASCENDANCY_LEVEL and (new_level - CharacterData.ASCENDANCY_LEVEL) % 5 == 0 and new_level <= 30:
		ui.hud.flash("¡Nivel %d! Nuevo punto de pasiva y de ascendencia (P)." % new_level, Color("ffd84a"))
	else:
		ui.hud.flash("¡Nivel %d! Tienes un punto de pasiva nuevo (P)." % new_level, UiStyle.ACCENT)
	_grant_unlocks()


## Progresión de kit: al llegar al nivel, la clase recibe la placa de su siguiente
## habilidad (nivel 1, dos ranuras). También se entregan las atrasadas al cargar.
func _grant_unlocks() -> void:
	for u in character.due_unlocks():
		if u.has("choice"):
			# Elección entre dos: se pregunta (una a la vez) y se entrega la elegida.
			if ui.is_choosing():
				continue
			var level := int(u["level"])
			var defs: Array = u["choice"].filter(func(s: String) -> bool: return GameData.items.skills.skills.has(s)) \
				.map(func(s: String) -> Dictionary: return GameData.items.skills.skills[s])
			ui.show_skill_choice("Nivel %d: elige tu nueva habilidad" % level, defs, func(skill_id: String) -> void:
				character.flags["unlock_lvl_%d" % level] = true
				_grant_board(skill_id)
				_grant_unlocks.call_deferred())
			continue
		_grant_board(String(u["skill"]))
	_mark_dirty()


func _grant_board(skill_id: String) -> void:
	if not GameData.items.skills.skills.has(skill_id):
		return
	character.flags["unlock_" + skill_id] = true
	var board := item_generator.generate_motherboard(1, skill_id, 2)
	board.level = 1
	_give(board)
	ui.hud.flash("Nueva habilidad de %s: %s. Está en tu bolsa; instálala con K." % [character.class_def.get("name", "tu clase"), board.skill_def["name"]], Color("ffd84a"))
	ui.hud.attention["skills"] = true   # «!» en el botón K hasta que se abra
	Sfx.play("level_up", -2.0, 1.25)
	_mark_dirty()


## Pistas la primera vez que se recoge una placa base o un módulo RAM.
func _on_item_picked_up(item: Item) -> void:
	SoundMap.play_pickup(item)   # según el material (T77)
	ZoneReport.note_loot(_visit, item)   # los artefactos del informe de la zona (T214)
	# Autoequipar (T227): a una ranura vacía, si cumples sus requisitos (se desactiva en Pausa).
	if bool(GameSettings.get_value("gameplay", "auto_equip", true)):
		if character.inventory.auto_equip(item, character.can_equip(item)) != "":
			ui.event_log.add("Equipado: %s" % item.display_name(), Rarity.item_color(item.rarity))
	if item is Motherboard and not character.flags.has("hint_board"):
		character.flags["hint_board"] = true
		ui.hud.flash("¡Una placa base! Es una habilidad: instálala en la barra con K.", UiStyle.ACCENT)
	elif item is RamModule and not character.flags.has("hint_ram"):
		character.flags["hint_ram"] = true
		ui.hud.flash("¡Un módulo RAM! Mejora una habilidad: ponlo en una ranura de su color (K).", UiStyle.ACCENT)


# --- NPCs ---

func _on_npc_interacted(npc: Dictionary) -> void:
	FreezeWatch.mark("npc: " + String(npc["id"]))
	character.flags["talked_" + String(npc["id"])] = true
	quests.refresh()
	_talking_npc = String(npc["id"])
	ui.open_dialogue(npc, zone.dialogues.get(npc.get("dialogue", ""), {}))


var _talking_npc := ""


## Caja de servidor abierta (T104): 1-3 objetos y unos tokens que salen en arco de la caja.
func _on_container_opened(c: Dictionary) -> void:
	var at: Vector2 = c["pos"]
	var rich: bool = c.get("rich", false)   # la del rincón apartado (T117): más y mejor
	var count := (3 + Sim.randi() % 3) if rich else (1 + Sim.randi() % 3)
	for k in count:
		var spot := zone.free_spot_near(at + Vector2.from_angle(-PI / 2.0 + (k - (count - 1) / 2.0) * 0.9 + PI) * -90.0)
		loot.drop_item(item_generator.roll_drop(enemies.area_level, 2.4 if rich else 1.6), spot, at + Vector2(0, -24))
	loot.drop_tokens(Sim.randi_range(3, 8) * maxi(1, enemies.area_level / 4) * (3 if rich else 1), zone.free_spot_near(at + Vector2(0, 50)))


## Nacho saca otra caja: mercancía nueva, pagando.
func _refresh_shop() -> void:
	var cost := ShopPanel.refresh_cost(character.level, _shop_refreshes)
	if not character.spend_tokens(cost):
		ui.hud.flash("Renovar cuesta %d tokens. Nacho tampoco trabaja gratis." % cost, UiStyle.DANGER)
		return
	_shop_refreshes += 1   # la siguiente caja, más cara (hasta cambiar de zona)
	_shop_stock = Economy.generate_stock(item_generator, character.level)
	_shop_level = character.level
	ui.shop_panel.refreshes = _shop_refreshes
	ui.open_shop(_shop_stock)
	_mark_dirty()


func _on_dialogue_action(action: Dictionary) -> void:
	var flag: String = action.get("flag", "")
	if flag != "" and character.flags.has(flag):
		return  # ya se dio
	match action.get("type", ""):
		"give_item":
			var item: Item
			if action.get("kind", "") == "motherboard":
				item = item_generator.generate_motherboard(maxi(1, character.level), action.get("id", ""), 3)
			else:
				item = item_generator.generate_ram(character.level, action.get("id", ""))
			_give(item)
		"give_matching_ram":
			_give(_matching_ram())
		"give_random":
			var level := maxi(1, enemies.area_level)
			match String(action.get("rarity", "rare")):
				"flask":
					var f := item_generator.generate_flask(level)
					if f:
						_give(f)
				"ram":
					_give(item_generator.generate_ram(level))
				_:
					_give(item_generator.generate(level, RARITY_BY_NAME.get(action.get("rarity", "rare"), Rarity.Item.RARE)))
		"refill":
			player.refill()
		"start_quest":
			quests.start(action.get("quest", ""))
		"quest_advance":
			quests.advance(action.get("quest", ""))
		"set_flag":
			pass
		"open_gear_shop":
			if _gear_stock.is_empty() or _gear_level != character.level:
				_gear_stock = Economy.generate_gear_stock(item_generator, character.level)
				_gear_level = character.level
			ui.open_shop(_gear_stock, "aida")
		"reforge_weapon":
			_reforge_weapon()
		"set_difficulty":
			var d := int(action.get("value", 0))
			if Difficulty.choose(character, d):
				ui.hud.flash(Difficulty.describe(d), Difficulty.COLORS[d])
		"open_incident":
			open_incident()
		"open_waves":
			open_waves()
		"open_ladder":
			ui.open_ladder()
		"open_atlas":
			var atlas := AtlasPanel.new(character, open_incident)
			ui.add_child(atlas)
			GameUI.show_popup(atlas)
		"open_crafting":
			var panel := CraftingPanel.new(character, item_generator)
			ui.add_child(panel)
			GameUI.show_popup(panel)
		"antenna":
			player.refill()
			var mods: Array[Modifier] = [Modifier.new(Stat.DAMAGE, Modifier.Type.INCREASED, 15.0, [], "camp:antena"),
				Modifier.new(Stat.MOVEMENT_SPEED, Modifier.Type.INCREASED, 5.0, [], "camp:antena")]
			character.add_timed_effect("camp:antena", mods, CAMP_ANTENNA_SECONDS)
			ui.hud.flash("Señal fuerte: pociones llenas y +15 %% de daño durante %d minutos." % int(CAMP_ANTENNA_SECONDS / 60.0), Color("3cff6a"))
		"companion":
			var who := String(action.get("npc", ""))
			Companions.choose(character, who)
			_refresh_companion()
			ui.hud.flash(Companions.DEFS[who]["text"] if Companions.DEFS.has(who) else "Ahora vas solo.", Color("8ad8ff"))
		"recycle_normals":
			_recycle_normals()
		"open_shop":
			if _shop_stock.is_empty() or _shop_level != character.level:
				_shop_stock = Economy.generate_stock(item_generator, character.level)
				_shop_level = character.level
			ui.shop_panel.refreshes = _shop_refreshes
			ui.open_shop(_shop_stock)
		"passive_point":
			var amount := int(action.get("amount", 1))
			character.flags["quest_passive_points"] = int(character.flags.get("quest_passive_points", 0)) + amount
			character.recalculate()
			ui.hud.flash("+%d punto%s de pasiva por la misión (P)." % [amount, "" if amount == 1 else "s"], UiStyle.ACCENT)
	if flag != "":
		character.flags[flag] = true
	quests.refresh()
	_mark_dirty()


# --- Misiones ---

func _on_quest_started(id: String) -> void:
	var rewards := QuestLog.reward_text(quests.defs[id], GameData.items.skills)
	ui.hud.flash("Nueva misión: %s%s" % [quests.defs[id].get("name", id), ("\nRecompensa: " + rewards) if rewards != "" else ""], Color("ffd84a"))
	_mark_dirty()


func _on_quest_completed(id: String) -> void:
	var def: Dictionary = quests.defs[id]
	ui.hud.flash("Misión completada: %s" % def.get("name", id), Color("6fd36b"))
	if def.has("experience"):
		character.add_experience(int(def["experience"]))
	for reward in def.get("rewards", []):
		_on_dialogue_action(reward)
	_mark_dirty()


## Un módulo RAM que encaje y funcione en la primera placa de la barra.
func _matching_ram() -> RamModule:
	var board: Motherboard = null
	for b in character.inventory.boards:
		if b:
			board = b
			break
	if board == null:
		return item_generator.generate_ram(character.level)
	var options: Array = []
	for id in GameData.items.skills.rams:
		var ram := item_generator.generate_ram(character.level, id)
		if board.slots.has(ram.generation()) and ram.supports(board.skill_def):
			options.append(ram)
	return Sim.pick(options) if not options.is_empty() else item_generator.generate_ram(character.level)


## El Recolector: cada 3 piezas de equipo normal (blancas) de la bolsa, un objeto mejor.
func _recycle_normals() -> void:
	var inv := character.inventory
	var indices: Array[int] = []
	for i in inv.bag.size():
		var item: Item = inv.bag[i]
		if item and item.is_equipment() and item.rarity == Rarity.Item.NORMAL:
			indices.append(i)
	var batches := indices.size() / 3
	if batches == 0:
		ui.hud.flash("El Recolector necesita al menos 3 piezas normales (blancas) en tu bolsa.", UiStyle.MUTED)
		return
	for k in batches * 3:
		inv.bag[indices[k]] = null
	inv.changed.emit()
	for k in batches:
		var roll := Sim.randf()
		var reward: Item
		if roll < 0.35:
			reward = item_generator.generate_ram(enemies.area_level)
		elif roll < 0.55:
			reward = item_generator.generate_flask(enemies.area_level)
		else:
			reward = item_generator.generate(enemies.area_level, Rarity.Item.MAGIC if Sim.randf() < 0.6 else Rarity.Item.RARE)
		if reward:
			_give(reward)
	ui.hud.flash("El Recolector se lleva %d piezas y te da %d objetos a cambio." % [batches * 3, batches], UiStyle.ACCENT)


func _give(item: Item) -> void:
	if character.inventory.add_item(item):
		ui.hud.flash("Recibido: %s" % item.display_name(), UiStyle.ACCENT)
	else:
		loot.drop_item(item, player.global_position + Vector2(0, 40))
		ui.hud.flash("Inventario lleno: %s está en el suelo." % item.display_name())


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(delta)
	Prof.add(&"world._process", prof_t)
