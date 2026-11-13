class_name PeerAvatars
extends Node2D
## Los compañeros de la sesión, dibujados en el mundo (T250): cada uno con su aspecto de
## verdad (el alumno de StudentHero con su peinado y lo que lleva puesto), su anillo del
## color de su clase bajo los pies y su nombre y nivel encima. Por ahora solo en los
## campamentos, donde no hay enemigos: en las zonas de combate cada juego tiene todavía
## su propia instancia (fases 53 y 54).

const NAME_SIZE := 18
const RING_RADIUS := 15.0
const RING_FLAT := 0.4
const SPRITE_SCALE := 1.15

var presence: NetPresence
var zone_id := ""
## ¿Se enseña a los compañeros en esta zona? (Solo en campamentos.)
var enabled := false

var _sprites: Dictionary = {}   # id → HeroSprite
var _shown: Dictionary = {}     # id → {pos, name, level, color}


## Dónde estoy yo (para mi propio bocadillo): func() -> Vector2.
var local_pos := Callable()
## Alguien tocó a un compañero (para ver su equipo).
signal peer_clicked(id: int)

var _bubbles: Dictionary = {}   # id → {index, t}
var _pings: Array = []          # [{id, pos, index, t}]
var _hooked: NetPresence


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # con un menú abierto (árbol en pausa) los compañeros siguen moviéndose
	_hook()


## Escucha los gestos y las señales de la sesión (T252).
func _hook() -> void:
	if presence == null or _hooked == presence:
		return
	_hooked = presence
	presence.emoted.connect(_on_emoted)
	presence.pinged.connect(_on_pinged)
	presence.said.connect(_on_said)
	presence.chatted.connect(_on_chatted)


func _on_emoted(id: int, index: int) -> void:
	var e := Emotes.emote(index)
	_bubbles[id] = {"index": index, "t": 0.0, "text": String(e["text"]), "color": String(e["color"]), "time": Emotes.EMOTE_TIME}
	if is_inside_tree():
		Sfx.play("ui_hover", -9.0, float(e.get("pitch", 1.0)))


## Dónde está un compañero que no dibujo yo (en combate es un títere): func(id) -> Vector2.
var fallback_pos := Callable()
## Mi voz (0 masculina, 1 femenina), para mis propias frases: func() -> int.
var local_voice := Callable()


## La voz del personaje de `id` (la del creador; 0 si no se sabe).
func voice_of(id: int) -> int:
	if presence == null or presence.session == null:
		return 0
	if id == presence.session.my_id():
		return int(local_voice.call()) if local_voice.is_valid() else 0
	var look: Dictionary = (presence.peers.get(id, {}) as Dictionary).get("look_appearance", {})
	return clampi(int(look.get("voice", 0)), 0, 1)


## Una frase rápida (T271): bocadillo y, si la frase tiene toma, la voz de su personaje.
func _on_said(id: int, index: int) -> void:
	var p := Chat.phrase(index)
	_bubbles[id] = {"phrase": index, "t": 0.0, "text": String(p["text"]), "color": String(p["color"]), "time": Chat.SAY_TIME}
	if is_inside_tree() and not Chat.play_voice(index, voice_of(id)):
		Sfx.play("ui_hover", -8.0, 1.1)


## Un mensaje escrito (T271): también sale sobre su cabeza, recortado.
func _on_chatted(id: int, text: String) -> void:
	_bubbles[id] = {"t": 0.0, "text": Chat.bubble(text), "color": Chat.CHAT_COLOR, "time": Chat.SAY_TIME}
	if is_inside_tree():
		Sfx.play("ui_hover", -12.0, 1.4)


func _on_pinged(id: int, zone: String, pos: Vector2, index: int) -> void:
	if zone != zone_id:
		return
	_pings.append({"id": id, "pos": pos, "index": index, "t": 0.0})
	while _pings.size() > 8:
		_pings.pop_front()
	if is_inside_tree():
		Sfx.play("ui_open", -8.0, 1.6 if index != 1 else 0.7)


## Las señales vivas de esta zona: [{pos, index, color}] (para el minimapa).
func pings() -> Array:
	return _pings.map(func(p: Dictionary) -> Dictionary:
		return {"pos": p["pos"], "index": p["index"], "color": Color(String(Emotes.ping(int(p["index"]))["color"]))})


## Lo que va al minimapa: los compañeros a la vista y las señales vivas.
func map_marks() -> Array:
	var out: Array = []
	for id in _shown:
		out.append({"pos": _shown[id]["pos"], "color": _shown[id]["color"], "kind": "peer"})
	for p in pings():
		out.append({"pos": p["pos"], "color": p["color"], "kind": "ping"})
	return out


## El compañero que hay en `world_pos` (0 si ninguno).
func peer_at(world_pos: Vector2, radius := 34.0) -> int:
	for id in _shown:
		if ((_shown[id]["pos"] as Vector2) + Vector2(0, -24)).distance_to(world_pos) <= radius:
			return int(id)
	return 0


func _unhandled_input(event: InputEvent) -> void:
	if not enabled or _shown.is_empty():
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		var id := peer_at(get_global_mouse_position())
		if id != 0:
			peer_clicked.emit(id)
			get_viewport().set_input_as_handled()


## Cuántos compañeros se ven ahora mismo.
func visible_count() -> int:
	return _shown.size()


func shown() -> Dictionary:
	return _shown


func _process__body(delta: float) -> void:
	_hook()
	for id in _bubbles.keys():
		_bubbles[id]["t"] = float(_bubbles[id]["t"]) + delta
		if float(_bubbles[id]["t"]) > float(_bubbles[id]["time"]):
			_bubbles.erase(id)
	for i in range(_pings.size() - 1, -1, -1):
		_pings[i]["t"] = float(_pings[i]["t"]) + delta
		if float(_pings[i]["t"]) > Emotes.PING_TIME:
			_pings.remove_at(i)
	var ids: Array = presence.in_zone(zone_id) if (enabled and presence != null and presence.session != null and presence.session.active()) else []
	for id in _sprites.keys():
		if not ids.has(id):
			(_sprites[id] as Node).queue_free()
			_sprites.erase(id)
			_shown.erase(id)
	for id in ids:
		var s: Dictionary = presence.sample(id)
		if s.is_empty():
			continue
		var peer: Dictionary = presence.peers[id]
		var sprite: HeroSprite = _sprites.get(id)
		if sprite == null:
			if not HeroSprite.available():
				continue
			sprite = HeroSprite.new()
			sprite.show_behind_parent = true
			add_child(sprite)
			_sprites[id] = sprite
		var look := StudentHero.look_of(peer["look_appearance"] if not (peer["look_appearance"] as Dictionary).is_empty() else CharacterAppearance.default(),
			peer["look_equipped"])
		if sprite.appearance != look:
			sprite.appearance = look
		sprite.position = s["pos"]
		sprite.set_pose(s["facing"], {"state": s["state"], "t": s["t"], "time": Time.get_ticks_msec() / 1000.0, "weapon": s["weapon"]}, float(s["phase"]))
		var info: Dictionary = presence.session.roster.get(id, {})
		_shown[id] = {"pos": s["pos"], "name": String(info.get("name", "?")), "level": int(info.get("level", 1)), "color": Color(String(peer["color"]))}
	queue_redraw()


func _draw__body() -> void:
	var font := ThemeDB.fallback_font
	for id in _shown:
		var p: Dictionary = _shown[id]
		var feet: Vector2 = p["pos"]
		# Anillo del color de su clase, como el del jugador (T157), algo más tenue.
		draw_set_transform(feet, 0.0, Vector2(1.0, RING_FLAT))
		draw_arc(Vector2.ZERO, RING_RADIUS * SPRITE_SCALE, 0.0, TAU, 40, Color(p["color"], 0.4), 2.0, true)
		draw_set_transform(Vector2.ZERO)
		# Nombre y nivel encima, con contorno para leerse sobre cualquier suelo.
		var size := maxi(NAME_SIZE, int(round(NAME_SIZE / maxf(0.5, Accessibility.world_zoom))))
		var text := label_text(String(p["name"]), int(p["level"]))
		var at := feet + Vector2(-110.0, -label_height())
		draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 220.0, size, 5, Color(0, 0, 0, 0.85))
		draw_string(font, at, text, HORIZONTAL_ALIGNMENT_CENTER, 220.0, size, Color(p["color"]).lightened(0.65))
	# Señales en el suelo (T252): un anillo que late, con su texto y quién la puso.
	for ping in _pings:
		var def := Emotes.ping(int(ping["index"]))
		var color := Color(String(def["color"]))
		var k := float(ping["t"])
		var fade := clampf((Emotes.PING_TIME - k) / 1.2, 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(k * 6.0)
		var at: Vector2 = ping["pos"]
		draw_set_transform(at, 0.0, Vector2(1.0, 0.45))
		draw_arc(Vector2.ZERO, 26.0 + 8.0 * pulse, 0.0, TAU, 40, Color(color, 0.85 * fade), 3.0, true)
		draw_arc(Vector2.ZERO, 12.0, 0.0, TAU, 28, Color(color, 0.6 * fade), 2.0, true)
		draw_set_transform(Vector2.ZERO)
		draw_line(at, at + Vector2(0, -46), Color(color, 0.7 * fade), 2.0)
		var who := String(presence.session.roster.get(int(ping["id"]), {}).get("name", "")) if presence != null and presence.session != null else ""
		var label := String(def["text"]) if who == "" else "%s · %s" % [def["text"], who]
		draw_string_outline(font, at + Vector2(-110, -52), label, HORIZONTAL_ALIGNMENT_CENTER, 220.0, NAME_SIZE, 5, Color(0, 0, 0, 0.85 * fade))
		draw_string(font, at + Vector2(-110, -52), label, HORIZONTAL_ALIGNMENT_CENTER, 220.0, NAME_SIZE, Color(color.lightened(0.4), fade))
	# Bocadillos de los gestos (T252): sobre la cabeza de quien lo hizo, también la mía.
	for id in _bubbles:
		var feet := Vector2.INF
		if _shown.has(id):
			feet = _shown[id]["pos"]
		elif presence != null and presence.session != null and int(id) == presence.session.my_id() and local_pos.is_valid():
			feet = local_pos.call()
		elif fallback_pos.is_valid():
			feet = fallback_pos.call(int(id))   # en combate, el títere de ese compañero
		if not feet.is_finite():
			continue
		var b: Dictionary = _bubbles[id]
		var e: Dictionary = b
		var t := float(b["t"])
		var pop := minf(1.0, t / 0.12) * (1.0 + 0.18 * maxf(0.0, 1.0 - t / 0.3))   # aparece de golpe y se asienta
		var alpha := clampf((float(b["time"]) - t) / 0.5, 0.0, 1.0)
		var text_size := int(round(20.0 * pop))
		var w := font.get_string_size(String(e["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x + 22.0
		var top := feet + Vector2(0, -label_height() - 44.0 - minf(8.0, t * 6.0))
		var box := Rect2(top + Vector2(-w / 2.0, -22.0), Vector2(w, 32.0))
		draw_rect(box, Color(UiStyle.PANEL, 0.92 * alpha))
		draw_rect(box, Color(Color(String(e["color"])), alpha), false, 2.0)
		draw_colored_polygon(PackedVector2Array([top + Vector2(-7, 10), top + Vector2(7, 10), top + Vector2(0, 20)]), Color(Color(String(e["color"])), alpha))
		draw_string(font, box.position + Vector2(11, 23), String(e["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, Color(Color(String(e["color"])).lightened(0.45), alpha))


static func label_text(player_name: String, level: int) -> String:
	return "%s · nv %d" % [player_name, level]


## Altura del nombre sobre los pies (por encima de la cabeza del alumno).
static func label_height() -> float:
	return 64.0 * HeroSprite.HERO_SCALE / 1.35 + 8.0


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(delta)
	Prof.add(&"peer_avatars._process", prof_t)


func _draw() -> void:
	var prof_t := Time.get_ticks_usec()
	_draw__body()
	Prof.add(&"peer_avatars._draw", prof_t)
