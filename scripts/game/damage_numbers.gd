class_name DamageNumbers
extends Node2D
## Números de daño (T97): cada golpe a un enemigo saca su cifra, que salta y se encoge
## (los críticos, más grandes y amarillos). Los golpes seguidos al mismo enemigo se
## apilan en una sola cifra que crece. Con «reducir movimiento», suben despacio sin saltar.
## Lee los golpes de EnemyManager.number_events cada fotograma.

const LIFETIME := 0.9
const STACK_WINDOW := 0.35
## En el celular (T152) los golpes seguidos se suman durante más tiempo: menos cifras y
## más grandes, que se leen en una pantalla chica.
const STACK_WINDOW_TOUCH := 0.7
const TOUCH_SIZE := 1.35
const MAX_NUMBERS := 60
## Una cifra que no deja de apilarse (el muñeco de prácticas, T212) se queda en lo alto
## de su salto en vez de seguir cayendo (la parábola de offset_at tiene su cima ahí).
const STACK_PEAK := 0.58
## Pausa → Interfaz (T152): «todos», «criticos» (solo los críticos) o «no». Lo guardado
## antes como sí/no vale igual.
const MODES := ["todos", "criticos", "no"]
static var mode := _load_mode()
static var enabled := mode != "no"

var enemies: EnemyManager
var _numbers: Array[Dictionary] = []
## Callouts de combos elementales/estados (Bloque 1: ¡SOBRECARGA!, ¡ROTURA!, etc.).
var _callouts: Array[Dictionary] = []
const CALLOUT_LIFETIME := 1.05
const MAX_CALLOUTS := 18
var _time := 0.0


static func _load_mode() -> String:
	var v: Variant = GameSettings.get_value("interface", "damage_numbers", "todos")
	if v is bool:
		return "todos" if v else "no"
	return String(v) if MODES.has(String(v)) else "todos"


static func set_mode(value: String) -> void:
	mode = value if MODES.has(value) else "todos"
	enabled = mode != "no"
	GameSettings.set_value("interface", "damage_numbers", mode)


static func set_enabled(on: bool) -> void:
	set_mode("todos" if on else "no")


## Añade un golpe: si el mismo enemigo recibió otro hace menos de `window`, se suma
## a esa cifra (y vuelve a saltar); si no, cifra nueva.
## `other`: el golpe es de un compañero (T259b): se apila aparte y se pinta más discreto.
static func merge(numbers: Array, id: int, pos: Vector2, amount: float, crit: bool, now: float, window := STACK_WINDOW, other := false) -> void:
	for n in numbers:
		if n["id"] == id and bool(n.get("other", false)) == other and now - float(n["last"]) <= window:
			n["amount"] = float(n["amount"]) + amount
			n["crit"] = n["crit"] or crit
			n["stack"] = int(n["stack"]) + 1
			n["last"] = now
			n["t0"] = now   # vuelve a saltar
			n["pos"] = pos
			return
	numbers.append({"id": id, "pos": pos, "amount": amount, "crit": crit, "stack": 1, "t0": now, "last": now, "born": now, "other": other})
	if numbers.size() > MAX_NUMBERS:
		numbers.remove_at(0)


## Escala de la cifra con `age` segundos: salta grande y se asienta en 0,15 s. Los
## críticos y los montones de golpes, más grandes. Sin movimiento: tamaño fijo.
static func scale_at(age: float, crit: bool, stack: int, still := false) -> float:
	var settle := (1.35 if crit else 1.0) * (1.0 + minf(0.4, (stack - 1) * 0.06))
	if still:
		return settle
	var pop := clampf(1.0 - age / 0.15, 0.0, 1.0)
	return settle * (1.0 + (1.0 if crit else 0.6) * pop * pop)   # el crítico salta más (T152)


## Desplazamiento: un saltito hacia arriba y a un lado que cae un poco; sin
## movimiento, solo sube despacio.
static func offset_at(age: float, side: float, still := false) -> Vector2:
	if still:
		return Vector2(0, -18.0 * age)
	return Vector2(side * 22.0 * age, -70.0 * age + 60.0 * age * age)


## Los golpes de los compañeros (T259b): más pequeños, grises y algo transparentes.
const OTHER_SCALE := 0.72
const OTHER_ALPHA := 0.7
const OTHER_COLOR := Color("9aa7b5")


static func alpha_at(age: float) -> float:
	return clampf((LIFETIME - age) / 0.3, 0.0, 1.0)


static func label(amount: float) -> String:
	return "%.1fk" % (amount / 1000.0) if amount >= 10000.0 else str(maxi(1, roundi(amount)))


func _process__body(delta: float) -> void:
	_time += delta
	if enemies != null and not enemies.number_events.is_empty():
		if enabled:
			var window := STACK_WINDOW_TOUCH if Touch.shown() or GraphicsQuality.lean() else STACK_WINDOW
			for e in enemies.number_events:
				if mode == "criticos" and not e[2]:
					continue
				merge(_numbers, e[3], e[0], e[1], e[2], _time, window, e.size() > 5 and bool(e[5]))
		enemies.number_events.clear()
	if enemies != null and not enemies.callout_events.is_empty():
		for c in enemies.callout_events:
			add_callout(_callouts, c[0], String(c[1]), c[2], _time)
		enemies.callout_events.clear()
	_numbers = _numbers.filter(func(n: Dictionary) -> bool: return _time - float(n["t0"]) <= LIFETIME)
	_callouts = _callouts.filter(func(c: Dictionary) -> bool: return _time - float(c["t0"]) <= CALLOUT_LIFETIME)
	if not _numbers.is_empty() or not _callouts.is_empty() or visible:
		queue_redraw()


static func add_callout(list: Array, pos: Vector2, text: String, color: Color, now: float) -> void:
	list.append({"pos": pos, "text": text, "color": color, "t0": now})
	if list.size() > MAX_CALLOUTS:
		list.remove_at(0)


## Todas las cifras se dibujan con la letra a este tamaño y se escalan con la transformación
## (T278): antes cada cifra pedía la letra a su tamaño del momento (cambia en cada fotograma
## del salto), y el motor rasterizaba la letra y su contorno para cada tamaño nuevo: era lo
## más caro de dibujar con multitud (4-6 ms por fotograma con 60-150 enemigos).
const BASE_SIZE := 28
const BASE_OUTLINE := 7


func _draw__body() -> void:
	var font := ThemeDB.fallback_font
	var still := Accessibility.reduce_motion
	var base := Accessibility.world_size(BASE_SIZE)
	var touch := TOUCH_SIZE if Touch.shown() else 1.0
	for n in _numbers:
		var age := _time - float(n["t0"])
		var side := 1.0 if int(n["id"]) % 2 == 0 else -1.0
		var s := scale_at(age, n["crit"], n["stack"], still)
		var other := bool(n.get("other", false))
		var k := 15.0 * s * touch * (OTHER_SCALE if other else 1.0) / BASE_SIZE
		var p: Vector2 = n["pos"] + Vector2(0, -34) + offset_at(minf(_time - float(n["born"]), STACK_PEAK), side, still) + (Vector2(0, 14) if other else Vector2.ZERO)
		var text := label(n["amount"]) + ("!" if n["crit"] else "")
		var color := OTHER_COLOR if other else (Color("ffd84a") if n["crit"] else Color("f2ece0"))
		color.a = alpha_at(age) * (OTHER_ALPHA if other else 1.0)
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x
		draw_set_transform(p, 0.0, Vector2(k, k))
		draw_string_outline(font, Vector2(-w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, base, BASE_OUTLINE, Color(0, 0, 0, color.a * 0.9))
		draw_string(font, Vector2(-w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, base, color)
	for c in _callouts:
		var age := _time - float(c["t0"])
		var pop := 1.0 if still else (1.0 + 0.35 * pow(clampf(1.0 - age / 0.18, 0.0, 1.0), 2.0))
		var k := 16.0 * pop * touch / BASE_SIZE
		var p: Vector2 = c["pos"] + Vector2(0.0, -54.0 - age * (24.0 if still else 42.0))
		var col: Color = c["color"]
		col.a = clampf((CALLOUT_LIFETIME - age) / 0.32, 0.0, 1.0)
		var text: String = c["text"]
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, base).x
		draw_set_transform(p, 0.0, Vector2(k, k))
		draw_string_outline(font, Vector2(-w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, base, BASE_OUTLINE + 2, Color(0, 0, 0, col.a * 0.95))
		draw_string(font, Vector2(-w / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, base, col)
	draw_set_transform(Vector2.ZERO)

# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(delta)
	Prof.add(&"damage_numbers._process", prof_t)


func _draw() -> void:
	var prof_t := Time.get_ticks_usec()
	_draw__body()
	Prof.add(&"damage_numbers._draw", prof_t)
