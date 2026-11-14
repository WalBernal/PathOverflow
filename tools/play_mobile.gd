extends Node
## Piloto táctil (T283): juega zonas generadas solo con toques simulados (joystick flotante,
## botones de habilidad, esquiva, pociones y «usar»), con el perfil y el renderizador de
## celular. Va **a la salida**, peleando lo que se le cruza a menos de CHASE px; si muere,
## reaparece en el campamento y vuelve a entrar (la misma instancia), como un jugador. El
## personaje lleva equipo mágico de su nivel en todas las ranuras y sus placas subidas.
## Cada zona se hace con semilla fija: el mismo mapa en cada pasada.
## Anota por zona: si llegó a la salida y en cuánto, muertes, atascos, tiempo sin pelea,
## enemigos en pantalla y FPS. Con `topes`, sale con código 1 si una zona se pasa de los
## topes (para tools/run_checks.ps1). Capturas en user://capturas/prueba_movil/.
##
## Uso:  Godot_v4.7.2-stable_win64_console.exe --rendering-method mobile --path . res://tools/play_mobile.tscn
## Opciones tras `--`:  zonas=zona1,zona3  jugadores=1,4  segundos=180  semilla=27552  clase=guerrero
##                      topes  sin_capturas

const OUT := "user://capturas/prueba_movil/"
const SHOT_EVERY := 20.0
const CHASE := 380.0        # hasta aquí se va a por un enemigo; más lejos, a la salida
const MELEE := 120.0
const CAST := 420.0
const EXIT_REACH := 200.0
## Segundos sin ninguna baja teniendo a alguien a tiro antes de dejar a ese enemigo.
const GIVE_UP := 10.0
## Topes de `topes` (T283): con margen sobre la tabla de partida de docs/jugabilidad.md.
const MAX_DEATHS := 6
const MAX_STUCK := 4
const MIN_FPS := 40.0
## Avance mínimo (la salida no se exige todavía: hoy casi nunca se llega; es la meta de T286).
const MIN_WALK := 2500.0
const MIN_KILLS := 10

var _world: Node
var _shots := 0
var _shots_on := true
var _astar_for: ZoneLayout = null
var _astar := AStarGrid2D.new()
var _stick_down := false
var _stick_origin := Vector2.ZERO
var _held := {}   # dedo -> posición (para soltar)
var _problems: PackedStringArray = []
var _table: PackedStringArray = []


func _ready() -> void:
	AutoSync.suspended = true
	get_window().size = Vector2i(1600, 720)   # 20:9, como un teléfono apaisado
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	GameSettings.force_mobile = true
	GraphicsQuality.level = int(GameSettings.MOBILE_DEFAULTS["graphics/quality"])
	GraphicsQuality.adaptive_on = false   # que la medida no cambie sola a mitad
	Touch.force = true
	World.background_ok = true   # corre en segundo plano: perder el foco no debe pausarlo
	print("renderizador: ", RenderingServer.get_current_rendering_method(), " · móvil: ", GameSettings.is_mobile())
	_run.call_deferred()


func _arg(key: String, default: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(key + "="):
			return a.trim_prefix(key + "=")
	return default


func _run() -> void:
	var gd: Node = get_node("/root/GameData")
	var zones := _arg("zonas", "zona1,zona2,zona3").split(",")
	var players := _arg("jugadores", "1,1,4").split(",")
	var seconds := float(_arg("segundos", "180"))
	var seed_base := int(_arg("semilla", "27552"))
	_shots_on = not OS.get_cmdline_user_args().has("sin_capturas")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tips_were := TipPanel.enabled()
	TipPanel.set_enabled(false)
	for k in zones.size():
		var zone_id := String(zones[k])
		var n := int(players[mini(k, players.size() - 1)])
		var level := int(gd.zones[zone_id].get("level", 1))
		var c: CharacterData = gd.create_character("Pulgar", StringName(_arg("clase", "guerrero")), CharacterAppearance.default(), false)
		c.set_level(level + 1)
		_gear(c, level + 1, seed_base + k)
		# Como quien llega a esa zona en la historia: en el campamento de su acto, con los anteriores hechos.
		var act: Dictionary = gd.act_of_zone(zone_id)
		c.flags["zone"] = String(act.get("town", "campamento"))
		for a in maxi(0, gd.acts.find(act)):
			c.flags["act%d_complete" % (a + 1)] = true
		c.flags["tutorial_step"] = 99
		c.flags["tutorial_seen_done"] = true
		c.flags["llegada_campamento_vista"] = true
		gd.current_character = c
		if _world:
			_world.queue_free()
			await get_tree().process_frame
		_world = load("res://scenes/game/world.tscn").instantiate()
		add_child(_world)
		await get_tree().create_timer(0.6).timeout
		# La semilla, puesta antes de entrar (desde el campamento, para que nada la pise).
		_world.instances.forget(zone_id)
		_world.instances.store(zone_id, {"seed": seed_base + k * 101, "players": n}, _world._now())
		_world.travel_to(zone_id, "")
		await get_tree().create_timer(1.0).timeout
		_rules()
		await _play(zone_id, n, seconds)
	TipPanel.set_enabled(tips_were)
	print("")
	print("| Zona | Mapa | Plantilla | Enemigos | Salida | Muertes | Bajas | Sin pelea | Atascos | Máx. en pantalla | FPS |")
	print("|---|---|---|---|---|---|---|---|---|---|---|")
	for line in _table:
		print(line)
	if OS.get_cmdline_user_args().has("topes"):
		if _problems.is_empty():
			print("OK: el piloto táctil pasa los topes.")
		else:
			print("FALLOS (%d):" % _problems.size())
			for line in _problems:
				print("  " + line)
		get_tree().quit(1 if not _problems.is_empty() else 0)
		return
	get_tree().quit()


## Con `sin_reglas` (para comparar, T284): sin manadas dormidas ni turnos de ataque, como antes.
func _rules() -> void:
	if not OS.get_cmdline_user_args().has("sin_reglas"):
		return
	var em: EnemyManager = _world.enemies
	em.crowd_rules = false
	for tr in em.traits:
		(tr as Dictionary).erase("asleep")


## Equipo de su nivel (T283): arma de su clase y una pieza mágica en cada ranura libre, y las
## placas de habilidad a medio subir. Sin pasivas repartidas: va algo más flojo que un jugador.
func _gear(c: CharacterData, level: int, seed_value: int) -> void:
	var gd: Node = get_node("/root/GameData")
	var gen := ItemGenerator.new(gd.items, seed_value)
	var weapon_id := String(c.class_def.get("starter_weapon", ""))
	if gd.items.bases.has(weapon_id):
		c.inventory.set_equipped("weapon", gen.generate(level, Rarity.Item.MAGIC, weapon_id))
	for attempt in 400:
		var item := gen.generate(level, Rarity.Item.MAGIC)
		var slot := c.inventory.free_slot_for(item)
		if slot != "":
			c.inventory.set_equipped(slot, item)
	for b in c.inventory.boards:
		if b != null:
			(b as Motherboard).level = maxi(1, ceili(level / 2.0))


func _play(zone_id: String, n: int, seconds: float) -> void:
	var player: Player = _world.player
	var enemies: EnemyManager = _world.enemies
	var ui: GameUI = _world.ui
	var hud: Hud = ui.hud
	var zone: Zone = _world.zone
	var tag := "%s_%dj" % [zone_id, n]
	var start_enemies := enemies.count()
	enemies.tally_on = true
	enemies.damage_tally.clear()
	var template := zone.layout.template if zone.layout else "fija"
	# La salida: la más lejana de donde se entra.
	var exit_pos := player.global_position
	for e in zone.exits:
		if (e["pos"] as Vector2).distance_to(player.global_position) > exit_pos.distance_to(player.global_position):
			exit_pos = e["pos"]
	var st := {"kills": 0, "deaths": 0, "skills": 0, "idle": 0.0, "walk": 0.0, "stuck": 0, "max_seen": 0, "min_life": 1.0,
		"exit_at": -1.0, "flasks": 0, "dodges": 0, "picked": 0, "longest_idle": 0.0, "frames": 0, "worst_ms": 0.0, "max_near": 0}
	var on_kill := func(_r: int, _xp: int, _pos: Vector2, _type: String) -> void: st["kills"] += 1
	enemies.enemy_killed.connect(on_kill)
	var on_use := func(_i: int) -> void: st["skills"] += 1
	(_world.skills as SkillController).skill_used.connect(on_use)
	print("--- %s · mapa de %d jugador(es) · %s · %.0f x %.0f px · %d enemigos · %d obstáculos · salida a %.0f px en línea recta" % [zone_id, n,
		template, zone.rect.size.x, zone.rect.size.y, start_enemies, zone.obstacles.size(), exit_pos.distance_to(player.global_position)])
	var t := 0.0
	var next_shot := 3.0
	var next_think := 0.0
	var last_pos := player.global_position
	var check_pos := player.global_position
	var next_check := 2.0
	var sidestep := 0.0
	var side := 1.0
	var idle_run := 0.0
	var next_tap := 0.0
	var tap_up := -1.0
	var tap_skill := 1
	var use_until := -1.0
	var next_flask := 0.0
	var next_dodge := 3.0
	var flask_i := 0
	var dir := Vector2.ZERO
	var last_usec := Time.get_ticks_usec()
	var left := false
	var stuck_run := 0   # atascos seguidos sin avanzar
	var ignored := {}   # id de enemigo -> hasta cuándo no se le hace caso
	var kills_seen := 0
	var give_up_at := GIVE_UP
	while t < seconds:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last_usec) / 1000000.0
		last_usec = now
		t += dt
		st["frames"] += 1
		st["worst_ms"] = maxf(st["worst_ms"], dt * 1000.0)
		_world.set("_since_save", -9999.0)
		# Lo que un dedo cerraría con un toque: escenas, diálogos y la elección de habilidad.
		if ui.cutscene.visible:
			ui.cutscene.call("_finish")
		if ui.dialogue_box.visible:
			ui.dialogue_box.close()
		if ui.is_choosing():
			for b in (ui.get("_choice_panel") as Node).find_children("*", "Button", true, false):
				(b as Button).pressed.emit()
				break
		if _world.zone != zone and _world.zone != null and _world.zone.safe:   # se volvió al campamento sin querer: otra vez dentro
			_release_all()
			_world.travel_to(zone_id, "")
			await get_tree().create_timer(0.8).timeout
			zone = _world.zone
			last_usec = Time.get_ticks_usec()
			last_pos = player.global_position
			check_pos = last_pos
			continue
		if _world.zone != zone:   # cruzó una salida andando: cuenta como llegar
			left = true
			if st["exit_at"] < 0.0:
				st["exit_at"] = t
			print("  %5.1f s  salió de la zona por una salida (a %s)" % [t, _world.zone.id if _world.zone else "?"])
			break
		var pos := player.global_position
		if not player.is_alive():
			# Como el juego: «Reaparecer en el campamento» y vuelta a entrar (la misma instancia).
			st["deaths"] += 1
			_release_all()
			print("  %5.1f s  muerte %d (por %s) con %d enemigos a 300 px" % [t, st["deaths"], String(enemies.last_hitter.get("name", "?")), _count_near(enemies, pos, 300.0)])
			await get_tree().create_timer(1.2).timeout
			await _shot(tag, "muerte")
			_world.respawn()
			await get_tree().create_timer(0.8).timeout
			_world.travel_to(zone_id, "")
			await get_tree().create_timer(0.8).timeout
			_rules()
			zone = _world.zone
			t += 2.8
			last_usec = Time.get_ticks_usec()
			last_pos = player.global_position
			check_pos = last_pos
			next_check = t + 4.0   # la tarjeta de carga no es un atasco
			give_up_at = t + GIVE_UP
			continue
		st["walk"] += pos.distance_to(last_pos)
		last_pos = pos
		st["min_life"] = minf(st["min_life"], player.life / maxf(1.0, player.max_life()))
		for id in ignored.keys():
			if t >= float(ignored[id]):
				ignored.erase(id)
		var near_i := _nearest(enemies, pos, CHASE, ignored)
		if int(st["kills"]) != kills_seen or near_i == -1:
			kills_seen = int(st["kills"])
			give_up_at = t + GIVE_UP
		elif t >= give_up_at:   # lleva un rato con uno que no cae (inmune, tras un muro, un sanador detrás): a otra cosa
			ignored[enemies.ids[near_i]] = t + 30.0
			st["gave_up"] = int(st.get("gave_up", 0)) + 1
			give_up_at = t + GIVE_UP
			near_i = _nearest(enemies, pos, CHASE, ignored)
		var near_d := pos.distance_to(enemies.positions[near_i]) if near_i != -1 else INF
		if enemies.nearest_index(pos, 700.0) == -1:
			st["idle"] += dt
			idle_run += dt
			st["longest_idle"] = maxf(st["longest_idle"], idle_run)
		else:
			idle_run = 0.0
		if _awake_near(enemies, pos, 700.0) == 0:   # nadie despierto cerca: calma de verdad (T286)
			st["calm"] = float(st.get("calm", 0.0)) + dt
		st["max_seen"] = maxi(int(st["max_seen"]), _count_on_screen(enemies, player))
		st["max_near"] = maxi(int(st["max_near"]), _count_near(enemies, pos, 300.0))
		if pos.distance_to(exit_pos) < EXIT_REACH:
			st["exit_at"] = t
			print("  %5.1f s  llegó a la salida (%d bajas hasta aquí, %.0f px andados)" % [t, st["kills"], st["walk"]])
			await _shot(tag, "salida")
			break
		# --- Moverse (dedo 0, joystick flotante) ---
		if t >= next_think:
			next_think = t + 0.2
			var goal: Vector2 = enemies.positions[near_i] if near_i != -1 else exit_pos
			if near_i != -1 and _path_cells(zone.layout, pos, goal) > 9:   # está detrás de una pared: no es de este camino
				near_i = -1
				near_d = INF
				goal = exit_pos
			var step := zone.free_spot_near(_next_step(zone.layout, pos, goal, 3 + stuck_run * 2))   # atascado: apunta más lejos por el camino
			dir = (step - pos).normalized() if near_d > MELEE else Vector2.ZERO
		if t >= next_check:
			next_check = t + 2.0
			if dir != Vector2.ZERO and pos.distance_to(check_pos) < 30.0:
				st["stuck"] += 1
				stuck_run += 1
				sidestep = minf(0.7 + 0.45 * stuck_run, 2.4)   # cada vez rodea más
				if stuck_run % 2 == 1:
					side = -side
				if int(st["stuck"]) <= 3:
					print("  %5.1f s  atascado en %s (celda %s)" % [t, pos.round(), zone.layout.cell_of(pos) if zone.layout else Vector2i.ZERO])
					var open := PackedStringArray()
					for w: Control in ui.cursor_windows():
						open.append(String(w.name) + "/" + w.get_class())
					print("           controles tapados: %s · pausa: %s · ventanas: %s · bloqueo de acción: %.1f · congelado: %s" % [Touch.ui_busy, get_tree().paused, ", ".join(open), player.action_lock, player.controls_locked])
					await _shot(tag, "atasco")
					last_usec = Time.get_ticks_usec()
			elif pos.distance_to(check_pos) > 120.0:
				stuck_run = 0
			check_pos = pos
		var push := dir
		if sidestep > 0.0:
			sidestep -= dt
			push = dir.orthogonal() * side
		_stick(push)
		# --- Pelear (dedo 1 mantiene el ataque principal; dedo 2 toca las demás) ---
		_hold(1, near_d <= 170.0, _at(hud, hud.call("_slot_rect", 0)))
		if tap_up >= 0.0 and t >= tap_up:
			_finger(2, Vector2.ZERO, false)
			tap_up = -1.0
		if near_d <= CAST and t >= next_tap and tap_up < 0.0:
			next_tap = t + 0.7
			_finger(2, _at(hud, hud.call("_slot_rect", tap_skill)), true)
			tap_up = t + 0.08
			tap_skill = tap_skill % (Inventory.HOTBAR_SIZE - 1) + 1
		# --- Sobrevivir (dedo 3: pociones y esquiva) ---
		var life := player.life / maxf(1.0, player.max_life())
		if life < 0.45 and t >= next_flask:
			next_flask = t + 1.5
			st["flasks"] += 1
			await _tap(3, _at(hud, hud.call("_flask_rect", flask_i)))
			flask_i = (flask_i + 1) % Inventory.FLASK_SLOTS
		elif t >= next_dodge and (life < 0.3 or _count_near(enemies, pos, 150.0) >= 6):
			next_dodge = t + 2.5
			st["dodges"] += 1
			await _tap(3, _at(hud, hud.call("_dodge_rect")))
		# --- Recoger (dedo 4 mantiene «usar»: recoge todo lo de cerca) ---
		if use_until >= 0.0 and t >= use_until:
			_finger(4, Vector2.ZERO, false)
			use_until = -1.0
		elif use_until < 0.0 and near_d > 300.0 and not hud.use_now.is_empty() and String(hud.use_now.get("kind", "")) == "loot":
			st["picked"] += 1
			_finger(4, _at(hud, hud.use_rect()), true)
			use_until = t + 0.6
		# --- Capturas ---
		if t >= next_shot:
			next_shot = t + SHOT_EVERY
			await _shot(tag, "t%03d" % int(t))
			last_usec = Time.get_ticks_usec()
	_release_all()
	if not left:
		enemies.enemy_killed.disconnect(on_kill)
		(_world.skills as SkillController).skill_used.disconnect(on_use)
	var played := maxf(1.0, t)
	var fps := float(st["frames"]) / played
	var reached: bool = st["exit_at"] >= 0.0
	print("=== %s (%d j): %s · %d muertes · %d de %d bajas · vida mínima %.0f %% · %d habilidades, %d pociones, %d esquivas" % [zone_id, n,
		("salida a los %.0f s" % st["exit_at"]) if reached else ("no llegó en %.0f s" % seconds), st["deaths"], st["kills"], start_enemies,
		st["min_life"] * 100.0, st["skills"], st["flasks"], st["dodges"]])
	print("    %.0f px andados · sin enemigos a 700 px: %.0f %% del tiempo (la racha más larga %.1f s) · sin nadie despierto a 700 px: %.0f %% · atascos: %d · más enemigos en pantalla: %d, a 300 px: %d · %.0f fps, peor fotograma %.0f ms" % [
		st["walk"], 100.0 * st["idle"] / played, st["longest_idle"], 100.0 * float(st.get("calm", 0.0)) / played, st["stuck"], st["max_seen"], st["max_near"], fps, st["worst_ms"]])
	var total_dmg := 0.0
	for key in enemies.damage_tally:
		total_dmg += float(enemies.damage_tally[key])
	var parts := PackedStringArray()
	var keys: Array = enemies.damage_tally.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return float(enemies.damage_tally[a]) > float(enemies.damage_tally[b]))
	for key in keys:
		parts.append("%s %.0f %%" % [key, 100.0 * float(enemies.damage_tally[key]) / maxf(1.0, total_dmg)])
	print("    daño recibido (%.0f en total, sin contar charcos ni peligros del suelo): %s" % [total_dmg, " · ".join(parts)])
	_table.append("| %s | %d j. | %s | %d | %s | %d | %d | %.0f %% | %d | %d | %.0f |" % [zone_id, n, template, start_enemies,
		("%.0f s" % st["exit_at"]) if reached else "no llegó", st["deaths"], st["kills"], 100.0 * st["idle"] / played, st["stuck"], st["max_seen"], fps])
	if not reached and (float(st["walk"]) < MIN_WALK or int(st["kills"]) < MIN_KILLS):
		_problems.append("%s (%d j.): no avanza (%.0f px andados y %d bajas en %.0f s; mínimos %.0f y %d)" % [zone_id, n, st["walk"], st["kills"], seconds, MIN_WALK, MIN_KILLS])
	if int(st["deaths"]) > MAX_DEATHS:
		_problems.append("%s (%d j.): %d muertes (tope %d)" % [zone_id, n, st["deaths"], MAX_DEATHS])
	if int(st["stuck"]) > MAX_STUCK:
		_problems.append("%s (%d j.): %d atascos (tope %d)" % [zone_id, n, st["stuck"], MAX_STUCK])
	if fps < MIN_FPS:
		_problems.append("%s (%d j.): %.0f fps de media (mínimo %.0f)" % [zone_id, n, fps, MIN_FPS])


## El enemigo más cercano a menos de r que no esté descartado (o -1).
func _awake_near(enemies: EnemyManager, pos: Vector2, radius: float) -> int:
	var n := 0
	for i in enemies.positions.size():
		if pos.distance_squared_to(enemies.positions[i]) <= radius * radius and not (enemies.traits[i] as Dictionary).has("asleep"):
			n += 1
	return n


func _nearest(enemies: EnemyManager, pos: Vector2, r: float, ignored: Dictionary) -> int:
	var best := -1
	var best_d := r * r
	for i in enemies.positions.size():
		var d := pos.distance_squared_to(enemies.positions[i])
		if d <= best_d and not ignored.has(enemies.ids[i]):
			best = i
			best_d = d
	return best


func _count_near(enemies: EnemyManager, pos: Vector2, r: float) -> int:
	var n := 0
	for p in enemies.positions:
		if pos.distance_squared_to(p) <= r * r:
			n += 1
	return n


func _count_on_screen(enemies: EnemyManager, player: Player) -> int:
	var tr := player.get_canvas_transform()
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var n := 0
	for p in enemies.positions:
		if view.has_point(tr * p):
			n += 1
	return n


## Unas celdas por el camino de la rejilla hacia `to` (como el piloto de la integración).
func _next_step(layout: ZoneLayout, from: Vector2, to: Vector2, ahead := 3) -> Vector2:
	if layout == null:
		return to
	if _astar_for != layout:
		_astar_for = layout
		_astar.region = Rect2i(0, 0, layout.width, layout.height)
		_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		_astar.update()
		for y in layout.height:
			for x in layout.width:
				_astar.set_point_solid(Vector2i(x, y), not layout.is_floor(Vector2i(x, y)))
	var a := layout.cell_of(from)
	var b := layout.cell_of(layout.nearest_floor(to))
	if _astar.is_point_solid(a) or _astar.is_point_solid(b):
		return to
	var path := _astar.get_id_path(a, b)
	if path.size() <= 3:
		return to
	return layout.center_of(path[mini(ahead, path.size() - 1)])


## Celdas del camino por la rejilla de rom a 	o (0 sin rejilla; 999 sin camino).
func _path_cells(layout: ZoneLayout, from: Vector2, to: Vector2) -> int:
	if layout == null:
		return 0
	_next_step(layout, from, to)   # deja la rejilla al día
	var a := layout.cell_of(from)
	var b := layout.cell_of(layout.nearest_floor(to))
	if _astar.is_point_solid(a) or _astar.is_point_solid(b):
		return 0
	var path := _astar.get_id_path(a, b)
	return path.size() if not path.is_empty() else 999


## Centro de un botón del HUD, en coordenadas de pantalla.
func _at(hud: Hud, r: Rect2) -> Vector2:
	return hud.get_global_transform_with_canvas() * r.get_center()


func _stick(d: Vector2) -> void:
	var view := get_viewport().get_visible_rect().size
	if d == Vector2.ZERO:
		if _stick_down:
			_finger(0, _stick_origin, false)
			_stick_down = false
		return
	if not _stick_down:
		if Touch.ui_busy:   # con algo encima el toque iría al mundo como un clic
			return
		_stick_origin = view * Vector2(0.2, 0.5)
		_finger(0, _stick_origin, true)
		_stick_down = true
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = get_viewport().get_final_transform() * (_stick_origin + d * 140.0)
	Input.parse_input_event(e)


func _hold(index: int, want: bool, p: Vector2) -> void:
	if want and not _held.has(index):
		_finger(index, p, true)
	elif not want and _held.has(index):
		_finger(index, p, false)


func _tap(index: int, p: Vector2) -> void:
	_finger(index, p, true)
	await get_tree().process_frame
	await get_tree().process_frame
	_finger(index, p, false)


func _finger(index: int, p: Vector2, pressed: bool) -> void:
	if pressed:
		_held[index] = p
	else:
		p = _held.get(index, p)
		_held.erase(index)
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = get_viewport().get_final_transform() * p
	e.pressed = pressed
	Input.parse_input_event(e)


func _release_all() -> void:
	for index in _held.keys():
		_finger(index, Vector2.ZERO, false)
	_stick_down = false


func _shot(tag: String, what: String) -> void:
	if not _shots_on:
		return
	await RenderingServer.frame_post_draw
	_shots += 1
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "%02d_%s_%s.png" % [_shots, tag, what]))
