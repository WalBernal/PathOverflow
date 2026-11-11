class_name UpdatePanel
extends PanelContainer
## Panel «Nueva versión» de la pantalla de título (T232; antes, un botón pequeño encima
## de la versión). Tarjeta como las ventanas del juego, con un resplandor turquesa que
## late, una flecha de descarga que rebota y un botón grande dorado.
## En Android el juego descarga el APK él mismo (con barra) y abre el aviso de instalación
## de Android: el permiso «instalar apps de esta fuente» se pide una sola vez, desde aquí.
## En PC el botón abre la página de la última versión en el navegador.

enum State { IDLE, DOWNLOADING, PERMISSION, READY, ERROR }

const WIDTH := 380.0

var info: Dictionary
var state := State.IDLE
var _time := 0.0
var _http: HTTPRequest
var _button: Button
var _bar: ProgressBar
var _status: Label
var _icon: Control
var _asked := false   # ya se mandó al jugador al ajuste de Android del permiso


func _init(update_info: Dictionary) -> void:
	info = update_info


func _ready() -> void:
	var box := UiStyle.window_style()
	box.border_color = UiStyle.ACCENT
	box.set_border_width_all(2)
	box.shadow_color = Color(UiStyle.ACCENT, 0.35)
	box.shadow_size = 16
	box.shadow_offset = Vector2.ZERO
	add_theme_stylebox_override("panel", box)
	custom_minimum_size.x = WIDTH
	mouse_filter = Control.MOUSE_FILTER_STOP
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	add_child(col)
	# Cabecera: flecha que rebota + «NUEVA VERSIÓN» y la versión en grande.
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	col.add_child(head)
	_icon = Control.new()
	_icon.custom_minimum_size = Vector2(52, 52)
	_icon.draw.connect(_draw_icon)
	head.add_child(_icon)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	titles.add_child(UiStyle.label("NUEVA VERSIÓN", 13, UiStyle.ACCENT))
	titles.add_child(UiStyle.label("%s ya está aquí" % GameVersion.short(String(info.get("version", ""))), 24, UiStyle.TEXT))
	var notes := String(info.get("notes", ""))
	if notes != "":
		var n := UiStyle.label(notes, 14, UiStyle.MUTED)
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		n.max_lines_visible = 3
		n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		n.custom_minimum_size.x = WIDTH - 40.0
		col.add_child(n)
	_bar = ProgressBar.new()
	_bar.custom_minimum_size.y = 14
	_bar.show_percentage = false
	_bar.add_theme_stylebox_override("background", _bar_box(UiStyle.PANEL_LIGHT))
	_bar.add_theme_stylebox_override("fill", _bar_box(UiStyle.ACCENT))
	_bar.visible = false
	col.add_child(_bar)
	_status = UiStyle.label("", 14, UiStyle.TEXT)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH - 40.0
	_status.visible = false
	col.add_child(_status)
	_button = UiStyle.button("", _on_button, 0)
	_button.focus_mode = Control.FOCUS_NONE
	_button.custom_minimum_size = Vector2(WIDTH - 40.0, 60)
	_button.add_theme_font_size_override("font_size", 22)
	TouchPointer.gold(_button)
	col.add_child(_button)
	_show_state(State.IDLE)
	(func() -> void: UiMotion.window_in(self)).call_deferred()   # ya con su tamaño
	Sfx.play("ui_open", -12.0)


func _bar_box(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(6)
	return s


func button_text() -> String:
	return _button.text


func _show_state(s: State, message := "") -> void:
	state = s
	_bar.visible = s == State.DOWNLOADING
	_status.visible = message != ""
	_status.text = message
	_button.disabled = s == State.DOWNLOADING
	match s:
		State.IDLE:
			_button.text = "ACTUALIZAR AHORA" if UpdateCheck.installs_itself() else "DESCARGAR"
		State.DOWNLOADING:
			_button.text = "Descargando…"
		State.PERMISSION:
			_button.text = "DAR PERMISO"
		State.READY:
			_button.text = "INSTALAR"
		State.ERROR:
			_button.text = "REINTENTAR"


func _on_button() -> void:
	match state:
		State.IDLE, State.ERROR:
			if UpdateCheck.installs_itself():
				_download()
			else:
				OS.shell_open(UpdateCheck.release_page(String(info.get("url", ""))))
		State.PERMISSION:
			# Ya dado (p. ej. al volver de los ajustes): directo a instalar. Si no, se
			# abre el ajuste de Android y al volver se sigue solo (_notification).
			_asked = true
			if UpdateCheck.request_install_permission():
				_install()
		State.READY:
			_install()


func _download() -> void:
	if _http != null:
		return
	UpdateCheck.cleanup()
	_http = HTTPRequest.new()
	_http.download_file = ProjectSettings.globalize_path(UpdateCheck.APK_PATH)
	_http.max_redirects = 8   # releases/latest/download/... redirige al archivo
	_http.use_threads = true
	add_child(_http)
	_http.request_completed.connect(_on_downloaded)
	_bar.value = 0.0
	if _http.request(String(info.get("url", ""))) != OK:
		_fail()
		return
	_show_state(State.DOWNLOADING, "Preparando la descarga…")


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_http.queue_free()
	_http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or not UpdateCheck.looks_like_apk(UpdateCheck.APK_PATH):
		_fail()
		return
	_after_download()


func _fail() -> void:
	if _http != null:
		_http.queue_free()
		_http = null
	UpdateCheck.cleanup()
	_show_state(State.ERROR, "No se pudo descargar. Revisa tu conexión e inténtalo otra vez.")


## Descargado: si Android ya deja instalar, directo al aviso; si no, explicar el permiso.
func _after_download() -> void:
	if UpdateCheck.has_install_permission():
		_install()
	else:
		_show_state(State.PERMISSION, "Android pide permitir que Path Overflow instale actualizaciones. Solo esta vez: activa «Permitir de esta fuente» y vuelve.")


func _install() -> void:
	if UpdateCheck.open_installer(String(info.get("version", ""))):
		_show_state(State.READY, ready_text(OS.get_model_name()))
	else:
		_show_state(State.ERROR, "No se pudo abrir el instalador. Inténtalo otra vez.")


## Lo que dice el panel con el instalador ya abierto. En los Samsung, el «Bloqueador
## automático» de One UI impide instalar cualquier cosa que no venga de una tienda,
## aunque el permiso «instalar apps desconocidas» esté dado, y ninguna app puede
## saltárselo ni saber si está encendido: se explica dónde se apaga.
static func ready_text(model: String) -> String:
	var text := "Toca «Actualizar» en el aviso de Android. Tus partidas se conservan."
	if is_samsung(model):
		text += "\nSi sale «Aplicaciones desconocidas bloqueadas»: Ajustes → Seguridad y privacidad → Bloqueador automático → apagar, y vuelve a tocar INSTALAR. Después puedes encenderlo otra vez."
	return text


## Los Galaxy se llaman «SM-…» (o traen «samsung» en el nombre).
static func is_samsung(model: String) -> bool:
	var m := model.to_lower()
	return m.begins_with("sm-") or m.contains("samsung") or m.contains("galaxy")


## Al volver de los ajustes de Android se abre el instalador sin tocar nada más. No se
## puede saber desde aquí si el permiso se dio (ver UpdateCheck.has_install_permission):
## si no se dio, el propio instalador de Android lo dice y ofrece ir al ajuste.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and state == State.PERMISSION and _asked:
		_asked = false
		_install()


func _process(delta: float) -> void:
	_time += delta
	if _http != null:
		var total := _http.get_body_size()
		var done := _http.get_downloaded_bytes()
		_bar.value = 100.0 * done / total if total > 0 else 0.0
		_status.text = "Descargando %s" % UpdateCheck.progress_text(done, total)
	# El resplandor late (más fuerte sin tocar aún).
	var box := get_theme_stylebox("panel") as StyleBoxFlat
	if box:
		var pulse := 0.5 + 0.5 * sin(_time * (3.0 if state == State.IDLE else 1.5))
		box.shadow_size = int(12 + 10 * pulse)
		box.shadow_color = Color(UiStyle.ACCENT, 0.2 + 0.25 * pulse)
	_icon.queue_redraw()
	queue_redraw()


func _draw() -> void:
	# Raya del acento arriba a la izquierda y el grafo de tres nodos, como las ventanas.
	draw_rect(Rect2(UiStyle.RADIUS, 0, minf(90.0, size.x * 0.3), 3), UiStyle.ACCENT)
	UiStyle.draw_graph_motif(self, size - Vector2(18, 16))


## Flecha de descarga sobre una bandeja, dentro de un círculo; rebota mientras espera.
func _draw_icon() -> void:
	var c := _icon.size / 2.0
	_icon.draw_circle(c, 25.0, Color(UiStyle.ACCENT, 0.15))
	_icon.draw_arc(c, 25.0, 0.0, TAU, 40, UiStyle.ACCENT, 2.0, true)
	var bob := sin(_time * 5.0) * 3.0 if state == State.IDLE else 0.0
	var top := c + Vector2(0, -13 + bob)
	var tip := c + Vector2(0, 7 + bob)
	_icon.draw_line(top, tip, UiStyle.ACCENT, 4.0, true)
	_icon.draw_colored_polygon(PackedVector2Array([tip + Vector2(-9, -7), tip + Vector2(9, -7), tip + Vector2(0, 4)]), UiStyle.ACCENT)
	_icon.draw_polyline(PackedVector2Array([c + Vector2(-12, 9), c + Vector2(-12, 14), c + Vector2(12, 14), c + Vector2(12, 9)]), UiStyle.ACCENT, 3.0, true)
