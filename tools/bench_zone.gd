extends Node
## Mide los FPS dentro de una zona de combate (T275b): la zona generada más grande del
## juego, con todas sus manadas, hecha con el generador de antes de T274 (0), para 1
## jugador y para 4, con la misma semilla. Sin vsync ni tope de FPS. Imprime una línea por
## variante (tamaño, enemigos, FPS, ms por fotograma y ms de simulación de enemigos) y
## guarda una captura del juego y otra del mapa grande en user://capturas/275b_*.png.
##
## Uso:  Godot_v4.7.2-stable_win64_console.exe --path . res://tools/bench_zone.tscn
## Como en el celular:  --rendering-method mobile res://tools/bench_zone.tscn -- movil
## Otra zona:  ... -- zona=zona4

const OUT := "user://capturas/"
const WARMUP := 2.0
const MEASURE := 4.0
const SEED := 27552

var _world: Node


func _ready() -> void:
	AutoSync.suspended = true
	get_window().size = Vector2i(1600, 900)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if OS.get_cmdline_user_args().has("movil"):
		GameSettings.force_mobile = true
		GraphicsQuality.level = int(GameSettings.MOBILE_DEFAULTS["graphics/quality"])
	print("renderizador: ", RenderingServer.get_current_rendering_method(), " · móvil: ", GameSettings.is_mobile())
	_run.call_deferred()


func _run() -> void:
	var gd: Node = get_node("/root/GameData")
	var zone_id := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("zona="):
			zone_id = a.trim_prefix("zona=")
	if zone_id == "":
		var best := 0.0
		for id in gd.zones:
			var def: Dictionary = gd.zones[id]
			if not ZoneLayout.applies_to(def) or not (def.get("enemies") is Dictionary):
				continue
			var area := float(def["size"][0]) * float(def["size"][1])
			if area > best:
				best = area
				zone_id = id
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tips_were := TipPanel.enabled()
	TipPanel.set_enabled(false)
	for n in [0, 1, 4]:
		ZoneLayout.force_players = n
		var c: CharacterData = gd.create_character("Medida", &"guerrero", CharacterAppearance.default(), false)
		c.set_level(int(gd.zones[zone_id].get("level", 1)) + 5)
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
		await get_tree().create_timer(0.5).timeout
		_world.instances.forget(zone_id)
		_world._forced_seed = -1
		_world.travel_to(zone_id, "")
		await get_tree().create_timer(0.3).timeout
		# La misma semilla en las tres variantes: se rehace la zona con ella.
		_world.instances.store(zone_id, {"seed": SEED}, _world._now())
		_world.travel_to(zone_id, "")
		_world.player.invulnerable = true
		await get_tree().create_timer(WARMUP).timeout
		var frames := 0
		var sim := 0.0
		var start := Time.get_ticks_usec()
		while Time.get_ticks_usec() - start < int(MEASURE * 1000000.0):
			await get_tree().process_frame
			frames += 1
			sim += float(_world.enemies.last_simulation_ms)
		var secs := (Time.get_ticks_usec() - start) / 1000000.0
		var zone: Zone = _world.zone
		var label := ["antes", "1 jugador", "", "", "4 jugadores"][n] as String
		print("%-12s %-12s %5.0f x %-5.0f px  %4d enemigos  %4d obstáculos  %6.0f fps  %.2f ms/fotograma  %.2f ms de enemigos" % [zone_id, label,
			zone.rect.size.x, zone.rect.size.y, _world.enemies.count(), zone.obstacles.size(), frames / secs, secs * 1000.0 / maxi(frames, 1), sim / maxi(frames, 1)])
		var tag := ["antes", "1", "", "", "4"][n] as String
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "275b_juego_%s.png" % tag))
		_world.ui.world_map.explored.fill(1)
		_world.ui.world_map.toggle()
		await get_tree().create_timer(0.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(OUT + "275b_mapa_%s.png" % tag))
		_world.ui.world_map.toggle()
	ZoneLayout.force_players = -1
	TipPanel.set_enabled(tips_were)
	get_tree().quit()
