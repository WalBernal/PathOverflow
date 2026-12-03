class_name Touch
## Controles táctiles (T107): joystick virtual a la izquierda (TouchControls) y
## apuntado automático. Tocar el mundo fuera de los controles hace lo mismo que el
## clic (Godot convierte el toque en un clic del ratón), así que ir, recoger botín
## y hablar con un NPC no necesitan nada nuevo.

## Radio del joystick (px de interfaz) y zona muerta (fracción del radio).
const STICK_RADIUS := 70.0
const STICK_DEADZONE := 0.18
## El apuntado automático busca enemigos a esta distancia y, con el joystick
## inclinado, prefiere los que caen en este cono alrededor de esa dirección.
const AIM_RANGE := 520.0
const AIM_CONE := deg_to_rad(40.0)

## Dispositivo de los clics que simula TouchPointer en las ventanas (T109): no
## cuentan como «se usó el ratón».
const POINTER_DEVICE := 7358

## true desde el último toque; false al usar el ratón de verdad o el mando.
static var active := false
## Dirección del joystick (largo 0-1); cero con el dedo fuera.
static var stick := Vector2.ZERO
## Apuntado a mano (T108): arrastrando el dedo desde un botón de habilidad, hacia
## dónde (largo 0-1); cero = apuntado automático.
static var aim_dir := Vector2.ZERO
## La habilidad (0-5) que se está apuntando a mano, para la vista previa (T150); -1 ninguna.
static var aim_skill := -1
## Hay una ventana, la pausa o una escena encima (lo pone TouchControls): el modo
## automático del ataque espera (T151).
static var ui_busy := false
## Cuánto hay que arrastrar desde el botón para apuntar a mano, y hasta dónde llega.
const MANUAL_AIM_MIN := 26.0
const MANUAL_AIM_FULL := 150.0
## Para las pruebas y las capturas: como si hubiera pantalla táctil.
static var force := false

## Botones táctiles (T136, Pausa → Controles): distribución ("esquina": el ataque
## principal grande junto al orbe de maná y las demás en arco a su alrededor;
## "arcos": la de T108), tamaño (0,8-1,4) y modo zurdo (todo en espejo).
const LAYOUTS := ["esquina", "arcos"]
const BUTTON_SCALES := [0.8, 0.9, 1.0, 1.1, 1.2, 1.3, 1.4]
static var layout := "esquina"
static var button_scale := 1.0
static var left_handed := false
## Editor de disposición (T137): opacidad de los botones (0,3-1) y, por botón
## ("skill_0".."skill_5", "dodge", "use", "flasks", "menu"), [dx, dy, escala]
## sobre su sitio de siempre (dx como si fuera diestro).
const OPACITIES := [1.0, 0.85, 0.7, 0.55, 0.4]
const CUSTOM_SCALE := Vector2(0.6, 1.8)
static var button_opacity := 1.0
static var custom := {}
## Joystick (T149, Pausa → Controles): «flotante» (aparece donde apoyas el dedo),
## «fijo» (siempre en el mismo sitio y a la vista) o «sigue» (flotante y, si el dedo
## se aleja más que el radio, la base va detrás); y la zona muerta.
const STICK_MODES := ["flotante", "fijo", "sigue"]
const DEADZONES := {"chica": 0.1, "normal": STICK_DEADZONE, "grande": 0.28}
static var stick_mode := "flotante"
static var deadzone_name := "normal"


static func deadzone() -> float:
	return float(DEADZONES.get(deadzone_name, STICK_DEADZONE))


## Joystick que sigue al dedo: dónde queda la base con el dedo en `finger`.
static func follow_origin(origin: Vector2, finger: Vector2, radius := STICK_RADIUS) -> Vector2:
	var d := finger - origin
	return origin if d.length() <= radius else finger - d.normalized() * radius


static func load_layout() -> void:
	layout = String(GameSettings.get_value("controls", "touch_layout", "esquina"))
	if not LAYOUTS.has(layout):
		layout = "esquina"
	button_scale = clampf(float(GameSettings.get_value("controls", "touch_button_scale", 1.0)), 0.8, 1.4)
	left_handed = bool(GameSettings.get_value("controls", "touch_left_handed", false))
	button_opacity = clampf(float(GameSettings.get_value("controls", "touch_opacity", 1.0)), 0.3, 1.0)
	var saved: Variant = GameSettings.get_value("controls", "touch_custom", {})
	custom = (saved as Dictionary).duplicate(true) if saved is Dictionary else {}
	stick_mode = String(GameSettings.get_value("controls", "stick_mode", "flotante"))
	if not STICK_MODES.has(stick_mode):
		stick_mode = "flotante"
	deadzone_name = String(GameSettings.get_value("controls", "stick_deadzone", "normal"))
	if not DEADZONES.has(deadzone_name):
		deadzone_name = "normal"


static func save_layout() -> void:
	GameSettings.set_value("controls", "touch_layout", layout)
	GameSettings.set_value("controls", "touch_button_scale", button_scale)
	GameSettings.set_value("controls", "touch_left_handed", left_handed)
	GameSettings.set_value("controls", "touch_opacity", button_opacity)
	GameSettings.set_value("controls", "touch_custom", custom)
	GameSettings.set_value("controls", "stick_mode", stick_mode)
	GameSettings.set_value("controls", "stick_deadzone", deadzone_name)


## `rect` (el sitio de siempre de `key`) movido y escalado como lo dejó el editor.
static func customized(key: String, rect: Rect2) -> Rect2:
	var c: Array = custom.get(key, [])
	if c.size() < 3:
		return rect
	var k := clampf(float(c[2]), CUSTOM_SCALE.x, CUSTOM_SCALE.y)
	var center := rect.get_center() + Vector2(float(c[0]), float(c[1]))
	return Rect2(center - rect.size * k * 0.5, rect.size * k)


## El editor movió `key` `delta` (ya en sentido diestro) o cambió su escala por `factor`.
static func adjust(key: String, delta: Vector2, factor := 1.0) -> void:
	var c: Array = custom.get(key, [0.0, 0.0, 1.0])
	custom[key] = [float(c[0]) + delta.x, float(c[1]) + delta.y,
		clampf(float(c[2]) * factor, CUSTOM_SCALE.x, CUSTOM_SCALE.y)]


static func reset_custom() -> void:
	custom = {}
	button_opacity = 1.0


## ¿Se muestran los controles táctiles? Con pantalla táctil y sin apagarlos en Pausa → Controles.
static func shown() -> bool:
	return (force or DisplayServer.is_touchscreen_available()) and enabled()


## Texto de ayuda para quien juega con el dedo (T138): `d[key + "_touch"]` con los
## controles táctiles a la vista y si existe; si no, `d[key]` (los de teclado).
static func text(d: Dictionary, key := "text") -> String:
	if shown() and d.has(key + "_touch"):
		return String(d[key + "_touch"])
	return String(d.get(key, ""))


static func enabled() -> bool:
	return bool(GameSettings.get_value("controls", "touch", true))


static func set_enabled(on: bool) -> void:
	GameSettings.set_value("controls", "touch", on)
	if not on:
		stick = Vector2.ZERO
		aim_dir = Vector2.ZERO


## Último toque, en coordenadas de la ventana del juego (INF sin toques).
static var last_screen := Vector2.INF


## Dónde está el dedo en el mundo de `item`, o el ratón sin toques. El ratón que
## Godot emula desde el toque no siempre mueve el cursor del sistema, que es lo que
## lee get_global_mouse_position, así que tocar el mundo usa el último toque.
static func pointer(item: CanvasItem) -> Vector2:
	if active and last_screen != Vector2.INF:
		return item.get_canvas_transform().affine_inverse() * last_screen
	return item.get_global_mouse_position()


static func note_event(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		active = true
		last_screen = event.position
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		# El clic que Godot emula de un toque llega antes que el toque (T134): sin
		# esto, tocar el mundo iba al punto del toque anterior.
		last_screen = event.position
	elif (event is InputEventMouseMotion or event is InputEventMouseButton) and not event.device in [InputEvent.DEVICE_ID_EMULATION, POINTER_DEVICE, Gamepad.CURSOR_DEVICE]:
		active = false
	elif event is InputEventJoypadButton:
		active = false


## Dirección del joystick con el dedo en `finger` y el centro en `origin`: la zona
## muerta da cero, y de ahí al borde crece hasta 1 (más allá del radio, 1).
static func stick_vector(origin: Vector2, finger: Vector2, radius := STICK_RADIUS, deadzone := STICK_DEADZONE) -> Vector2:
	var d := finger - origin
	var t := d.length() / radius
	if t <= deadzone:
		return Vector2.ZERO
	return d.normalized() * minf(1.0, (t - deadzone) / (1.0 - deadzone))


## Sensibilidad del apuntado a mano (T292, Pausa → Controles): con más, llega a tope arrastrando menos.
const AIM_SENSITIVITIES := [0.7, 1.0, 1.4, 1.9]
const AIM_SENSITIVITY_NAMES := {0.7: "baja", 1.0: "normal", 1.4: "alta", 1.9: "muy alta"}
static var aim_sensitivity := float(GameSettings.get_value("controls", "aim_sensitivity", 1.0))


static func set_aim_sensitivity(value: float) -> void:
	aim_sensitivity = value
	GameSettings.set_value("controls", "aim_sensitivity", value)


## Apuntado a mano al arrastrar `drag` px desde el botón: cero si apenas se movió.
static func manual_aim(drag: Vector2) -> Vector2:
	if drag.length() < MANUAL_AIM_MIN:
		return Vector2.ZERO
	return drag.normalized() * minf(1.0, drag.length() / (MANUAL_AIM_FULL / aim_sensitivity))


## Punto del mundo al que apunta el arrastre: de 120 px (poco) al alcance entero (a tope).
static func manual_target(from: Vector2, dir: Vector2) -> Vector2:
	return from + dir.normalized() * lerpf(120.0, AIM_RANGE, clampf(dir.length(), 0.0, 1.0))


## Objetivo pegajoso (T150): el enemigo apuntado (por su id, que no cambia aunque
## mueran otros) sigue siéndolo mientras viva y esté a tiro, en vez de saltar a otro por
## un paso del joystick; solo cambia si el joystick apunta claramente a otro lado.
## Tocar un enemigo lo fija (`target_fixed`): ese no cambia hasta que muera o se aleje.
static var target_id := -1
static var target_fixed := false
const STICKY_RANGE := 1.15   # × AIM_RANGE: un poco más allá antes de soltarlo
const STICKY_TURN := deg_to_rad(100.0)


## Índice del enemigo a apuntar (o -1), recordando el de antes (ver target_id).
static func pick_target(ids: PackedInt32Array, positions: PackedVector2Array, from: Vector2, dir: Vector2) -> int:
	var cur := ids.find(target_id) if target_id != -1 else -1
	if cur != -1 and positions[cur].distance_to(from) <= AIM_RANGE * STICKY_RANGE:
		var to := positions[cur] - from
		if target_fixed or dir.length() < 0.5 or to.length() < 1.0 or absf(dir.angle_to(to)) <= STICKY_TURN:
			return cur
	var i := aim_index(positions, from, dir)
	target_id = ids[i] if i != -1 else -1
	target_fixed = false
	return i


## Tocar el mundo en `world_pos` (T150): si hay un enemigo a `reach`, queda fijado. true si sí.
static func lock_at(ids: PackedInt32Array, positions: PackedVector2Array, world_pos: Vector2, reach := 60.0) -> bool:
	var best := -1
	var best_d := reach
	for k in positions.size():
		var d := positions[k].distance_to(world_pos)
		if d < best_d:
			best_d = d
			best = k
	if best == -1:
		return false
	target_id = ids[best]
	target_fixed = true
	return true


## Enemigo al que apuntan las habilidades: el más cercano dentro del cono de `dir`
## (el joystick); si no hay ninguno ahí o el joystick está suelto, el más cercano. -1 si nadie a tiro.
static func aim_index(positions: PackedVector2Array, from: Vector2, dir: Vector2, max_range := AIM_RANGE) -> int:
	var best := -1
	var best_d := INF
	var best_cone := -1
	var best_cone_d := INF
	var use_cone := dir.length() > 0.01
	for i in positions.size():
		var to := positions[i] - from
		var d := to.length()
		if d > max_range:
			continue
		if d < best_d:
			best_d = d
			best = i
		if use_cone and d < best_cone_d and (d < 1.0 or absf(dir.angle_to(to)) <= AIM_CONE):
			best_cone_d = d
			best_cone = i
	return best_cone if best_cone != -1 else best


## Zona de toque: hasta este múltiplo de medio lado desde el centro (0,5 = el borde).
const TOUCH_REACH := 0.8


## El rectángulo de `rects` más cercano a `pos` en proporción a su tamaño, si está a
## menos de TOUCH_REACH; -1 si ninguno.
static func nearest_button(pos: Vector2, rects: Array) -> int:
	var best := -1
	var best_ratio := TOUCH_REACH
	for k in rects.size():
		var r: Rect2 = rects[k]
		var d := (pos - r.get_center()).abs()
		var ratio := maxf(d.x / maxf(1.0, r.size.x), d.y / maxf(1.0, r.size.y))   # 0,5 = el borde
		if ratio <= best_ratio:
			best_ratio = ratio
			best = k
	return best


## Recorte seguro simulado para pruebas y vistas previas 20:9 con notch (T298).
static var safe_area_override := Rect2i()
static var safe_screen_override := Vector2i()


## Márgenes seguros {left, top, right, bottom} en coordenadas de viewport (T298).
## Convierte el safe_area físico (píxeles de pantalla) a la escala del viewport.
static func safe_insets(viewport_size: Vector2, screen_size: Vector2i, safe_rect: Rect2i) -> Dictionary:
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0 or screen_size.x <= 0 or screen_size.y <= 0 \
			or safe_rect.size.x <= 0 or safe_rect.size.y <= 0:
		return {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	var sx := viewport_size.x / float(screen_size.x)
	var sy := viewport_size.y / float(screen_size.y)
	var max_x := viewport_size.x * 0.15
	var max_y := viewport_size.y * 0.15
	return {
		"left": clampf(float(safe_rect.position.x) * sx, 0.0, max_x),
		"top": clampf(float(safe_rect.position.y) * sy, 0.0, max_y),
		"right": clampf(float(screen_size.x - safe_rect.end.x) * sx, 0.0, max_x),
		"bottom": clampf(float(screen_size.y - safe_rect.end.y) * sy, 0.0, max_y),
	}


## Márgenes seguros actuales en este dispositivo (0 en PC salvo override).
static func current_safe_insets(viewport_size: Vector2) -> Dictionary:
	if safe_area_override.size != Vector2i.ZERO:
		var scr := safe_screen_override if safe_screen_override != Vector2i.ZERO else DisplayServer.window_get_size()
		return safe_insets(viewport_size, scr, safe_area_override)
	if not (GameSettings.is_mobile() or force):
		return {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		win = DisplayServer.screen_get_size()
	return safe_insets(viewport_size, win, safe)
