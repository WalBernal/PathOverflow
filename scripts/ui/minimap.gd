class_name Minimap
extends Control
## Minimapa circular centrado en el jugador: suelo y obstáculos de la zona,
## salidas, waypoint, NPCs, enemigos (por rareza) y botín valioso. Las salidas
## y el waypoint fuera de vista se señalan con una flecha en el borde.
## Se dibuja entero en _draw(); con unos cientos de puntos sobra.

const RADIUS := 100.0
## Píxeles del minimapa por píxel del mundo.
const SCALE := 0.065
const BG := Color(UiStyle.BG, 0.9)
## Aro y retícula del radar (T167; antes, latón).
const RING := UiStyle.ACCENT
## Enemigos: gris (normales), azul claro (mágicos), amarillo (raros) y naranja (únicos).
const ENEMY_COLORS := {
	Rarity.Enemy.NORMAL: Color("a8a8b0"),
	Rarity.Enemy.SPECIAL: Color("7fd4ff"),
	Rarity.Enemy.ELITE: Color("ffe14a"),
	Rarity.Enemy.UNIQUE: Color("ff8c2a"),
}
const QUEST_COLOR := Color("4fd36b")
const NPC_COLOR := Color("e8c87a")
const OUTLINE := Color(0.03, 0.02, 0.05, 0.95)

const FEATURE_COLORS := {
	"lake": Color("1c3a55"), "bog": Color("3a2a4a"), "data_lake": Color("0c3a40"), "hill": Color("2c3a24"),
	"cliff": Color("4a4036"), "chasm": Color("050407"), "void": Color("020306"), "lava": Color("8a1a12"),
}

var player: Player
var enemies: EnemyManager
var loot: LootManager
var zone: Zone
## Para dibujar también las marcas propias del mapa grande.
var world_map: WorldMap
## Compañeros y señales del juego en red (T252): func() -> [{pos, color, kind: "peer"|"ping"}].
var net_marks := Callable()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(RADIUS * 2.0, RADIUS * 2.0 + 38.0)
	size = custom_minimum_size


## Se redibuja a 30 Hz: el minimapa no necesita más y con cientos de enemigos se nota.
const REDRAW_INTERVAL := 1.0 / 30.0
var _redraw_left := 0.0


func _process__body(delta: float) -> void:
	_redraw_left -= delta
	if _redraw_left <= 0.0:
		_redraw_left = REDRAW_INTERVAL
		queue_redraw()


func _to_map(world: Vector2) -> Vector2:
	return Vector2(RADIUS, RADIUS) + (world - player.global_position) * SCALE


func _inside(p: Vector2) -> bool:
	return p.distance_to(Vector2(RADIUS, RADIUS)) <= RADIUS - 3.0


## Tiempo de CPU del último _draw (ms), para la prueba de rendimiento.
var last_draw_ms := 0.0


func _draw__body() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_map()
	last_draw_ms = (Time.get_ticks_usec() - t0) / 1000.0


## Dónde está la mecánica principal de la zona: su evento mientras no se complete o,
## si es de las que trae la zona (mutex, carrera crítica), sus puntos.
static func mechanic_points(z: Zone) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if z == null or z.mechanic.is_empty() or String(z.mechanic.get("main", "")) == "":
		return out
	if z.events:
		for e in z.events.events:
			if e.get("main", false) and e["state"] != "done":
				out.append(e["pos"])
	if z.mechanic.get("fixed", false):
		var m := String(z.mechanic["main"])
		var d: Dictionary = z.def.get(String(ZoneMechanics.info(m).get("data_key", m)), {})
		if d.has("pos"):
			out.append(Zone._v(d["pos"]))
		for p in d.get("positions", []):
			out.append(Zone._v(p))
	return out


func _draw_map() -> void:
	if player == null:
		return
	var center := Vector2(RADIUS, RADIUS)
	draw_circle(center, RADIUS, BG)

	if zone == null:
		return
	# Suelo de la zona, recortado al círculo.
	var circle := PackedVector2Array()
	for k in 48:
		circle.append(center + Vector2.from_angle(TAU * k / 48.0) * RADIUS)
	if not zone.ground_rects.is_empty():
		# Zona generada (T115): sus rectángulos de suelo, solo los que caen en el círculo.
		var view := Rect2(Vector2.ZERO, Vector2(RADIUS, RADIUS) * 2.0)
		for r in zone.ground_rects:
			var a := _to_map(r.position)
			var b := _to_map(r.end)
			var mr := Rect2(a.min(b), (b - a).abs())
			if not mr.intersects(view):
				continue
			var quad := PackedVector2Array([mr.position, Vector2(mr.end.x, mr.position.y), mr.end, Vector2(mr.position.x, mr.end.y)])
			var corners_in := true
			for q in quad:
				corners_in = corners_in and q.distance_to(center) <= RADIUS
			if corners_in:
				draw_rect(mr, Color("1c2733"))   # entero dentro del círculo: sin recortar
				continue
			for poly in Geometry2D.intersect_polygons(quad, circle):
				# El recorte con el borde puede dejar astillas sin área: no se pueden triangular.
				if poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty():
					draw_colored_polygon(poly, Color("1c2733"))
	else:
		var ground := PackedVector2Array()
		if zone.walk_polygon.size() >= 3:
			for q in zone.walk_polygon:
				ground.append(_to_map(q))
		else:
			var r := zone.rect
			ground = PackedVector2Array([_to_map(r.position), _to_map(Vector2(r.end.x, r.position.y)), _to_map(r.end), _to_map(Vector2(r.position.x, r.end.y))])
		for poly in Geometry2D.intersect_polygons(ground, circle):
			draw_colored_polygon(poly, Color("1c2733"))

	for o in zone.obstacles:
		var p := _to_map(o["pos"])
		if o.get("feature", false):
			if p.distance_to(center) > RADIUS + o["visual"] * SCALE:
				continue
			var blob := PackedVector2Array()
			for q in Zone._blob_points(o, 1.0, Vector2.ZERO):
				blob.append(_to_map(q))
			for poly in Geometry2D.intersect_polygons(blob, circle):
				# El recorte con el borde puede dejar astillas sin área: no se pueden triangular.
				if poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty():
					draw_colored_polygon(poly, FEATURE_COLORS.get(o["kind"], Color("4a4352")))
		elif _inside(p):
			draw_circle(p, maxf(1.5, o["radius"] * SCALE), Color("4a4352"))
	_draw_fog(center, circle)   # lo que aún no has visto (T125), como en el mapa grande
	# La mecánica principal de la zona (T120): rombo dorado donde está, hasta completarla.
	for p in mechanic_points(zone):
		var mp := _to_map(p)
		if _inside(mp):
			var r := 5.0
			draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -r), mp + Vector2(r, 0), mp + Vector2(0, r), mp + Vector2(-r, 0)]), Color("ffd24a"))
			draw_polyline(PackedVector2Array([mp + Vector2(0, -r), mp + Vector2(r, 0), mp + Vector2(0, r), mp + Vector2(-r, 0), mp + Vector2(0, -r)]), Color("4a3a10"), 1.0)
	if world_map:
		for m in world_map.marks():
			var mp := _to_map(Vector2(m[0], m[1]))
			if _inside(mp):
				draw_line(mp, mp + Vector2(0, -9), WorldMap.MARK_COLOR, 1.5)
				draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -9), mp + Vector2(6, -7), mp + Vector2(0, -5)]), WorldMap.MARK_COLOR)
	var time := Time.get_ticks_msec() / 1000.0

	# Salidas: dentro, un rombo; fuera, una flecha en el borde hacia ellas. Solo las que
	# ya has visto (T125): en una zona generada no se sabe dónde caen hasta verlas.
	for e in zone.exits:
		if not zone.exit_visible(e):
			continue
		# (T289) La salida se marca desde que entras; la que aún no has visto, más tenue.
		var exit_color := Color("7fc8ff") if seen(e["pos"]) else Color("7fc8ff", 0.6)
		var p := _to_map(e["pos"])
		if _inside(p):
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), exit_color)
		else:
			_edge_arrow(center, p, exit_color)
	if zone.has_waypoint and seen(zone.waypoint):
		var p := _to_map(zone.waypoint)
		if _inside(p):
			draw_circle(p, 4.0, Color("5cd0ff"))
			draw_arc(p, 6.0, 0.0, TAU, 16, Color("5cd0ff"), 1.0)
		else:
			_edge_arrow(center, p, Color("5cd0ff"))
	# NPCs: una silueta (cabeza y hombros); con «!» si ofrecen misión y «?» si
	# tienen una lista para entregar, como sobre su cabeza en el mundo.
	for npc in zone.npcs:
		var p := _to_map(zone.npc_position(npc))
		if not _inside(p):
			continue
		var mark := ""
		if zone.quests and zone.quests.npc_has_turn_in(npc["id"]):
			mark = "?"
		elif zone.quests and zone.quests.npc_offers_quest(npc["id"]):
			mark = "!"
		_draw_npc_icon(p, mark)

	# Juego en red (T252): los compañeros (un punto del color de su clase) y las señales
	# del suelo (un rombo que late; si queda fuera, una flecha en el borde).
	if net_marks.is_valid():
		for m in net_marks.call():
			var mp := _to_map(m["pos"])
			var mc: Color = m["color"]
			if String(m["kind"]) == "peer":
				if _inside(mp):
					draw_circle(mp, 4.0, mc)
					draw_arc(mp, 5.5, 0.0, TAU, 16, Color(1, 1, 1, 0.8), 1.0, true)
			elif _inside(mp):
				var beat := 5.0 + 2.0 * sin(Time.get_ticks_msec() / 150.0)
				draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -beat), mp + Vector2(beat, 0), mp + Vector2(0, beat), mp + Vector2(-beat, 0)]), mc)
			else:
				_edge_arrow(center, mp, mc)

	# Botín: solo lo que merece la pena mirar.
	for d in loot.drops:
		var item: Item = d["item"]
		if item.is_equipment() and item.rarity < Rarity.Item.RARE:
			continue
		var p := _to_map(d["rect"].get_center())
		if _inside(p):
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), item.display_color())

	# Enemigos: puntos con borde oscuro, más grandes cuanto más raros.
	var boss := enemies.boss_info()
	var boss_index := enemies.index_of(boss["id"]) if not boss.is_empty() else -1
	for i in enemies.count():
		if i == boss_index:
			continue
		var p := _to_map(enemies.positions[i])
		if not _inside(p):
			continue
		# Cuadritos (mucho más baratos que círculos cuando hay cientos).
		var rarity := enemies.rarities[i]
		var r := 1.5 + rarity * 0.7
		draw_rect(Rect2(p - Vector2(r + 1.0, r + 1.0), Vector2(r + 1.0, r + 1.0) * 2.0), OUTLINE)
		draw_rect(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), ENEMY_COLORS[rarity])

	# Aliados (invocaciones persistentes): puntos azules.
	for a in enemies.allies:
		var ap := _to_map(a["pos"])
		if _inside(ap):
			draw_circle(ap, 3.0, Color("9ad0ff"))
			draw_arc(ap, 4.5, 0.0, TAU, 12, Color("1a2a40"), 1.0, true)
	# Objetos de misión: insignia verde con «!» (encima de enemigos y aliados).
	for q in zone.quest_items:
		if not zone.quest_item_visible(q):
			continue
		var p := _to_map(q["pos"])
		if _inside(p):
			_draw_quest_icon(p, time)
		else:
			_edge_arrow(center, p, QUEST_COLOR)
	# Jefe: su propio sprite en una insignia, con ondas rojas que se expanden.
	# Si queda fuera del mapa, la insignia (más pequeña) se pega al borde.
	if not boss.is_empty():
		var bp := _to_map(boss["pos"])
		if _inside(bp):
			_draw_boss_icon(bp, boss["sprite"], time, 1.0)
		else:
			var dir := (bp - center).normalized()
			var edge := center + dir * (RADIUS - 13.0)
			_draw_boss_icon(edge, boss["sprite"], time, 0.75)
			var tip := center + dir * (RADIUS + 2.0)
			draw_colored_polygon(PackedVector2Array([tip, tip - dir * 6.0 + dir.orthogonal() * 4.0, tip - dir * 6.0 - dir.orthogonal() * 4.0]), Color(1.0, 0.3, 0.2))

	# Jugador: flecha hacia donde mira.
	var f := player.facing_direction()
	draw_colored_polygon(PackedVector2Array([center + f * 7.0, center - f * 4.0 + f.orthogonal() * 4.5,
		center - f * 2.0, center - f * 4.0 - f.orthogonal() * 4.5]), Color.WHITE)

	# Radar (T167): anillos, cruz y un barrido que gira, por encima del mapa y tenues.
	for k in [1.0 / 3.0, 2.0 / 3.0]:
		draw_arc(center, RADIUS * k, 0.0, TAU, 48, Color(RING, 0.18), 1.0, true)
	draw_line(center - Vector2(RADIUS, 0), center + Vector2(RADIUS, 0), Color(RING, 0.14), 1.0)
	draw_line(center - Vector2(0, RADIUS), center + Vector2(0, RADIUS), Color(RING, 0.14), 1.0)
	var sweep_a := fmod(time * 1.2, TAU)
	var sweep := PackedVector2Array([center])
	for k in 9:
		sweep.append(center + Vector2.from_angle(sweep_a - 0.6 + 0.6 * k / 8.0) * (RADIUS - 2.0))
	draw_colored_polygon(sweep, Color(RING, 0.10))
	draw_line(center, center + Vector2.from_angle(sweep_a) * (RADIUS - 2.0), Color(RING, 0.35), 1.5)
	draw_arc(center, RADIUS, 0.0, TAU, 64, RING, 2.0, true)
	draw_arc(center, RADIUS + 3.0, 0.0, TAU, 64, UiStyle.BORDER, 1.5, true)
	for k in 24:   # marcas del borde
		var d := Vector2.from_angle(TAU * k / 24.0)
		draw_line(center + d * (RADIUS - 4.0), center + d * RADIUS, Color(RING, 0.5), 1.0)
	var label := zone.zone_name
	var sublabel := "Zona segura" if zone.safe else "Nivel de zona %d" % zone.level
	var font := get_theme_default_font()
	draw_string_outline(font, Vector2(0, RADIUS * 2.0 + 16.0), label, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, 12, 4, Color.BLACK)
	draw_string(font, Vector2(0, RADIUS * 2.0 + 16.0), label, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, 12, UiStyle.TEXT)
	draw_string_outline(font, Vector2(0, RADIUS * 2.0 + 32.0), sublabel, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, 11, 4, Color.BLACK)
	draw_string(font, Vector2(0, RADIUS * 2.0 + 32.0), sublabel, HORIZONTAL_ALIGNMENT_CENTER, RADIUS * 2.0, 11, UiStyle.MUTED)


## ¿Has visto ya ese punto? (la niebla del mapa grande; sin mapa grande, todo se ve)
func seen(world: Vector2) -> bool:
	return world_map == null or world_map.is_explored(world)


## Niebla (T125): las celdas del mapa grande sin explorar, del color del fondo, encima del
## suelo y los obstáculos; las del borde se recortan al círculo. Los trozos se calculan
## una vez y se reutilizan (desplazados) mientras no te muevas FOG_REBUILD px ni se
## descubra nada; el desfase del borde mientras tanto (~2 px) lo tapa el aro.
const FOG_REBUILD := 32.0
var _fog_rects: Array[Rect2] = []
var _fog_polys: Array[PackedVector2Array] = []
var _fog_at := Vector2.INF
var _fog_key := -1


func _draw_fog(center: Vector2, circle: PackedVector2Array) -> void:
	if world_map == null or world_map.explored.is_empty():
		return
	var key := world_map.explored.count(1) * 7919 + zone.get_instance_id()
	if key != _fog_key or _fog_at.distance_to(player.global_position) > FOG_REBUILD:
		_build_fog(center, circle)
		_fog_key = key
		_fog_at = player.global_position
	var shift := (_fog_at - player.global_position) * SCALE
	var fog := Color(BG, 1.0)
	draw_set_transform(shift)
	for r in _fog_rects:
		draw_rect(r, fog)
	for poly in _fog_polys:
		draw_colored_polygon(poly, fog)
	draw_set_transform(Vector2.ZERO)


func _build_fog(center: Vector2, circle: PackedVector2Array) -> void:
	_fog_rects.clear()
	_fog_polys.clear()
	var cell := WorldMap.CELL
	var reach := RADIUS / SCALE   # radio del minimapa en píxeles del mundo
	var origin := zone.rect.position
	var from := ((player.global_position - Vector2(reach, reach) - origin) / cell).floor()
	var to := ((player.global_position + Vector2(reach, reach) - origin) / cell).ceil()
	for cy in range(int(from.y), int(to.y)):
		for cx in range(int(from.x), int(to.x)):
			var w := origin + (Vector2(cx, cy) + Vector2(0.5, 0.5)) * cell
			if not zone.rect.has_point(w) or world_map.is_explored(w):
				continue
			var a := _to_map(origin + Vector2(cx, cy) * cell)
			var mr := Rect2(a, Vector2(cell, cell) * SCALE).grow(0.5)
			if mr.get_center().distance_to(center) > RADIUS + mr.size.x:
				continue
			var quad := PackedVector2Array([mr.position, Vector2(mr.end.x, mr.position.y), mr.end, Vector2(mr.position.x, mr.end.y)])
			if quad[0].distance_to(center) <= RADIUS and quad[1].distance_to(center) <= RADIUS and quad[2].distance_to(center) <= RADIUS and quad[3].distance_to(center) <= RADIUS:
				_fog_rects.append(mr)
				continue
			for poly in Geometry2D.intersect_polygons(quad, circle):
				if poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty():
					_fog_polys.append(poly)


func _draw_quest_icon(p: Vector2, time: float) -> void:
	var pulse := 0.5 + 0.5 * sin(time * 4.0)
	draw_circle(p, 9.0 + pulse * 2.0, Color(QUEST_COLOR, 0.18 + 0.12 * pulse))
	draw_circle(p, 7.5, OUTLINE)
	draw_circle(p, 6.3, QUEST_COLOR)
	# El «!»: palo y punto.
	draw_rect(Rect2(p + Vector2(-1.2, -4.2), Vector2(2.4, 5.0)), OUTLINE)
	draw_circle(p + Vector2(0, 3.0), 1.3, OUTLINE)


func _draw_npc_icon(p: Vector2, mark: String) -> void:
	var col := NPC_COLOR
	draw_circle(p + Vector2(0, -2.5), 3.4, OUTLINE)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-5.2, 5.0), p + Vector2(-3.6, 0.2), p + Vector2(3.6, 0.2), p + Vector2(5.2, 5.0)]), OUTLINE)
	draw_colored_polygon(PackedVector2Array([p + Vector2(-4.0, 4.0), p + Vector2(-2.8, 1.2), p + Vector2(2.8, 1.2), p + Vector2(4.0, 4.0)]), col)
	draw_circle(p + Vector2(0, -2.5), 2.4, col)
	if mark != "":
		var font := get_theme_default_font()
		var mc := Color("ffd84a") if mark == "!" else QUEST_COLOR
		draw_string_outline(font, p + Vector2(-6, -6), mark, HORIZONTAL_ALIGNMENT_CENTER, 12, 12, 4, OUTLINE)
		draw_string(font, p + Vector2(-6, -6), mark, HORIZONTAL_ALIGNMENT_CENTER, 12, 12, mc)


## Insignia del jefe: el primer fotograma de su sprite dentro de un círculo
## oscuro con borde rojo, y dos ondas que salen hacia fuera y se apagan.
func _draw_boss_icon(p: Vector2, region: Rect2, time: float, scale_factor: float) -> void:
	var r := 11.0 * scale_factor
	for k in 2:
		var t := fmod(time * 0.9 + k * 0.5, 1.0)
		draw_arc(p, r + 2.0 + t * 12.0 * scale_factor, 0.0, TAU, 24, Color(1.0, 0.3, 0.2, 0.8 * (1.0 - t)), 2.0, true)
	draw_circle(p, r + 1.5, OUTLINE)
	draw_circle(p, r, Color("2a0e10"))
	var side := r * 1.9
	draw_texture_rect_region(EnemyManager.ATLAS, Rect2(p - Vector2(side, side) / 2.0, Vector2(side, side)), region)
	var beat := 0.5 + 0.5 * sin(time * 6.0)
	draw_arc(p, r, 0.0, TAU, 24, Color(1.0, 0.25 + 0.3 * beat, 0.2), 2.0, true)


func _edge_arrow(center: Vector2, target: Vector2, color: Color) -> void:
	var dir := (target - center).normalized()
	var tip := center + dir * (RADIUS - 6.0)
	draw_colored_polygon(PackedVector2Array([tip, tip - dir * 10.0 + dir.orthogonal() * 5.0,
		tip - dir * 10.0 - dir.orthogonal() * 5.0]), color)


## Disco recortado al círculo del minimapa (aproximado con puntos del borde).
func _draw_clipped_disc(c: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array()
	var center := Vector2(RADIUS, RADIUS)
	for k in 48:
		var p := c + Vector2.from_angle(TAU * k / 48.0) * r
		if p.distance_to(center) > RADIUS:
			p = center + (p - center).normalized() * RADIUS
		points.append(p)
	draw_colored_polygon(points, color)
	draw_polyline(points + PackedVector2Array([points[0]]), RING, 1.0, true)


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(delta)
	Prof.add(&"minimap._process", prof_t)


func _draw() -> void:
	var prof_t := Time.get_ticks_usec()
	_draw__body()
	Prof.add(&"minimap._draw", prof_t)
