class_name TitleScreen
extends Control
## Pantalla de título: logo de «Path Overflow», lluvia de binario, snippets de
## código flotando, un grafo de git roto, bugs cruzando la pantalla, un rack de
## servidores echando vapor y un café humeante. Con música. Abajo, los botones:
## «Continuar», «Entrar» (la lista de personajes), «Opciones» y «Salir».

const SNIPPETS := [
	"console.log('hola, egresado');", "git push --force origin main", "sudo rm -rf /bugs",
	"while (true) { farmear(); }", "// TODO: sobrevivir", "Segmentation fault (core dumped)",
	"npm install esperanza", "404: Héroe no encontrado", "System.out.println(\"ayuda\");",
	"git blame --everyone", "SELECT * FROM esperanza; -- 0 rows", "throw new Error('motivación');",
	"merge conflict in vida.gd", "docker run --rm egresado", "if (lunes) { return; }",
]
const ENEMY_ATLAS := preload("res://assets/sprites/enemies/enemies.png")

var _time := 0.0
var _rng := RandomNumberGenerator.new()
var _columns: Array[Dictionary] = []     # lluvia de binario
var _snippets: Array[Dictionary] = []    # textos flotando
var _bugs: Array[Dictionary] = []        # bichos cruzando
## Ciudad de servidores (T96): dos capas de edificios-rack con ventanas que parpadean,
## que se desplazan despacio (la lejana, más despacio).
var _city: Array = [[], []]
const CITY_SPEED := [6.0, 14.0]
var _logo: GameLogo
var _leaving := false
var _update: UpdatePanel
var _continue: Button
var _enter: Button
var _buttons: VBoxContainer
var _options: UiWindow
var _quit_dialog: UiModal


func _ready() -> void:
	_rng.randomize()
	theme = UiStyle.make_theme()
	MusicPlayer.play_title()
	_logo = GameLogo.new()
	add_child(_logo)
	_logo.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_logo.offset_bottom = -120.0
	_logo.logo_scale = 1.15
	GameVersion.add_label(self)   # «v3.1» abajo a la derecha (T139)
	# ¿Hay una versión más nueva? (T140): el panel «Nueva versión» encima de la versión (T232).
	UpdateCheck.confirm_installed(GameVersion.full())   # ¿entró la que se mandó instalar? (permiso dado)
	UpdateCheck.cleanup()   # el APK de la actualización que ya se instaló (T232)
	var updates := UpdateCheck.new()
	add_child(updates)
	updates.found.connect(show_update)
	updates.check()
	_add_buttons()
	_init_effects()
	# T243: al abrir el juego, la partida se iguala sola con la nube (si hay cuenta).
	GameData.auto_sync().playing = false
	GameData.auto_sync().run()
	_fade_in()


## T183: al abrir el juego la pantalla sale de negro (no aparece entera en el primer
## fotograma); el aviso «pulsa una tecla» espera a que termine.
const FADE_IN := 0.8

func _fade_in() -> void:
	var veil := ColorRect.new()
	veil.color = ScreenTransition.COLOR
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var tw := veil.create_tween()
	tw.tween_property(veil, "color:a", 0.0, FADE_IN).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(veil.queue_free)


## Botones del título (antes, «pulsa cualquier tecla»: en el celular las teclas de
## volumen contaban como pulsar y te sacaban de aquí). «Continuar» (T154: el último
## personaje jugado, donde lo dejaste; sin personajes no aparece), y debajo «Entrar»
## (la lista de personajes), «Opciones» y «Salir». El principal, dorado y con el foco:
## Enter, Espacio o el botón A del mando lo pulsan.
func _add_buttons() -> void:
	_buttons = VBoxContainer.new()
	_buttons.add_theme_constant_override("separation", 12)
	add_child(_buttons)
	var saves := CharacterSaves.list_all()
	if not saves.is_empty():
		var id := String(saves[0].get("id", ""))
		_continue = UiStyle.button(CharacterSaves.continue_label(saves[0], GameData.zones), func() -> void: _continue_with(id), 0)
		_continue.custom_minimum_size = Vector2(440, 58)
		_continue.add_theme_font_size_override("font_size", 20)
		TouchPointer.gold(_continue)
		_buttons.add_child(_continue)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_child(row)
	_enter = _menu_button("Entrar", _go_menu)
	if _continue == null:
		TouchPointer.gold(_enter)
	row.add_child(_enter)
	row.add_child(_menu_button("Opciones", open_options))
	row.add_child(_menu_button("Salir", ask_quit))
	_buttons.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 54)
	_buttons.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_buttons.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# Entran cuando la pantalla ya salió de negro (T183).
	_buttons.modulate.a = 0.0
	var tw := _buttons.create_tween()
	tw.tween_interval(FADE_IN * 0.6)
	tw.tween_property(_buttons, "modulate:a", 1.0, 0.35)
	primary_button().grab_focus.call_deferred()


func _menu_button(text: String, callback: Callable) -> Button:
	var b := UiStyle.button(text, callback, 160)
	b.custom_minimum_size.y = 52
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 18)
	return b


## El botón que pulsa Enter: «Continuar» si hay partida; si no, «Entrar».
func primary_button() -> Button:
	return _continue if _continue != null else _enter


func _go_menu() -> void:
	if _leaving or _downloading():
		return
	_leaving = true
	ScreenTransition.change_scene(get_tree(), GameData.MAIN_MENU_SCENE)   # barrido de píxeles (T96)


## Opciones desde el título: sonido, tamaño de interfaz y avisos de versión (lo demás
## sigue en la pausa, dentro de la partida).
func open_options() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.custom_minimum_size.x = 420
	box.add_child(UiStyle.section_header("Sonido"))
	box.add_child(UiStyle.slider_row("Música", 0.0 if MusicPlayer.muted else MusicPlayer.music_volume,
		func(v: float) -> void:
			if MusicPlayer.muted and v > 0.0:
				MusicPlayer.toggle_mute()
			MusicPlayer.set_volume(v), 420))
	box.add_child(UiStyle.slider_row("Efectos", Sfx.sfx_volume(), func(v: float) -> void: Sfx.set_volume("sfx", v), 420))
	box.add_child(UiStyle.slider_row("Ambiente", Sfx.ambient_volume(), func(v: float) -> void: Sfx.set_volume("ambient", v), 420))
	box.add_child(UiStyle.slider_row("Voces", DialogueBox.voice_volume(),
		func(v: float) -> void: GameSettings.set_value("dialogue", "voice_volume", v), 420))
	box.add_child(UiStyle.section_header("Pantalla"))
	var ui_size := UiStyle.button("Interfaz: %d %%" % roundi(GameUI.ui_scale() * 100.0), func() -> void: pass, 0)
	ui_size.custom_minimum_size.y = 46
	ui_size.tooltip_text = "Agranda o achica los menús, el HUD y los textos (el mundo se ve igual)."
	ui_size.pressed.connect(func() -> void:
		var k := GameUI.UI_SCALES.find(MainMenu._closest_scale(GameUI.ui_scale()))
		GameSettings.set_value("interface", "scale", GameUI.UI_SCALES[(k + 1) % GameUI.UI_SCALES.size()])
		ui_size.text = "Interfaz: %d %%" % roundi(GameUI.ui_scale() * 100.0)
		_options._fit())   # la propia ventana enseña el tamaño nuevo
	box.add_child(ui_size)
	var updates := UiStyle.button("", func() -> void: pass, 0)
	updates.custom_minimum_size.y = 46
	var refresh := func() -> void: updates.text = "Buscar actualizaciones: " + ("sí" if UpdateCheck.enabled() else "no")
	updates.pressed.connect(func() -> void:
		UpdateCheck.set_enabled(not UpdateCheck.enabled())
		refresh.call())
	refresh.call()
	box.add_child(updates)
	box.add_child(UiStyle.label("Controles, gráficos y accesibilidad están en la pausa, dentro de la partida.", 13, UiStyle.MUTED))
	_options = UiWindow.new()
	_options.title = "Opciones"
	_options.set_content(box)
	_options.close_requested.connect(func() -> void:
		_options.queue_free()
		primary_button().grab_focus.call_deferred())
	add_child(_options)


## T232: salir del título a media descarga la cortaría.
func _downloading() -> bool:
	return _update != null and _update.state == UpdatePanel.State.DOWNLOADING


func _continue_with(id: String) -> void:
	if _leaving or _downloading():
		return
	var c := GameData.load_character(id)
	if c == null:
		_continue.text = "No se pudo cargar: entra por la lista"
		return
	_leaving = true
	GameData.current_character = c
	GameData.auto_sync().playing = true   # T243: mientras se juega no se trae nada de la nube
	ScreenTransition.change_scene(get_tree(), GameData.WORLD_SCENE)


## Botón Atrás de Android (T141): preguntar antes de salir (no «continuar»).
func ask_quit() -> void:
	_quit_dialog = GameData.quit_dialog(self)


## Panel «Nueva versión» (T232) abajo a la derecha, encima de la versión: en Android
## descarga e instala desde el juego; en PC abre la página de la descarga.
func show_update(info: Dictionary) -> void:
	if _update:
		return
	_update = UpdatePanel.new(info)
	add_child(_update)
	_update.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_update.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_update.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_update.offset_left = -16.0   # (ancho y alto: los del panel, creciendo hacia arriba a la izquierda)
	_update.offset_right = -16.0
	_update.offset_top = -40.0   # encima de la versión
	_update.offset_bottom = -40.0


## Al cambiar el tamaño de la ventana o girar el celular, la lluvia, los textos y la
## ciudad se vuelven a repartir (T186): antes quedaban huecos.
func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and not _columns.is_empty():
		_init_effects()


func _init_effects() -> void:
	var view := size if size.x > 0.0 else get_viewport_rect().size
	_columns.clear()
	_snippets.clear()
	_bugs.clear()
	_city = [[], []]
	for x in range(0, int(view.x), 22):
		_columns.append({"x": float(x), "y": _rng.randf_range(-view.y, view.y), "speed": _rng.randf_range(40, 140),
			"length": _rng.randi_range(6, 18), "seed": _rng.randi()})
	for k in 9:
		_snippets.append(_new_snippet(view, true))
	for k in 3:
		_bugs.append(_new_bug(view))
	for layer in 2:
		var x := -40.0
		while x < view.x + 200.0:
			var w := _rng.randf_range(50, 110) if layer == 0 else _rng.randf_range(70, 150)
			var h := _rng.randf_range(0.18, 0.34) * view.y if layer == 0 else _rng.randf_range(0.12, 0.26) * view.y
			var seed_value := _rng.randi()
			_city[layer].append({"x": x, "w": w, "h": h, "seed": seed_value, "antenna": _rng.randf() < 0.35,
				"windows": city_windows(w, h, seed_value)})
			x += w + _rng.randf_range(6, 26)


## Ventanas (LEDs) de un edificio, calculadas una vez (T186): [posición, fase]. Antes se
## creaba un generador de números al azar por edificio en cada fotograma.
static func city_windows(w: float, h: float, seed_value: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := []
	for r in int(h / 18.0):
		for c in int(w / 14.0):
			var phase := rng.randf()
			if rng.randf() < 0.45:
				continue
			out.append([Vector2(6 + c * 14.0, 10 + r * 18.0), phase])
	return out


func _new_snippet(view: Vector2, anywhere := false) -> Dictionary:
	return {"text": SNIPPETS[_rng.randi_range(0, SNIPPETS.size() - 1)], "x": _rng.randf_range(20, view.x - 320),
		"y": _rng.randf_range(0, view.y) if anywhere else view.y + 20.0, "speed": _rng.randf_range(12, 30),
		"alpha": _rng.randf_range(0.12, 0.3)}


func _new_bug(view: Vector2) -> Dictionary:
	var from_left := _rng.randf() < 0.5
	return {"x": -60.0 if from_left else view.x + 60.0, "y": _rng.randf_range(view.y * 0.62, view.y * 0.92),
		"dir": 1.0 if from_left else -1.0, "speed": _rng.randf_range(50, 110), "row": [0, 2, 3][_rng.randi_range(0, 2)]}


func _process(delta: float) -> void:
	_time += delta
	var view := size
	for c in _columns:
		c["y"] += c["speed"] * delta
		if c["y"] - c["length"] * 16.0 > view.y:
			c["y"] = _rng.randf_range(-200.0, 0.0)
	for i in _snippets.size():
		_snippets[i]["y"] -= _snippets[i]["speed"] * delta
		if _snippets[i]["y"] < -30.0:
			_snippets[i] = _new_snippet(view)
	for i in _bugs.size():
		_bugs[i]["x"] += _bugs[i]["dir"] * _bugs[i]["speed"] * delta
		if _bugs[i]["x"] < -80.0 or _bugs[i]["x"] > view.x + 80.0:
			_bugs[i] = _new_bug(view)
	for layer in 2:
		var row: Array = _city[layer]
		if row.is_empty():
			continue
		var right: float = row.reduce(func(m: float, b: Dictionary) -> float: return maxf(m, b["x"] + b["w"]), -INF)
		for b in row:
			b["x"] -= CITY_SPEED[layer] * delta
			if b["x"] + b["w"] < -20.0:
				b["x"] = right + _rng.randf_range(6, 26)   # vuelve a entrar por la derecha
				right = b["x"] + b["w"]
	queue_redraw()


## Ya no se sale de aquí con cualquier tecla o toque (las de volumen del celular
## contaban): solo con los botones. Esc pregunta si salir, como el Atrás de Android.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and not UiModal.is_open() and not _leaving:
		get_viewport().set_input_as_handled()
		ask_quit()


func _draw() -> void:
	var view := size
	draw_rect(Rect2(Vector2.ZERO, view), UiStyle.BG)
	# Cielo: un resplandor verdoso de pantallas sobre el horizonte.
	for k in 10:
		var hy := view.y * (0.45 + k * 0.05)
		draw_rect(Rect2(0, hy, view.x, view.y * 0.05 + 1.0), Color(UiStyle.ACCENT, 0.008 * k))
	_draw_city()
	_draw_logo_glow(view)
	var font := get_theme_default_font()
	# Lluvia de binario.
	for c in _columns:
		for k in int(c["length"]):
			var y: float = c["y"] - k * 16.0
			if y < -16.0 or y > view.y:
				continue
			var bit := "1" if (int(c["seed"]) + k + int(_time * 6.0)) % 3 == 0 else "0"
			var alpha: float = (1.0 - float(k) / c["length"]) * (0.5 if k == 0 else 0.22)
			draw_string(font, Vector2(c["x"], y), bit, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.25, 0.95, 0.45, alpha))
	# Snippets flotando.
	for snip in _snippets:
		draw_string(font, Vector2(snip["x"], snip["y"]), snip["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(UiStyle.MUTED, snip["alpha"]))
	_draw_git_graph(Vector2(70, view.y * 0.18), font)
	_draw_server_rack(Vector2(view.x - 170, view.y - 300))
	_draw_coffee(Vector2(150, view.y - 120))
	for b in _bugs:
		_draw_bug(b)
	# Viñeta.
	for k in 8:
		var a := 0.06 * (8 - k) / 8.0
		draw_rect(Rect2(Vector2.ZERO, Vector2(view.x, 26.0 * (8 - k))), Color(0, 0, 0, a))
		draw_rect(Rect2(Vector2(0, view.y - 26.0 * (8 - k)), Vector2(view.x, 26.0 * (8 - k))), Color(0, 0, 0, a))
	# Indicación parpadeante y versión.
	draw_string(font, Vector2(16, view.y - 16), "compilado con café · inestable, como el código", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, UiStyle.MUTED)


## Ciudad de servidores (T96): siluetas de racks-rascacielos con ventanas (LEDs) que
## parpadean y alguna antena con luz roja. La capa lejana, más oscura y azulada.
func _draw_city() -> void:
	var view := size
	for layer in 2:
		var body := Color("0d1016") if layer == 0 else Color("10131b")
		var tint := Color(0.35, 0.55, 0.8, 0.35) if layer == 0 else Color(0.3, 1.0, 0.5, 0.55)
		var ground := view.y - (90.0 if layer == 0 else 40.0)
		for b in _city[layer]:
			var rect := Rect2(b["x"], ground - b["h"], b["w"], b["h"] + 120.0)
			if rect.end.x < 0.0 or rect.position.x > view.x:
				continue
			draw_rect(rect, body)
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, 2.0)), Color(tint, 0.25))
			for win in b["windows"]:
				var phase: float = win[1]
				var on := sin(_time * (0.6 + phase * 1.5) + phase * 40.0) > -0.3
				draw_rect(Rect2(rect.position + win[0], Vector2(6, 3)), Color(tint, tint.a * (1.0 if on else 0.15)))
			if b["antenna"]:
				var top := Vector2(rect.position.x + rect.size.x * 0.5, rect.position.y)
				draw_line(top, top + Vector2(0, -26), body.lightened(0.15), 2.0)
				var blink := 0.5 + 0.5 * sin(_time * 2.4 + float(b["seed"] % 7))
				draw_circle(top + Vector2(0, -27), 2.5, Color(1.0, 0.3, 0.25, 0.4 + 0.6 * blink))


## Resplandor que late detrás del logo (T96).
func _draw_logo_glow(view: Vector2) -> void:
	var center := Vector2(view.x / 2.0, (view.y - 120.0) / 2.0)
	var pulse := 0.5 + 0.5 * sin(_time * 1.3)
	draw_set_transform(center, 0.0, Vector2(1.0, 0.42))
	for k in 8:
		var r := 520.0 * (1.0 - k * 0.11)
		draw_circle(Vector2.ZERO, r, Color(0.85, 0.6, 0.2, (0.012 + 0.008 * pulse) * (k + 1) / 8.0))
	draw_set_transform(Vector2.ZERO)


## Grafo de git: main, una rama de feature y el commit que lo rompió todo.
func _draw_git_graph(origin: Vector2, font: Font) -> void:
	var main_x := origin.x
	var branch_x := origin.x + 34.0
	var step := 46.0
	var color_main := Color("5cb85c")
	var color_branch := Color("4b8bd6")
	draw_line(origin, origin + Vector2(0, step * 8), Color(color_main, 0.6), 3.0)
	draw_line(origin + Vector2(0, step * 2), Vector2(branch_x, origin.y + step * 3), Color(color_branch, 0.6), 3.0)
	draw_line(Vector2(branch_x, origin.y + step * 3), Vector2(branch_x, origin.y + step * 5), Color(color_branch, 0.6), 3.0)
	draw_line(Vector2(branch_x, origin.y + step * 5), origin + Vector2(0, step * 6), Color(color_branch, 0.6), 3.0)
	var labels := ["init", "añade login", "fix login", "feature/monolito", "más monolito", "MERGE", "hotfix viernes 18:00", "push --force"]
	for k in 8:
		var on_branch := k >= 3 and k <= 4
		var p := Vector2(branch_x if on_branch else main_x, origin.y + step * k + (step * 0.5 if on_branch else 0.0))
		var last := k == 7
		var c := Color("e06c6c") if last else (color_branch if on_branch else color_main)
		var pulse := (0.5 + 0.5 * sin(_time * 5.0)) if last else 1.0
		draw_circle(p, 7.0, Color(c, 0.4 + 0.6 * pulse))
		draw_string(font, p + Vector2(16, 5), labels[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(c, 0.55))
	draw_string(font, origin + Vector2(-8, step * 7 + 30), "HEAD -> main (roto)", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("e06c6c"))


func _draw_server_rack(p: Vector2) -> void:
	var box := Rect2(p, Vector2(110, 210))
	draw_rect(box, Color("191c23"))
	draw_rect(box, Color("3a3f4a"), false, 2.0)
	for k in 9:
		var y := p.y + 12.0 + k * 22.0
		draw_rect(Rect2(Vector2(p.x + 8, y), Vector2(94, 16)), Color("23262e"))
		for led in 3:
			var on := sin(_time * (3.0 + k * 0.7 + led) + k) > 0.2
			draw_circle(Vector2(p.x + 80 + led * 7, y + 8), 2.0, (Color("3cff6a") if led != 2 else Color("e06c6c")) if on else Color("1a2a1a"))
	# Vapor: el servidor se está cociendo.
	for k in 4:
		var phase := fmod(_time * 0.35 + k * 0.25, 1.0)
		draw_circle(p + Vector2(30 + k * 18 + sin(_time + k) * 6.0, -10.0 - phase * 70.0), 8.0 + phase * 10.0, Color(0.8, 0.8, 0.85, 0.12 * (1.0 - phase)))


func _draw_coffee(p: Vector2) -> void:
	ItemIcons.draw(self, Rect2(p - Vector2(40, 40), Vector2(80, 80)), "flask_coffee", Color.WHITE, false)
	for k in 3:
		var phase := fmod(_time * 0.5 + k * 0.33, 1.0)
		var q := p + Vector2(-8 + k * 9 + sin(_time * 2.0 + k) * 4.0, -36.0 - phase * 50.0)
		draw_line(q, q + Vector2(sin(_time * 3.0 + k) * 4.0, -10.0), Color(1, 1, 1, 0.35 * (1.0 - phase)), 2.0, true)


func _draw_bug(b: Dictionary) -> void:
	var region := EnemySheet.region(int(b["row"]), EnemySheet.Dir.SIDE, EnemySheet.column_for("walk", _time))
	var dest := Rect2(Vector2(b["x"], b["y"]) - Vector2(32, 32), Vector2(64, 64))
	if b["dir"] < 0.0:
		dest = Rect2(dest.position + Vector2(64, 0), Vector2(-64, 64))  # mirando a la izquierda
	draw_texture_rect_region(ENEMY_ATLAS, dest, region, Color(1, 1, 1, 0.85))
