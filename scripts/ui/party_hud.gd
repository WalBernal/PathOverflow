class_name PartyHud
extends VBoxContainer
## Los compañeros del grupo en la pantalla de juego (T251): a la izquierda, un retrato
## pequeño con el anillo de su clase, su nombre y su nivel, y dónde está si no es donde
## yo. La vida llegará con el combate en red (T259). Solo se ve con una partida abierta
## y alguien más dentro.

## Se pulsó «Gestos» (abre la rueda).
signal gestures_pressed

const PORTRAIT := 40.0

var session: NetSession
## {id de clase: {name, color}} y {id de zona: nombre}.
var classes: Dictionary = {}
var zones: Dictionary = {}
## La zona en la que estoy yo: func() -> String.
var my_zone := Callable()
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
	var signature := str(list) + "|" + here + "|" + str(seen_zones)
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
		gestures.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		add_child(gestures)


func _process(_delta: float) -> void:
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
