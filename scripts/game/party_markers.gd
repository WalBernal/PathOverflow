class_name PartyMarkers
extends Node2D
## Los compañeros en el mundo (T257): sobre la cabeza de cada jugador que no es el de este
## equipo, su nombre y nivel y su barra de vida (gris y «core dump» si ha caído). El HUD,
## la cámara y el sonido siguen siendo del jugador local.

const BAR := Vector2(46, 5)
const NAME_SIZE := 12
const HEAD := 46.0

var world: World


func _process__body(_delta: float) -> void:
	visible = world != null and (world.members.size() > 1 or world.remote_guest or not world.group_attack.is_empty())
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
		out.append({"pos": m.player.global_position, "alive": alive, "name": m.character.character_name,
			"text": PeerAvatars.label_text(m.character.character_name, m.character.level) if alive else "%s · core dump" % m.character.character_name,
			"fraction": clampf(m.player.life / m.player.max_life(), 0.0, 1.0), "revive": m.revive / PartyMember.REVIVE_TIME,
			"color": Color(String(m.character.class_def.get("color", "2dd4bf")))})
	return out



## Los anillos del ataque de grupo del jefe (T268): [{pos, radius, fraction (0..1 de aviso
## cumplido), color, burst}]. Uno por jugador marcado.
func attack_rings() -> Array:
	var out: Array = []
	if world == null or world.group_attack.is_empty():
		return out
	var a: Dictionary = world.group_attack
	var total := maxf(0.1, float(a.get("total", 1.0)))
	for p in a.get("players", []):
		if is_instance_valid(p) and (p as Player).is_alive():
			out.append({"pos": (p as Player).global_position, "radius": BossGroup.radius_of(String(a["kind"])),
				"fraction": clampf(1.0 - float(a["left"]) / total, 0.0, 1.0), "color": Color(String(BossGroup.COLORS.get(a["kind"], "ffffff"))),
				"burst": bool(a.get("burst", false))})
	return out


func _draw_attack_rings() -> void:
	for r in attack_rings():
		var c: Color = r["color"]
		var pos: Vector2 = r["pos"]
		var radius: float = r["radius"]
		if r["burst"]:
			draw_circle(pos, radius, Color(c, 0.45))
			draw_arc(pos, radius, 0.0, TAU, 64, Color(1, 1, 1, 0.9), 5.0, true)
			continue
		draw_circle(pos, radius, Color(c, 0.08 + 0.14 * float(r["fraction"])))
		draw_arc(pos, radius, 0.0, TAU, 64, Color(c, 0.9), 3.0, true)
		# El aviso se cierra hacia dentro: cuando llega al centro, estalla.
		draw_arc(pos, radius * (1.0 - float(r["fraction"])), 0.0, TAU, 48, Color(1, 1, 1, 0.55), 2.0, true)


func _draw__body() -> void:
	var font := ThemeDB.fallback_font
	_draw_attack_rings()
	for e in entries():
		var top: Vector2 = (e["pos"] as Vector2) + Vector2(0, -HEAD)
		var color: Color = e["color"] if e["alive"] else Color("6b7280")
		var at := top + Vector2(-110, -8)
		draw_string_outline(font, at, String(e["text"]), HORIZONTAL_ALIGNMENT_CENTER, 220.0, NAME_SIZE, 5, Color(0, 0, 0, 0.85))
		draw_string(font, at, String(e["text"]), HORIZONTAL_ALIGNMENT_CENTER, 220.0, NAME_SIZE, color.lightened(0.6))
		var bar := Rect2(top - Vector2(BAR.x * 0.5, 2), BAR)
		draw_rect(bar.grow(1.0), Color(0, 0, 0, 0.8))
		draw_rect(Rect2(bar.position, Vector2(BAR.x * float(e["fraction"]), BAR.y)), Color("6fd36b") if float(e["fraction"]) > 0.35 else Color("e0503a"))
		if not e["alive"]:
			# Caído: un anillo que se llena mientras un compañero se queda a su lado.
			var feet: Vector2 = e["pos"]
			draw_arc(feet, PartyMember.REVIVE_RANGE, 0.0, TAU, 48, Color(1.0, 1.0, 1.0, 0.18), 2.0)
			if float(e["revive"]) > 0.0:
				draw_arc(feet, PartyMember.REVIVE_RANGE, -PI / 2.0, -PI / 2.0 + TAU * float(e["revive"]), 48, Color("6fd36b"), 4.0)
	# Flecha en el borde hacia quien está fuera de la pantalla.
	var view := get_viewport().get_canvas_transform().affine_inverse() * get_viewport().get_visible_rect()
	for e in entries():
		var pos: Vector2 = e["pos"]
		if view.grow(-10.0).has_point(pos):
			continue
		var at := PartyMember.edge_point(view, pos)
		var dir := (pos - at).normalized()
		var color: Color = (e["color"] as Color).lightened(0.3) if e["alive"] else Color("e0503a")
		draw_colored_polygon(PackedVector2Array([at + dir * 14.0, at + dir.orthogonal() * 9.0 - dir * 6.0, at - dir.orthogonal() * 9.0 - dir * 6.0]), color)
		draw_string_outline(font, at - dir * 22.0 + Vector2(-60, 4), String(e["name"]), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 11, 4, Color(0, 0, 0, 0.85))
		draw_string(font, at - dir * 22.0 + Vector2(-60, 4), String(e["name"]), HORIZONTAL_ALIGNMENT_CENTER, 120.0, 11, color)


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(_delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(_delta)
	Prof.add(&"party_markers._process", prof_t)


func _draw() -> void:
	var prof_t := Time.get_ticks_usec()
	_draw__body()
	Prof.add(&"party_markers._draw", prof_t)
