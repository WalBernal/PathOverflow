class_name PartyHud
extends VBoxContainer
## Los compañeros del grupo en la pantalla de juego (T251): a la izquierda, un retrato
## pequeño con el anillo de su clase, su nombre y su nivel, y dónde está si no es donde
## yo. La vida llegará con el combate en red (T259). Solo se ve con una partida abierta
## y alguien más dentro.

## Se pulsó «Gestos» (abre la rueda).
signal gestures_pressed
## Se pulsó «Frases» (abre la rueda en las frases rápidas, T271).
signal phrases_pressed

const PORTRAIT := 40.0

var session: NetSession
## {id de clase: {name, color}} y {id de zona: nombre}.
var classes: Dictionary = {}
var zones: Dictionary = {}
## La zona en la que estoy yo: func() -> String.
var my_zone := Callable()
## Cómo está un compañero que pelea conmigo (T259): func(id) -> {life, mana, revive, alive}
## (fracciones de 0 a 1), o {} si no está en mi combate.
var vitals := Callable()


## La vida y el maná de un compañero bajo su nombre; «core dump» y su reanimación si cae.
class VitalBars extends Control:
	var id := 0
	var source := Callable()
	const SIZE := Vector2(96, 11)

	func _init() -> void:
		custom_minimum_size = SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func now() -> Dictionary:
		return source.call(id) if source.is_valid() else {}

	func _process(_delta: float) -> void:
		var v := now()
		custom_minimum_size.y = SIZE.y if not v.is_empty() else 0.0
		visible = not v.is_empty()
		if visible:
			queue_redraw()

	func _draw() -> void:
		var v := now()
		if v.is_empty():
			return
		var life := Rect2(0, 0, SIZE.x, 6)
		draw_rect(life, Color(0, 0, 0, 0.7))
		if bool(v["alive"]):
			draw_rect(Rect2(life.position, Vector2(SIZE.x * clampf(float(v["life"]), 0.0, 1.0), 6)), Color("6fd36b") if float(v["life"]) > 0.35 else Color("e0503a"))
			draw_rect(Rect2(0, 8, SIZE.x, 3), Color(0, 0, 0, 0.7))
			draw_rect(Rect2(0, 8, SIZE.x * clampf(float(v["mana"]), 0.0, 1.0), 3), Color("3aa0e0"))
		else:
			draw_rect(Rect2(life.position, Vector2(SIZE.x * clampf(float(v["revive"]), 0.0, 1.0), 6)), Color("e0c040"))
var _signature := ""


func _init(p_session: NetSession = null, p_classes: Dictionary = {}, p_zones: Dictionary = {}) -> void:
	session = p_session
	classes = p_classes
	zones = p_zones
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if session != null:
		session.roster_changed.connect(refresh)
		if session.presence != null:
			session.presence.peers_changed.connect(refresh)
	refresh()


## Los compañeros (sin mí), en el orden de la lista.
func others() -> Array:
	return session.players().filter(func(p: Dictionary) -> bool: return not bool(p["me"])) if session != null and session.active() else []


func refresh() -> void:
	var list := others()
	var here := String(my_zone.call()) if my_zone.is_valid() else ""
	var seen_zones: Array = []
	if session != null and session.presence != null:
		for id in session.presence.peers:
			seen_zones.append("%d@%s%s" % [id, session.presence.peers[id]["zone"], "+" if not (session.presence.peers[id]["look_appearance"] as Dictionary).is_empty() else ""])
	var signature := str(list) + "|" + here + "|" + str(seen_zones) + "|" + str((session.my_ping if session != null else 0) / 20)
	if signature == _signature:
		return
	_signature = signature
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	visible = not list.is_empty()
	for p in list:
		add_child(_row(p, here))
	if not list.is_empty():
		# La rueda de gestos (T252), a mano también con el dedo.
		var gestures := UiStyle.button("Gestos" if Touch.shown() else "Gestos (G)", func() -> void: gestures_pressed.emit(), 0)
		gestures.custom_minimum_size = Vector2(120, 44)
		gestures.focus_mode = Control.FOCUS_NONE
		# Y las frases rápidas (T271): hablar sin teclado.
		var phrases := UiStyle.button("Frases" if Touch.shown() else "Frases (V)", func() -> void: phrases_pressed.emit(), 0)
		phrases.custom_minimum_size = Vector2(120, 44)
		phrases.focus_mode = Control.FOCUS_NONE
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(gestures)
		row.add_child(phrases)
		add_child(row)


func _process__body(_delta: float) -> void:
	if visible and Engine.get_process_frames() % 30 == 0:
		refresh()   # la zona de un compañero cambia sin que cambie la lista


func _row(p: Dictionary, here: String) -> PanelContainer:
	var class_def: Dictionary = classes.get(String(p.get("class_id", "")), {})
	var color := Color(String(class_def.get("color", "2dd4bf")))
	var card := PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(UiStyle.PANEL, 0.78)
	style.border_color = Color(color, 0.8)
	style.border_width_left = 3
	style.set_corner_radius_all(6)
	style.set_content_margin_all(5)
	card.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(row)
	var portrait := CharacterPortrait.new()
	portrait.custom_minimum_size = Vector2(PORTRAIT, PORTRAIT)
	portrait.ring_color = color
	portrait.still = true
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seen: Dictionary = session.presence.peers.get(int(p["id"]), {}) if session.presence != null else {}
	if not (seen.get("look_appearance", {}) as Dictionary).is_empty():
		portrait.appearance = seen["look_appearance"]
	row.add_child(portrait)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	col.add_child(UiStyle.label(String(p["name"]), 15, UiStyle.TEXT))
	col.add_child(UiStyle.label(detail_line(p, here, zones, String(seen.get("zone", p.get("zone", "")))), 12, UiStyle.MUTED))
	# La calidad de su conexión (T263); la del anfitrión, vista por un invitado, es la mía con él.
	var ms := session.my_ping if bool(p.get("host", false)) else int(p.get("ping", 0))
	if ms > 0:
		col.add_child(UiStyle.label("● " + NetSession.quality_text(ms), 11, NetSession.quality_color(ms)))
	var bars := VitalBars.new()
	bars.id = int(p["id"])
	bars.source = vitals
	col.add_child(bars)
	return card


## «nv 22» si está donde yo; si no, «nv 22 · en Bosque de Bugs».
static func detail_line(p: Dictionary, here: String, zone_names: Dictionary, where: String) -> String:
	var text := "nv %d" % int(p.get("level", 1))
	if where != "" and where != here:
		text += " · en %s" % String(zone_names.get(where, where))
	return text


## «Lain se ha unido (merge sin conflictos).» / «Lain se fue (rama borrada).»
static func move_text(player_name: String, entered: bool) -> String:
	return ("%s se ha unido (merge sin conflictos)." if entered else "%s se fue (rama borrada).") % player_name


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(_delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(_delta)
	Prof.add(&"party_hud._process", prof_t)
