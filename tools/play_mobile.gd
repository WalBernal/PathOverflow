extends Node
## Partida de prueba con la interfaz de celular (antes de la 6.2.0): un piloto juega varias
## zonas generadas solo con toques simulados (joystick flotante, botones de habilidad,
## esquiva, pociones y «usar»), con el perfil y el renderizador de móvil. Anota por zona lo
## que importa de los mapas anchos (cuánto se camina sin pelear, cuánto se tarda en dar con
## la salida, atascos, enemigos en pantalla, muertes, FPS) y guarda capturas cada 20 s y en
## los momentos señalados en user://capturas/prueba_movil/.
##
## Uso:  Godot_v4.7.2-stable_win64_console.exe --rendering-method mobile --path . res://tools/play_mobile.tscn
## Opciones tras `--`:  zonas=zona1,zona3   jugadores=1,4   segundos=150   clase=guerrero

const OUT := "user://capturas/prueba_movil/"
const SHOT_EVERY := 20.0
const NEAR := 1000.0        # hasta aquí se va a por un enemigo; más lejos, a la salida
const MELEE := 120.0
const CAST := 420.0

var _world: Node
var _shots := 0
var _astar_for: ZoneLayout = null
var _astar := AStarGrid2D.new()
var _stick_down := false
var _stick_origin := Vector2.ZERO
var _held := {}   # dedo -> posición (para soltar)


func _ready() -> void:
	AutoSync.suspended = true
	get_window().size = Vector2i(1600, 720)   # 20:9, como un teléfono apaisado
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	GameSettings.force_mobile = true
	GraphicsQuality.level = int(GameSettings.MOBILE_DEFAULTS["graphics/quality"])
	Touch.force = true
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
	var seconds := float(_arg("segundos", "150"))
	var out_dir := ProjectSettings.globalize_path(OUT)
	DirAccess.make_dir_recursive_absolute(out_dir)
	var tips_were := TipPanel.enabled()
	TipPanel.set_enabled(false)
	for k in zones.size():
		var zone_id := String(zones[k])
		var n := int(players[mini(k, players.size() - 1)])
		ZoneLayout.force_players = n
		var c: CharacterData = gd.create_character("Pulgar", StringName(_arg("clase", "guerrero")), CharacterAppearance.default(), false)
		c.set_level(int(gd.zones[zone_id].get("level", 1)) + 2)
		c.flags["zone"] = "campamento"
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
		_world.instances.forget(zone_id)
		_world.travel_to(zone_id, "")
		await get_tree().create_timer(1.0).timeout
		await _play(zone_id, n, seconds)
	ZoneLayout.force_players = -1
	TipPanel.set_enabled(tips_were)
	get_tree().quit()


func _play(zone_id: String, n: int, seconds: float) -> void:
	var player: Player = _world.player
	var enemies: EnemyManager = _world.enemies
	var ui: GameUI = _world.ui
	var hud: Hud = ui.hud
	var zone: Zone = _world.zone
	var tag := "%s_%dj" % [zone_id, n]
	var start_enemies := enemies.count()
	# La salida: la más lejana de donde se entra.
	var exit_pos := player.global_position
	for e in zone.exits:
		if (e["pos"] as Vector2).distance_to(player.global_position) > exit_pos.distance_to(player.global_position):
			exit_pos = e["pos"]
	var st := {"kills": 0, "deaths": 0, "skills": 0, "idle": 0.0, "walk": 0.0, "stuck": 0, "max_seen": 0, "min_life": 1.0,
		"exit_at": -1.0, "flasks": 0, "dodges": 0, "picked": 0, "longest_idle": 0.0, "frames": 0, "worst_ms": 0.0, "first_fight": -1.0}
	var on_kill := func(_r: int, _xp: int, _pos: Vector2, _type: String) -> void: st["kills"] += 1
	enemies.enemy_killed.connect(on_kill)
	var on_use := func(_i: int) -> void: st["skills"] += 1
	(_world.skills as SkillController).skill_used.connect(on_use)
	print("--- %s · mapa de %d jugador(es) · %s · %.0f x %.0f px · %d enemigos · %d obstáculos · salida a %.0f px en línea recta" % [zone_id, n,
		zone.layout.template if zone.layout else "fija", zone.rect.size.x, zone.rect.size.y, start_enemies, zone.obstacles.size(),
		exit_pos.distance_to(player.global_position)])
	var t := 0.0
	var next_shot := 3.0
	var next_think := 0.0
	var last_pos := player.global_position
	var check_pos := player.global_position
	var next_check := 2.0
	var sidestep := 0.0
	var side := 1.0
	var idle_run := 0.0
	var dead_for := 0.0
	var next_tap := 0.0
	var tap_up := -1.0
	var tap_skill := 1
	var use_until := -1.0
	var next_flask := 0.0
	var next_dodge := 3.0
	var flask_i := 0
	var dir := Vector2.ZERO
	var map_done := false
	var last_usec := Time.get_ticks_usec()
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
		if _world.zone != zone:   # el piloto cruzó una salida: hasta aquí esta zona
			print("  %5.1f s  salió de la zona por una salida" % t)
			seconds = t
			break
		var pos := player.global_position
		if not player.is_alive():
			if dead_for == 0.0:
				st["deaths"] += 1
				_release_all()
				print("  %5.1f s  muerte %d (por %s) con %d enemigos a 300 px" % [t, st["deaths"], String(enemies.last_hitter.get("name", "?")), _count_near(enemies, pos, 300.0)])
			dead_for += dt
			if dead_for > 1.5:
				await _shot(tag, "muerte")
				player.refill()
				ui.hide_death()
				dead_for = 0.0
			continue
		st["walk"] += pos.distance_to(last_pos)
		last_pos = pos
		st["min_life"] = minf(st["min_life"], player.life / maxf(1.0, player.max_life()))
		var near_i := enemies.nearest_index(pos, NEAR)
		var near_d := pos.distance_to(enemies.positions[near_i]) if near_i != -1 else INF
		if near_d > 700.0:
			st["idle"] += dt
			idle_run += dt
			st["longest_idle"] = maxf(st["longest_idle"], idle_run)
		else:
			idle_run = 0.0
			if st["first_fight"] < 0.0:
				st["first_fight"] = t
		var seen := _count_on_screen(enemies, player)
		if seen > int(st["max_seen"]):
			st["max_seen"] = seen
		if st["exit_at"] < 0.0 and pos.distance_to(exit_pos) < 200.0:
			st["exit_at"] = t
			print("  %5.1f s  llegó a la salida (%d bajas hasta aquí, %.0f px andados)" % [t, st["kills"], st["walk"]])
			await _shot(tag, "salida")
		# --- Moverse (dedo 0, joystick flotante) ---
		if t >= next_think:
			next_think = t + 0.2
			var goal := exit_pos
			if near_i != -1:
				goal = enemies.positions[near_i]
			elif st["exit_at"] >= 0.0:
				var far := enemies.nearest_index(pos, 20000.0)
				goal = enemies.positions[far] if far != -1 else exit_pos
			var step := zone.free_spot_near(_next_step(zone.layout, pos, goal))
			dir = (step - pos).normalized() if near_d > MELEE else Vector2.ZERO
		if t >= next_check:
			next_check = t + 2.0
			if dir != Vector2.ZERO and pos.distance_to(check_pos) < 30.0:
				st["stuck"] += 1
				sidestep = 0.7
				side = -side
				if int(st["stuck"]) <= 3:
					print("  %5.1f s  atascado en %s (celda %s)" % [t, pos.round(), zone.layout.cell_of(pos) if zone.layout else Vector2i.ZERO])
					await _shot(tag, "atasco")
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
		if not map_done and t > seconds * 0.5:
			map_done = true
			_release_all()
			ui.world_map.toggle()
			await get_tree().create_timer(0.4).timeout
			await _shot(tag, "mapa")
			ui.world_map.toggle()
			last_usec = Time.get_ticks_usec()
	_release_all()
	enemies.enemy_killed.disconnect(on_kill)
	(_world.skills as SkillController).skill_used.disconnect(on_use)
	var c: CharacterData = _world.character
	var bag := 0
	for it in c.inventory.bag:
		if it != null:
			bag += 1
	print("=== %s (%d j): %d de %d bajas (%.0f %%), %d muertes, vida mínima %.0f %%, %d habilidades, %d pociones, %d esquivas" % [zone_id, n,
		st["kills"], start_enemies, 100.0 * st["kills"] / maxf(1.0, start_enemies), st["deaths"], st["min_life"] * 100.0, st["skills"], st["flasks"], st["dodges"]])
	print("    primer combate a los %.1f s · salida a los %s · %.0f px andados · sin enemigos a 700 px: %.0f s (%.0f %%), la racha más larga %.1f s" % [
		st["first_fight"], ("%.0f s" % st["exit_at"]) if st["exit_at"] >= 0.0 else "no llegó", st["walk"], st["idle"], 100.0 * st["idle"] / seconds, st["longest_idle"]])
	print("    atascos: %d · más enemigos en pantalla: %d · %.0f fps de media, peor fotograma %.0f ms · mochila %d/%d · veces que recogió: %d · en el suelo al final: %d" % [
		st["stuck"], st["max_seen"], st["frames"] / seconds, st["worst_ms"], bag, Inventory.BAG_SIZE, st["picked"], _world.loot.drops.size()])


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
func _next_step(layout: ZoneLayout, from: Vector2, to: Vector2) -> Vector2:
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
	return layout.center_of(path[3])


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
	await RenderingServer.frame_post_draw
	_shots += 1
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "%02d_%s_%s.png" % [_shots, tag, what]))
