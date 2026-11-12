class_name CoopLobby
extends PanelContainer
## La sala de espera del Incidente cooperativo (T260): arriba al centro, quién está en el
## banco y quién ha dicho «Listo». Cuando lo están todos, cuenta atrás y empiezan las
## oleadas. El anfitrión puede empezar ya sin esperar a nadie.

signal ready_pressed(on: bool)
signal start_pressed

## El estado: func() -> {waiting, countdown, host, rows: [{name, ready, me}]}. {} = no hay sala.
var source := Callable()
var _box: VBoxContainer
var _signature := ""
var _poll := 0.0


func _init() -> void:
	theme = UiStyle.make_theme()
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(320, 0)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	add_child(_box)


func now() -> Dictionary:
	return source.call() if source.is_valid() else {}


## Mi fila en la sala ({} si no estoy).
static func my_row(state: Dictionary) -> Dictionary:
	for r in state.get("rows", []):
		if bool(r.get("me", false)):
			return r
	return {}


## «2 de 3 listos» / «Todos listos: 3…».
static func status_text(state: Dictionary) -> String:
	var rows: Array = state.get("rows", [])
	var ready := rows.filter(func(r: Dictionary) -> bool: return bool(r.get("ready", false))).size()
	if float(state.get("countdown", -1.0)) >= 0.0:
		return "Todos listos: %d…" % ceili(maxf(0.0, float(state["countdown"])))
	return "%d de %d listos" % [ready, rows.size()]


func _process(delta: float) -> void:
	_poll -= delta
	if _poll > 0.0:
		return
	_poll = 0.15
	var state := now()
	var show := not state.is_empty() and bool(state.get("waiting", false))
	visible = show
	if not show:
		_signature = ""
		return
	var signature := str(state.get("rows", [])) + status_text(state) + str(state.get("host", false))
	if signature == _signature:
		return
	_signature = signature
	rebuild(state)


func rebuild(state: Dictionary) -> void:
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	var title := UiStyle.title_label("SALA DE ESPERA", 18, UiStyle.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(title)
	for r in state.get("rows", []):
		var line := UiStyle.label("%s  %s%s" % ["[listo]" if bool(r.get("ready", false)) else "[ ... ]", String(r.get("name", "?")), " (tú)" if bool(r.get("me", false)) else ""],
			15, Color("6fd36b") if bool(r.get("ready", false)) else UiStyle.TEXT)
		_box.add_child(line)
	var status := UiStyle.label(status_text(state), 14, UiStyle.MUTED)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(status)
	var mine := my_row(state)
	var is_ready := bool(mine.get("ready", false))
	var ready := UiStyle.button("AÚN NO" if is_ready else "LISTO", func() -> void: ready_pressed.emit(not is_ready), 0)
	ready.custom_minimum_size = Vector2(280, 56)
	ready.focus_mode = Control.FOCUS_NONE
	_box.add_child(ready)
	if bool(state.get("host", false)) and (state.get("rows", []) as Array).size() > 1:
		var go := UiStyle.button("Empezar ya (sin esperar)", func() -> void: start_pressed.emit(), 0)
		go.custom_minimum_size = Vector2(280, 44)
		go.focus_mode = Control.FOCUS_NONE
		_box.add_child(go)
	reset_size()
