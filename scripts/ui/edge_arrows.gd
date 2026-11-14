extends Control
## Flechas de guía en el borde de la pantalla (T289): hacia lo que importa y no se ve.
## - La salida de la zona (azul), con el nombre de adónde lleva: desde que entras, aunque no
##   la hayas explorado. Las que están cerradas, en gris.
## - El objeto de misión de la zona (verde).
## - Los compañeros (del color de su clase, con su nombre), también en el campamento.
## Solo cuando el destino queda fuera de la pantalla. Se apaga en Pausa → Interfaz.

const INSET := Vector2(120.0, 96.0)   # del borde de la pantalla al centro de la flecha
const EXIT_COLOR := Color("7fc8ff")
const QUEST_COLOR := Color("6fd36b")
const MAX_EXITS := 3

static var enabled := bool(GameSettings.get_value("interface", "edge_arrows", true))

var player: Player
var world_map: WorldMap
## true mientras algo tapa el juego (ventana, escena, pausa): no se dibujan.
var hidden_by: Callable = func() -> bool: return false


static func set_enabled(on: bool) -> void:
	enabled = on
	GameSettings.set_value("interface", "edge_arrows", on)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	visible = enabled and player != null and is_instance_valid(player) and not hidden_by.call()
	if visible:
		queue_redraw()


## Lo que hay que señalar ahora: [{pos (mundo), color, text}].
func targets() -> Array:
	var out: Array = []
	var zone: Zone = world_map.zone if world_map != null else null
	if zone == null or player == null:
		return out
	if not zone.safe:
		var exits: Array = []
		for e in zone.exits:
			if zone.exit_visible(e):
				exits.append(e)
		exits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return (a["pos"] as Vector2).distance_squared_to(player.global_position) < (b["pos"] as Vector2).distance_squared_to(player.global_position))
		for e in exits.slice(0, MAX_EXITS):
			var label := String(e.get("label", ""))
			if label == "":
				label = String(GameData.zones.get(e["target"], {}).get("name", e["target"]))
			out.append({"pos": e["pos"], "color": EXIT_COLOR if zone.exit_open(e) else UiStyle.MUTED, "text": label})
		for q in zone.quest_items:
			if zone.quest_item_visible(q):
				out.append({"pos": q["pos"], "color": QUEST_COLOR, "text": "Misión"})
	var world := player.get_parent()
	if world != null and "players" in world:
		for other: Player in world.get("players"):
			if other != player and is_instance_valid(other) and other.character != null:
				out.append({"pos": other.global_position, "color": Color(other.character.class_def.get("color", "c9b458")),
					"text": other.character.character_name})
	return out


## Dónde cae en el borde (local) la flecha hacia el punto `screen` (local); null si se ve en
## pantalla. `bottom`: margen de abajo (mayor que el de arriba: ahí están los medidores y los botones).
static func edge_point(screen: Vector2, view: Vector2, inset: Vector2, bottom := -1.0) -> Variant:
	if bottom < 0.0:
		bottom = inset.y
	if Rect2(inset * 0.5, view - inset).has_point(screen):
		return null
	var center := view / 2.0
	var d := screen - center
	if d.length_squared() < 1.0:
		return null
	var reach_x := center.x - inset.x
	var reach_y := (view.y - bottom - center.y) if d.y > 0.0 else (center.y - inset.y)
	var k := minf(reach_x / maxf(absf(d.x), 0.001), reach_y / maxf(absf(d.y), 0.001))
	return center + d * k


## Margen de abajo de las flechas: por encima de los medidores y de los botones táctiles.
const BOTTOM := 250.0

func _draw() -> void:
	var font := get_theme_default_font()
	var to_local := get_global_transform_with_canvas().affine_inverse() * player.get_canvas_transform()
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0)
	for t in targets():
		var at: Variant = edge_point(to_local * (t["pos"] as Vector2), size, INSET, BOTTOM)
		if at == null:
			continue
		var p: Vector2 = at
		var dir := (p - size / 2.0).normalized()
		var side := dir.orthogonal()
		var color: Color = t["color"]
		var tip := p + dir * (16.0 + 3.0 * pulse)
		var shape := PackedVector2Array([tip, p - dir * 10.0 + side * 12.0, p - dir * 4.0, p - dir * 10.0 - side * 12.0])
		draw_polyline(shape + PackedVector2Array([tip]), Color(0, 0, 0, 0.8), 5.0, true)
		draw_colored_polygon(shape, Color(color, 0.95))
		var text := String(t["text"])
		var text_at := p - dir * 30.0 + Vector2(-90.0, 5.0)
		draw_string_outline(font, text_at, text, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 12, 4, Color(0, 0, 0, 0.85))
		draw_string(font, text_at, text, HORIZONTAL_ALIGNMENT_CENTER, 180.0, 12, color.lightened(0.2))
