class_name PartyMarkers
extends Node2D
## Los compañeros en el mundo (T257): sobre la cabeza de cada jugador que no es el de este
## equipo, su nombre y nivel y su barra de vida (gris y «core dump» si ha caído). El HUD,
## la cámara y el sonido siguen siendo del jugador local.

const BAR := Vector2(46, 5)
const NAME_SIZE := 12
const HEAD := 46.0

var world: World


func _process(_delta: float) -> void:
	visible = world != null and world.members.size() > 1
	if visible:
		queue_redraw()


## Lo que se pinta de cada compañero: [{pos, text, fraction, color, alive}].
func entries() -> Array:
	var out: Array = []
	if world == null:
		return out
	for m in world.members:
		if m.local or not is_instance_valid(m.player):
			continue
		var alive := m.player.is_alive()
		out.append({"pos": m.player.global_position, "alive": alive,
			"text": PeerAvatars.label_text(m.character.character_name, m.character.level) if alive else "%s · core dump" % m.character.character_name,
			"fraction": clampf(m.player.life / m.player.max_life(), 0.0, 1.0),
			"color": Color(String(m.character.class_def.get("color", "2dd4bf")))})
	return out


func _draw() -> void:
	var font := ThemeDB.fallback_font
	for e in entries():
		var top: Vector2 = (e["pos"] as Vector2) + Vector2(0, -HEAD)
		var color: Color = e["color"] if e["alive"] else Color("6b7280")
		var at := top + Vector2(-110, -8)
		draw_string_outline(font, at, String(e["text"]), HORIZONTAL_ALIGNMENT_CENTER, 220.0, NAME_SIZE, 5, Color(0, 0, 0, 0.85))
		draw_string(font, at, String(e["text"]), HORIZONTAL_ALIGNMENT_CENTER, 220.0, NAME_SIZE, color.lightened(0.6))
		var bar := Rect2(top - Vector2(BAR.x * 0.5, 2), BAR)
		draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(bar.position, Vector2(BAR.x * float(e["fraction"]), BAR.y)), Color("6fd36b") if float(e["fraction"]) > 0.35 else Color("e0503a"))
