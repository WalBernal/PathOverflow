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


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # con un menú abierto (árbol en pausa) los compañeros siguen moviéndose


## Cuántos compañeros se ven ahora mismo.
func visible_count() -> int:
	return _shown.size()


func shown() -> Dictionary:
	return _shown


func _process(_delta: float) -> void:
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


func _draw() -> void:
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


static func label_text(player_name: String, level: int) -> String:
	return "%s · nv %d" % [player_name, level]


## Altura del nombre sobre los pies (por encima de la cabeza del alumno).
static func label_height() -> float:
	return 64.0 * HeroSprite.HERO_SCALE / 1.35 + 8.0
