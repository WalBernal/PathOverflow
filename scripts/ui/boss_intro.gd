class_name BossIntro
extends CanvasLayer
## Entrada de jefe (T103): la primera vez que ves a un jefe, una franja cruza la
## pantalla con su figura grande en pose de amenaza (el cuadro de ataque de su hoja)
## y su nombre. Entra, se queda un momento y se va; el juego no se para.

const ENTER := 0.35
const HOLD := 1.6
const LEAVE := 0.4
const ATLAS := preload("res://assets/sprites/enemies/enemies.png")
## Las capturas la apagan (taparía lo que quieren fotografiar).
static var enabled := true

var boss_name := ""
var region := Rect2()   # celda del jefe en la hoja (mirando abajo); se usa su fila de lado
var color := Color("ff8a3a")
var _t := 0.0
var _rect: Control


## Cuánto ha entrado la franja (0..1) en el instante `t`: entra, se queda y se va.
static func slide_at(t: float) -> float:
	if t < ENTER:
		return ease(t / ENTER, 0.4)
	if t < ENTER + HOLD:
		return 1.0
	return clampf(1.0 - (t - ENTER - HOLD) / LEAVE, 0.0, 1.0)


static func total_time() -> float:
	return ENTER + HOLD + LEAVE


func _ready() -> void:
	layer = 90
	_rect = Control.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.draw.connect(_draw_band)
	add_child(_rect)


func _process(delta: float) -> void:
	_t += delta
	if _t >= total_time():
		queue_free()
		return
	_rect.queue_redraw()


## Geometría proporcional al ancho/alto del viewport (T301: legible en móvil y a escala >120%).
static func layout_for(view: Vector2) -> Dictionary:
	var scale := clampf(minf(view.x / 1280.0, view.y / 720.0), 0.62, 1.15)
	var band_h := roundf(144.0 * scale)
	var fig_s := roundf(200.0 * scale)
	var fig_x := clampf(view.x * 0.12, 20.0, 260.0)
	var text_x := fig_x + fig_s + roundf(24.0 * scale)
	var max_w := maxf(180.0, view.x - text_x - 24.0)
	return {
		"band_h": band_h,
		"band_y": view.y * 0.24,
		"fig_size": fig_s,
		"fig_x": fig_x,
		"text_x": text_x,
		"max_w": max_w,
		"sub_size": maxi(13, int(round(17.0 * scale))),
		"title_size": maxi(22, int(round(42.0 * scale))),
	}


func _draw_band() -> void:
	var view := _rect.size
	var k := slide_at(_t)
	var lay := layout_for(view)
	var band_h: float = lay["band_h"]
	var band := Rect2(Vector2((1.0 - k) * -view.x * 0.6, float(lay["band_y"])), Vector2(view.x, band_h))
	_rect.draw_rect(band, Color(0, 0, 0, 0.72 * k))
	_rect.draw_rect(Rect2(band.position, Vector2(band.size.x, 3.0)), Color(color, 0.9 * k))
	_rect.draw_rect(Rect2(band.position + Vector2(0, band.size.y - 3.0), Vector2(band.size.x, 3.0)), Color(color, 0.9 * k))
	# La figura del jefe, grande, en su cuadro de embestida (pose de amenaza), de lado.
	var row := EnemySheet.type_of(region)
	var cell := EnemySheet.region(row, EnemySheet.Dir.SIDE, EnemySheet.ATTACK + 1 if fmod(_t, 0.5) < 0.25 else EnemySheet.ATTACK)
	var fig_s: float = lay["fig_size"]
	var fig := Rect2(band.position + Vector2(float(lay["fig_x"]), (band_h - fig_s) * 0.5 - fig_s * 0.12), Vector2(fig_s, fig_s))
	_rect.draw_texture_rect_region(ATLAS, fig, cell, Color(1, 1, 1, k))
	var font := _rect.get_theme_default_font()
	var text_x := band.position.x + float(lay["text_x"])
	var max_w: float = lay["max_w"]
	var sub_sz: int = lay["sub_size"]
	var title_sz: int = lay["title_size"]
	while title_sz > 18 and font.get_string_size(boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, title_sz).x > max_w:
		title_sz -= 2
	_rect.draw_string(font, Vector2(text_x, band.position.y + band_h * 0.34), "JEFE", HORIZONTAL_ALIGNMENT_LEFT, max_w, sub_sz, Color(color, k))
	_rect.draw_string_outline(font, Vector2(text_x, band.position.y + band_h * 0.70), boss_name, HORIZONTAL_ALIGNMENT_LEFT, max_w, title_sz, 7, Color(0, 0, 0, k))
	_rect.draw_string(font, Vector2(text_x, band.position.y + band_h * 0.70), boss_name, HORIZONTAL_ALIGNMENT_LEFT, max_w, title_sz, Color(UiStyle.TEXT, k))
