class_name PerfTest
extends Node
## Prueba de rendimiento con multitud (T277). Un personaje de usar y tirar pelea, quieto e
## invulnerable, contra un número fijo de enemigos que se reponen según caen: primero por
## tramos (cuántos enemigos aguanta) y luego, con CROWD enemigos, apagando una parte cada
## vez (qué cuesta cada cosa). Mide FPS, el 1 % de fotogramas más lentos, el peor fotograma
## y el reparto del fotograma (guiones, física, dibujo en CPU y en GPU, llamadas de dibujo).
##
## Dos usos:
## - En el juego: Pausa → Ajustes → «Prueba de rendimiento». Al acabar enseña el informe con
##   «Copiar informe» (para pegarlo en un mensaje) y lo guarda en user://rendimiento.txt.
## - Banco en el PC (como el celular):
##   Godot_console.exe --rendering-method mobile --path . res://scenes/game/perf_test.tscn -- banco movil
##   (`banco`: tramos largos, hasta 150 enemigos, imprime y sale; `movil`: perfil de celular)

const SCENE := "res://scenes/game/perf_test.tscn"
const REPORT := "user://rendimiento.txt"
const ZONE := "zona2"
const CROWD := 60
const WARMUP := 1.5

var _world: Node
var _target := 0
var _lines: PackedStringArray = []
var _label: Label
var _bench := false
var _frame := 0
var _kills := 0
var _rng := RandomNumberGenerator.new()   # propio: el azar global no entra en la simulación


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	_bench = args.has("banco")
	if args.has("movil"):
		GameSettings.force_mobile = true
		Touch.force = true
		GraphicsQuality.level = int(GameSettings.MOBILE_DEFAULTS["graphics/quality"])
	if _bench:
		World.background_ok = true   # el banco corre en segundo plano
		get_window().size = Vector2i(1600, 720)
	_run.call_deferred()


func _run() -> void:
	AutoSync.suspended = true
	var vsync_was := DisplayServer.window_get_vsync_mode()
	var max_fps_was := Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var tips_were := TipPanel.enabled()
	TipPanel.set_enabled(false)
	var c: CharacterData = GameData.create_character("Medida", &"guerrero", CharacterAppearance.default(), false)
	c.set_level(int(GameData.zones[ZONE].get("level", 1)) + 6)
	c.flags["zone"] = "campamento"
	c.flags["tutorial_step"] = 99
	c.flags["tutorial_seen_done"] = true
	c.flags["llegada_campamento_vista"] = true
	GameData.current_character = c
	_world = load("res://scenes/game/world.tscn").instantiate()
	add_child(_world)
	await get_tree().create_timer(0.6).timeout
	_world.instances.forget(ZONE)
	_world.travel_to(ZONE, "")
	await get_tree().create_timer(1.0).timeout
	_world.player.invulnerable = true
	_world.enemies.enemy_killed.connect(func(_r: int, _xp: int, _p: Vector2, _t: String) -> void: _kills += 1)
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(20, 60)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(_label)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)

	var view := get_viewport().get_visible_rect().size
	_lines.append("Path Overflow %s · prueba de rendimiento · %s" % [ProjectSettings.get_setting("application/config/version", "?"), Time.get_datetime_string_from_system().replace("T", " ")])
	_lines.append("Equipo: %s · %s · %s" % [OS.get_model_name(), OS.get_name(), RenderingServer.get_video_adapter_name()])
	_lines.append("Renderizador %s · ventana %d x %d (vista %.0f x %.0f) · pantalla a %.0f Hz · calidad %s · perfil de celular: %s" % [
		RenderingServer.get_current_rendering_method(), get_window().size.x, get_window().size.y, view.x, view.y,
		DisplayServer.screen_get_refresh_rate(), GraphicsQuality.name_of(), "sí" if GameSettings.is_mobile() else "no"])
	_lines.append("")
	# (T280) Tirones al entrar y en el primer combate, y cuánto tarda el toque en notarse.
	_lines.append("Tirones (fotogramas de más de %d ms) y la función que más pesó en cada uno:" % int(HITCH_MS))
	await _hitches("al entrar en la zona", 0, 4.0, func() -> void:
		_world.instances.forget(ZONE)
		_world.travel_to(ZONE, ""))
	await _hitches("primer combate", 30, 5.0, Callable())
	await _hitches("segundo combate", 30, 3.0, Callable())
	_lines.append("")
	if Touch.shown():
		_lines.append("Respuesta al toque (fotogramas y ms desde el toque hasta que se nota):")
		for cap in [0, 60, 30]:
			Engine.max_fps = cap
			_lines.append("  %-12s %s" % ["sin tope" if cap == 0 else "a %d fps" % cap, await _touch_response()])
		Engine.max_fps = 0
		_lines.append("")
	_lines.append("Por tramos (enemigos alrededor del jugador, peleando):")
	_lines.append(_header())
	var secs := (4.0 if OS.get_cmdline_user_args().has("corto") else 8.0) if _bench else 6.0
	var base := {}
	var stages := []
	for n in ([0, 30, 60, 100, 150] if _bench else [0, 20, 40, 60, 100]):
		var m := await _measure("%d enemigos" % n, n, secs)
		if n == CROWD:
			base = m
		_lines.append(_row("%d enemigos" % n, m))
		if OS.get_cmdline_user_args().has("fotos") and n in [30, 60]:   # cómo se lee la multitud (T285)
			_label.visible = false
			for k in 3:
				for f in 20:
					await get_tree().process_frame
					_tick()
				await RenderingServer.frame_post_draw
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://capturas/"))
				get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://capturas/multitud_%d_%d.png" % [n, k]))
			_label.visible = true
		stages.append([n, m["prof"]])
	_lines.append("")
	_lines.append("Reparto por función (ms por fotograma; proceso, física y dibujo de cada pieza):")
	var head := "%-34s" % ""
	for s in stages:
		head += "%8s" % ("%d en." % s[0])
	_lines.append(head)
	var keys: Array = (base.get("prof", {}) as Dictionary).keys()
	keys.sort_custom(func(a: StringName, b: StringName) -> bool: return float(base["prof"][a]) > float(base["prof"][b]))
	var totals := []
	totals.resize(stages.size())
	totals.fill(0.0)
	for k in keys.size():
		var line := "%-34s" % String(keys[k])
		for si in stages.size():
			var v := float((stages[si][1] as Dictionary).get(keys[k], 0.0))
			totals[si] += v
			line += "%8.2f" % v
		if k < 18:
			_lines.append(line)
	var sum_line := "%-34s" % "suma de lo medido"
	for x in totals:
		sum_line += "%8.2f" % x
	_lines.append(sum_line)
	_lines.append("")
	_lines.append("Con %d enemigos, apagando una parte cada vez (ms que se ahorran por fotograma):" % CROWD)
	_lines.append(_header() + "   ahorro")
	var post: WorldPost = _world.post
	var numbers_were := DamageNumbers.enabled
	var parts := [
		["sin filtro de píxeles", func(on: bool) -> void: (post.get("_pixel") as CanvasItem).visible = on and WorldPost.enabled() and WorldPost.screen_fx()],
		["sin luces de pantalla", func(on: bool) -> void: (post.get("_light") as CanvasItem).visible = on and WorldPost.screen_fx()],
		["sin avisos de ataque", func(on: bool) -> void: _flag("avisos", on)],
		["sin barras ni nombres", func(on: bool) -> void: _flag("barras", on)],
		["sin cuerpos de enemigos", func(on: bool) -> void: _flag("cuerpos", on)],
		["sin números de daño", func(on: bool) -> void: DamageNumbers.enabled = on and numbers_were],
		["sin efectos de habilidades", func(on: bool) -> void:
			(_world.skills as CanvasItem).visible = on
			(_world.big_fx as CanvasItem).visible = on
			(_world.enemies.impact as CanvasItem).visible = on],
		["sin la capa fija del suelo", func(on: bool) -> void: (_world.zone.get("_ground_layer") as CanvasItem).visible = on],
		["sin suelo, decorado ni clima", func(on: bool) -> void: (_world.zone as CanvasItem).visible = on],
		["sin HUD", func(on: bool) -> void: (_world.ui as CanvasLayer).visible = on],
		["sin simular enemigos", func(on: bool) -> void: (_world.enemies as Node).set_physics_process(on)],
		["sin lanzar habilidades", func(on: bool) -> void: _casting = on],
	]
	for part in parts:
		(part[1] as Callable).call(false)
		var m := await _measure(part[0], CROWD, secs * 0.7)
		(part[1] as Callable).call(true)
		_lines.append(_row(part[0], m) + "   %+.1f ms" % (float(base.get("ms", 0.0)) - float(m["ms"])))
	if OS.get_cmdline_user_args().has("interfaz"):   # qué pieza de la interfaz cuesta: una a una
		_lines.append("")
		_lines.append("Interfaz, pieza a pieza (con %d enemigos):" % CROWD)
		var holders: Array = [_world.ui]
		if _world.ui.get("_root") != null:
			holders.append(_world.ui.get("_root"))
		for holder: Node in holders:
			for child in holder.get_children():
				if not (child is CanvasItem) or not (child as CanvasItem).visible or child == _world.ui.get("_root"):
					continue
				(child as CanvasItem).visible = false
				var mi := await _measure(String(child.name), CROWD, 2.5)
				(child as CanvasItem).visible = true
				_lines.append(_row("sin " + String(child.name).left(24), mi) + "   %+.1f ms" % (float(base.get("ms", 0.0)) - float(mi["ms"])))
	var again := await _measure("%d enemigos (otra vez)" % CROWD, CROWD, secs)
	_lines.append(_row("%d enemigos (otra vez)" % CROWD, again) + "   %+.1f ms  <- el ruido de la medida" % (float(base.get("ms", 0.0)) - float(again["ms"])))
	_lines.append("")
	_lines.append("Bajas durante la prueba: %d · fotogramas de más de 50 ms: %d" % [_kills, _slow_frames])

	EnemyManager.bench_off.clear()
	DamageNumbers.enabled = numbers_were
	TipPanel.set_enabled(tips_were)
	var text := "\n".join(_lines)
	var f := FileAccess.open(REPORT, FileAccess.WRITE)
	if f:
		f.store_string(text)
		f.close()
	if _bench:
		print(text)
		get_tree().quit()
		return
	DisplayServer.window_set_vsync_mode(vsync_was)
	Engine.max_fps = max_fps_was
	_world.queue_free()
	_world = null
	GameData.current_character = null
	_label.queue_free()
	_show_report(layer, text)


func _flag(key: String, on: bool) -> void:
	if on:
		EnemyManager.bench_off.erase(key)
	else:
		EnemyManager.bench_off[key] = true


var _casting := true
const HITCH_MS := 30.0


## Mide `seconds` con `n` enemigos y apunta cada fotograma lento con lo que más pesó en él.
func _hitches(label: String, n: int, seconds: float, before: Callable) -> void:
	_target = n
	Prof.start()
	var prev := {}
	var found := 0
	var worst := 0.0
	if before.is_valid():
		var b0 := Time.get_ticks_usec()
		before.call()
		_lines.append("  %-22s la carga bloquea %.0f ms (con la tarjeta de carga delante)" % [label, (Time.get_ticks_usec() - b0) / 1000.0])
	var t := 0.0
	var last := Time.get_ticks_usec()
	var frame := 0
	while t < seconds:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		t += ms / 1000.0
		frame += 1
		_tick()
		_world.player.invulnerable = true
		_label.text = "Prueba de rendimiento · %s" % label
		var snap: Dictionary = Prof.usec.duplicate()
		if ms > HITCH_MS:
			found += 1
			worst = maxf(worst, ms)
			var top := ""
			var top_ms := 0.0
			for key in snap:
				var d := (int(snap[key]) - int(prev.get(key, 0))) / 1000.0
				if d > top_ms:
					top_ms = d
					top = String(key)
			if found <= 6:
				_lines.append("  %-22s fotograma %3d (%.1f s): %4.0f ms · %s %.0f ms" % [label, frame, t, ms, top if top != "" else "nada de lo medido", top_ms])
		prev = snap
	Prof.stop()
	_lines.append("  %-22s %d tirones, el peor de %.0f ms" % [label, found, worst])


## Cuánto tarda en notarse un toque: del dedo en el joystick a que el personaje se mueve, y
## del dedo en el botón de la habilidad 1 a que sale. Ocho intentos de cada uno.
func _touch_response() -> String:
	_target = 0
	_world.enemies.clear_all()
	var player: Player = _world.player
	var hud: Hud = _world.ui.hud
	var view := get_viewport().get_visible_rect().size
	var used := [false]
	var on_use := func(_i: int) -> void: used[0] = true
	(_world.skills as SkillController).skill_used.connect(on_use)
	var out := PackedStringArray()
	for what in ["joystick", "habilidad"]:
		var frames_sum := 0
		var frames_max := 0
		var ms_sum := 0.0
		var lost := 0
		for trial in 8:
			var wait_until := Time.get_ticks_msec() + 1100 + trial * 7   # quieto y con la habilidad lista; el desfase cambia en cada intento
			while Time.get_ticks_msec() < wait_until:
				await get_tree().process_frame
				player.mana = player.unreserved_mana_max()
			var p0 := player.global_position
			used[0] = false
			var at: Vector2 = view * Vector2(0.2, 0.5) if what == "joystick" else hud.get_global_transform_with_canvas() * (hud.call("_slot_rect", 0) as Rect2).get_center()
			var t0 := Time.get_ticks_usec()
			_send_touch(7, at, true)
			if what == "joystick":
				_send_drag(7, at + Vector2(140, 0))
			var frames := 0
			while frames < 40:
				await get_tree().process_frame
				frames += 1
				if (what == "joystick" and player.global_position.distance_to(p0) > 0.5) or (what == "habilidad" and used[0]):
					break
			_send_touch(7, at, false)
			if frames >= 40:
				lost += 1
				continue
			frames_sum += frames
			frames_max = maxi(frames_max, frames)
			ms_sum += (Time.get_ticks_usec() - t0) / 1000.0
		var ok := maxi(1, 8 - lost)
		out.append("%s: %.1f fotogramas de media (máx. %d), %.0f ms%s" % [what, float(frames_sum) / ok, frames_max, ms_sum / ok, "" if lost == 0 else " · %d toques perdidos" % lost])
	(_world.skills as SkillController).skill_used.disconnect(on_use)
	return " · ".join(out)


func _send_touch(index: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = get_viewport().get_final_transform() * p
	e.pressed = pressed
	Input.parse_input_event(e)


func _send_drag(index: int, p: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = get_viewport().get_final_transform() * p
	Input.parse_input_event(e)


var _slow_frames := 0


## Mantiene `n` enemigos alrededor del jugador y mide `seconds` (tras WARMUP de asentarse).
func _measure(what: String, n: int, seconds: float) -> Dictionary:
	_target = n
	var enemies: EnemyManager = _world.enemies
	if enemies.count() > n:
		enemies.clear_all()
	_world.loot.clear_all()
	var rid := get_viewport().get_viewport_rid()
	var times := PackedFloat32Array()
	var sum := {"process": 0.0, "physics": 0.0, "cpu": 0.0, "gpu": 0.0, "calls": 0.0, "sim": 0.0, "draw": 0.0, "seen": 0.0}
	var t := -WARMUP
	var last := Time.get_ticks_usec()
	while t < seconds:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - last) / 1000000.0
		last = now
		t += dt
		_tick()
		_label.text = "Prueba de rendimiento · %s · %.0f fps" % [what, Engine.get_frames_per_second()]
		if t < 0.0:
			continue
		if not Prof.on:
			Prof.start()
		times.append(dt * 1000.0)
		if dt > 0.05:
			_slow_frames += 1
		sum["process"] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		sum["physics"] += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		sum["cpu"] += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		sum["gpu"] += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		sum["calls"] += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		sum["sim"] += enemies.last_simulation_ms
		sum["draw"] += enemies.last_draw_ms
		sum["seen"] += enemies.last_drawn_count
	var prof := Prof.stop()
	var frames := maxi(1, times.size())
	times.sort()
	var total := 0.0
	for x in times:
		total += x
	var slow := maxi(1, frames / 100)   # el 1 % más lento
	var slow_sum := 0.0
	for k in slow:
		slow_sum += times[frames - 1 - k]
	var m := {"ms": total / frames, "fps": 1000.0 * frames / maxf(total, 0.001), "low": 1000.0 / maxf(slow_sum / slow, 0.001), "worst": times[frames - 1]}
	for key in sum:
		m[key] = float(sum[key]) / frames
	for key in prof:   # ms por fotograma de cada función medida
		prof[key] = float(prof[key]) / 1000.0 / frames
	m["prof"] = prof
	return m


## Un fotograma de la prueba: reponer enemigos, lanzar habilidades y cerrar lo que estorbe.
func _tick() -> void:
	_frame += 1
	var enemies: EnemyManager = _world.enemies
	var player: Player = _world.player
	var ui: GameUI = _world.ui
	_world.set("_since_save", -9999.0)
	if ui.cutscene.visible:
		ui.cutscene.call("_finish")
	if ui.dialogue_box.visible:
		ui.dialogue_box.close()
	if ui.is_choosing():
		for b in (ui.get("_choice_panel") as Node).find_children("*", "Button", true, false):
			(b as Button).pressed.emit()
			break
	get_tree().paused = false
	var missing := mini(8, _target - enemies.count())
	for k in missing:
		var at := player.global_position + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(150.0, 420.0)
		enemies.spawn(_world.zone.free_spot_near(at), Rarity.Enemy.ELITE if _rng.randf() < 0.06 else Rarity.Enemy.NORMAL)
	player.mana = player.unreserved_mana_max()
	if _casting and _frame % 10 == 0:
		Gamepad.active = true   # apunta al enemigo más cercano
		(_world.skills as SkillController).try_use((_frame / 10) % Inventory.HOTBAR_SIZE)


static func _header() -> String:
	return "%-30s %6s %7s %7s %8s %8s %8s %8s %8s %7s %6s %6s %5s" % ["", "fps", "1% bajo", "peor ms", "ms/fot.", "guiones", "física", "dib. CPU", "dib. GPU", "llamad.", "simul.", "_draw", "vistos"]


static func _row(label: String, m: Dictionary) -> String:
	return "%-30s %6.0f %7.0f %7.0f %8.1f %8.1f %8.1f %8.1f %8.1f %7.0f %6.1f %6.1f %5.0f" % [label, m["fps"], m["low"], m["worst"], m["ms"],
		m["process"], m["physics"], m["cpu"], m["gpu"], m["calls"], m["sim"], m["draw"], m["seen"]]


func _show_report(layer: CanvasLayer, text: String) -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.04, 0.06, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 24)
	box.add_theme_constant_override("separation", 12)
	layer.add_child(box)
	var title := Label.new()
	title.text = "Prueba de rendimiento terminada"
	title.add_theme_font_size_override("font_size", 28)
	box.add_child(title)
	var note := Label.new()
	note.text = "Toca «Copiar informe» y pégalo en un mensaje. También queda guardado en el juego."
	box.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	var body := Label.new()
	body.text = text
	body.add_theme_font_size_override("font_size", 13)
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "DejaVu Sans Mono", "Droid Sans Mono", "monospace"])
	body.add_theme_font_override("font", mono)
	scroll.add_child(body)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	box.add_child(row)
	var copy := UiStyle.button("Copiar informe", func() -> void: pass, 260)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(text)
		copy.text = "Copiado")
	row.add_child(copy)
	row.add_child(UiStyle.button("Volver al menú", func() -> void: get_tree().change_scene_to_file(GameData.MAIN_MENU_SCENE), 260))
	if OS.get_cmdline_user_args().has("captura"):   # para docs/capturas (sale solo)
		await get_tree().create_timer(0.5).timeout
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://capturas/"))
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("user://capturas/277_informe.png"))
		get_tree().quit()
