class_name HeroSprite
extends Node2D
## Rig 2D modular del personaje (Fase 2, compatible con la API de StudentHero/PlayerSprite).
## En vez de depender de 2-4 cuadros rígidos horneados en CPU, anima cada pieza
## (pierna izq., pierna der., torso, cabeza con seguimiento con retardo y WeaponPivot 360°)
## de forma continua a 60 fps, con sombra dinámica y estelas de tajo (slash smears).
## Sus pies van en (0, 0).

const HERO_SCALE := 1.35
const SHADER := preload("res://assets/shaders/hero_tint.gdshader")
## Pivotes en coordenadas de celda (StudentHero.CELL = 60×56, FEET = 29,49).
const PIVOT_HIP_L := Vector2(25.0, 43.0)
const PIVOT_HIP_R := Vector2(32.0, 43.0)
const PIVOT_HIP_SIDE := Vector2(28.0, 43.0)
const PIVOT_TORSO := Vector2(29.0, 42.0)
const PIVOT_NECK := Vector2(29.0, 30.0)
const HAND_FRONT := Vector2(19.0, 39.0)
const HAND_SIDE := Vector2(31.0, 38.0)

var appearance: Dictionary = CharacterAppearance.default():
	set(value):
		if value == appearance and not _parts.is_empty():
			return
		appearance = value
		_parts = []
		queue_redraw()
var tint := Color(0, 0, 0, 0):
	set(value):
		tint = value
		if material:
			(material as ShaderMaterial).set_shader_parameter("tint", value)
var sprite_scale := 1.0

var _parts: Array = []
var _weapon_art_id := ""
var _weapon_data: Dictionary = {}
var _weapon_kind := ""
var _facing := Vector2.DOWN
var _pose: Dictionary = {}
var _walk_phase := -1.0
var _flip := false
var _dir := 0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var m := ShaderMaterial.new()
	m.shader = SHADER
	material = m
	tint = tint


static func available() -> bool:
	return StudentHero.available()


func set_pose(facing: Vector2, pose: Dictionary, walk_phase := -1.0) -> void:
	_facing = facing.normalized() if facing.length_squared() > 0.0001 else Vector2.DOWN
	_pose = pose
	_walk_phase = walk_phase
	var d: Array = StudentHero.dir_for(_facing)
	_dir = int(d[0])
	_flip = bool(d[1])
	if _parts.is_empty():
		_parts = StudentHero.parts_textures(appearance)
	var weapon := String(pose.get("weapon", ""))
	_weapon_kind = weapon
	var art_id := WeaponArt.art_for(String(appearance.get("eq_weapon", "")), weapon) if weapon != "" else ""
	if art_id != _weapon_art_id:
		_weapon_art_id = art_id
		_weapon_data = WeaponArt.weapon_texture(art_id) if art_id != "" else {}
	scale = Vector2.ONE
	queue_redraw()


## Dónde brillan las manos (píxeles de la hoja desde los pies, sin HERO_SCALE).
static func glow_points(state: String, facing: Vector2) -> Array[Vector2]:
	var d: Array = StudentHero.dir_for(facing)
	if int(d[0]) == StudentHero.Dir.SIDE:
		var ahead := -1.0 if bool(d[1]) else 1.0
		match state:
			"summon":
				return [Vector2(ahead * 10.0, -2.0)]
			"aura":
				return [Vector2(ahead * 8.0, -19.0), Vector2(ahead * 3.0, -21.0)]
		return [Vector2(ahead * 8.0, -18.0)]
	var side := -1.0 if facing.x < -0.3 else 1.0
	match state:
		"summon":
			return [Vector2(side * -9.0, -3.0)]
		"aura":
			return [Vector2(-11.0, -11.0), Vector2(11.0, -11.0)]
	return [Vector2(side * -10.0, -9.0)]


func _draw() -> void:
	if _parts.is_empty() or _dir >= _parts.size():
		return
	var s := HERO_SCALE
	var cell := Vector2(StudentHero.CELL)
	var feet := Vector2(StudentHero.FEET)
	var dir_parts: Dictionary = _parts[_dir]
	var state := String(_pose.get("state", "idle"))
	var t := clampf(float(_pose.get("t", 0.0)), 0.0, 1.0)
	var time := float(_pose.get("time", 0.0))
	var moving := _walk_phase >= 0.0 and state in ["idle", "walk", "run"]
	var running := state == "run"
	var sx := -1.0 if _flip else 1.0

	# --- Cinemática continua por estado (60 fps) ---
	var root_lift := 0.0
	var root_rot := 0.0
	var root_scale := Vector2.ONE
	var torso_off := Vector2.ZERO
	var torso_rot := 0.0
	var head_off := Vector2.ZERO
	var head_rot := 0.0
	var leg_l_off := Vector2.ZERO
	var leg_r_off := Vector2.ZERO
	var leg_l_rot := 0.0
	var leg_r_rot := 0.0

	if moving:
		var amp := 1.35 if running else 1.0
		var ph := _walk_phase
		var step := absf(sin(ph))
		var land := pow(1.0 - step, 3.0)
		root_lift = -2.6 * amp * step
		root_scale = Vector2(1.0 + 0.045 * land, 1.0 - 0.045 * land)
		# Inclinación natural hacia adelante al correr/caminar.
		torso_rot = (0.11 if running else 0.05) * (1.0 if _dir == StudentHero.Dir.SIDE else sin(ph) * 0.45)
		torso_off.y = -0.8 * step
		# Seguimiento con retardo (secondary motion) en la cabeza.
		var lag := sin(ph * 2.0 - 0.65)
		head_off.y = -1.2 * amp * lag
		head_rot = -torso_rot * 0.45 + 0.035 * sin(ph - 0.4)
		# Zancadas fluidas por pierna.
		var l_sin := sin(ph)
		var r_sin := sin(ph + PI)
		var l_lift := maxf(0.0, l_sin) * 3.4 * amp
		var r_lift := maxf(0.0, r_sin) * 3.4 * amp
		if _dir == StudentHero.Dir.SIDE:
			leg_l_off = Vector2(cos(ph) * 4.2 * amp, -l_lift)
			leg_r_off = Vector2(cos(ph + PI) * 4.2 * amp, -r_lift)
			leg_l_rot = -cos(ph) * 0.28 * amp
			leg_r_rot = -cos(ph + PI) * 0.28 * amp
		else:
			leg_l_off = Vector2(0.0, -l_lift * 0.85)
			leg_r_off = Vector2(0.0, -r_lift * 0.85)
			leg_l_rot = l_sin * 0.14 * amp
			leg_r_rot = -r_sin * 0.14 * amp
	else:
		match state:
			"idle", "aura":
				var freq := 3.4 if state == "aura" else 2.4
				var b := sin(time * freq)
				var b_lag := sin(time * freq - 0.6)
				torso_off.y = -0.7 * b
				root_scale = Vector2(1.0 - 0.02 * b, 1.0 + 0.025 * b)
				head_off.y = -1.0 * b_lag
				head_rot = 0.025 * sin(time * 1.4)
			"attack":
				# Anticipación (0..0.22) → Barrido explosivo (0.22..0.62) → Recuperación.
				if t < 0.22:
					var k := t / 0.22
					torso_rot = -0.18 * k
					torso_off = Vector2(-1.8 * k, 1.2 * k)
					root_scale = Vector2(1.0 + 0.06 * k, 1.0 - 0.06 * k)
				elif t < 0.62:
					var k := (t - 0.22) / 0.40
					var snap := sin(k * PI)
					torso_rot = lerpf(-0.18, 0.22, minf(1.0, k * 1.6))
					torso_off = Vector2(3.2 * snap, -1.0 * snap)
					root_scale = Vector2(1.0 + 0.10 * snap, 1.0 - 0.08 * snap)
				else:
					var k := (t - 0.62) / 0.38
					torso_rot = lerpf(0.22, 0.0, k)
					torso_off = Vector2(lerpf(1.5, 0.0, k), 0.0)
				head_off = torso_off * 0.85 + Vector2(0.0, -0.5)
				head_rot = torso_rot * 0.5
			"shoot":
				# Retroceso elástico al disparar proyectiles.
				var kick := exp(-pow((t - 0.18) / 0.14, 2.0))
				torso_off = Vector2(-2.6 * kick, 0.6 * kick)
				torso_rot = -0.14 * kick
				head_off = torso_off * 0.7
				root_scale = Vector2(1.0 - 0.06 * kick, 1.0 + 0.06 * kick)
			"cast", "channel":
				var pulse := sin(time * 11.0) if state == "channel" else sin(t * PI)
				torso_off.y = -1.6 * absf(pulse)
				head_off.y = -2.2 * absf(pulse)
				root_scale = Vector2(1.0 - 0.03 * pulse, 1.0 + 0.045 * pulse)
			"dodge":
				# Voltereta/esquiva fluida con squash aerodinámico.
				var arc := sin(t * PI)
				root_lift = -5.5 * arc
				root_rot = t * TAU * (1.0 if _facing.x >= 0.0 else -1.0) * sx
				root_scale = Vector2(1.0 + 0.14 * arc, 1.0 - 0.14 * arc)
			"leap":
				var imp := 0.62
				if t < imp:
					var air := sin(PI * clampf(t / imp, 0.0, 1.0))
					root_lift = -13.5 * air
					torso_rot = -0.15 + 0.3 * (t / imp)
					root_scale = Vector2(1.0 - 0.08 * air, 1.0 + 0.12 * air)
				else:
					var k := exp(-pow((t - imp) / 0.14, 2.0))
					root_scale = Vector2(1.0 + 0.18 * k, 1.0 - 0.15 * k)
					torso_off.y = 2.5 * k
					head_off.y = 3.2 * k
			"shout":
				if t < 0.35:
					var k := t / 0.35
					root_scale = Vector2(1.0 + 0.08 * k, 1.0 - 0.08 * k)
					torso_off.y = 1.8 * k
				else:
					var k := sin(PI * clampf((t - 0.35) / 0.65, 0.0, 1.0))
					root_scale = Vector2(1.0 - 0.05 * k, 1.0 + 0.12 * k)
					torso_off.y = -2.5 * k
					head_off.y = -3.4 * k
			"summon":
				var k := sin(t * PI)
				torso_rot = 0.2 * k
				torso_off = Vector2(1.8 * k, 2.2 * k)
				head_off = torso_off * 0.9
			"hurt":
				var k := sin(t * PI)
				torso_off = Vector2(-3.0 * k, 0.8 * k)
				torso_rot = -0.22 * k
				head_off = torso_off * 1.15
				root_scale = Vector2(1.0 - 0.08 * k, 1.0 + 0.08 * k)
			"dead":
				# Caída suave rotando sobre los pies con pequeño rebote al final.
				var fall := minf(1.0, t * 1.25)
				var ease_fall := 1.0 - pow(1.0 - fall, 3.0)
				root_rot = (PI * 0.48) * ease_fall
				root_lift = 2.0 * ease_fall

	# --- Sombra dinámica en el suelo (se achica al saltar) ---
	var shadow_k := clampf(1.0 + root_lift / 28.0, 0.45, 1.15)
	draw_set_transform(Vector2(0.0, 2.0), 0.0, Vector2(shadow_k, 0.36 * shadow_k))
	draw_circle(Vector2.ZERO, 13.0 * s, Color(0.04, 0.03, 0.08, 0.42))
	draw_set_transform(Vector2.ZERO)

	# --- Arma 360° detrás del cuerpo cuando apunta hacia arriba ---
	var weapon_behind := _facing.y < -0.25 and _weapon_kind != WeaponArt.PROP
	if weapon_behind and state != "dead":
		_draw_weapon_pivot(s, feet, root_lift, torso_off, state, t, time)

	# --- Piernas, torso y cabeza con pivotes propios ---
	var base_tf := Transform2D(root_rot, Vector2(sx * root_scale.x * s, root_scale.y * s), 0.0, Vector2(0.0, root_lift * s))
	if _dir == StudentHero.Dir.SIDE:
		_draw_part(dir_parts["leg_r"], base_tf, PIVOT_HIP_SIDE, leg_r_off, leg_r_rot, feet, cell)
		_draw_part(dir_parts["leg_l"], base_tf, PIVOT_HIP_SIDE, leg_l_off, leg_l_rot, feet, cell)
	else:
		_draw_part(dir_parts["leg_l"], base_tf, PIVOT_HIP_L, leg_l_off, leg_l_rot, feet, cell)
		_draw_part(dir_parts["leg_r"], base_tf, PIVOT_HIP_R, leg_r_off, leg_r_rot, feet, cell)
	_draw_part(dir_parts["torso"], base_tf, PIVOT_TORSO, torso_off, torso_rot, feet, cell)
	_draw_part(dir_parts["head"], base_tf, PIVOT_NECK, head_off, head_rot, feet, cell)

	# --- Arma 360° delante del cuerpo + Arco de estela (slash smear) ---
	if not weapon_behind and state != "dead":
		_draw_weapon_pivot(s, feet, root_lift, torso_off, state, t, time)

	draw_set_transform(Vector2.ZERO)


func _draw_part(tex: Texture2D, base_tf: Transform2D, pivot_cell: Vector2, off_cell: Vector2, rot: float, feet: Vector2, cell: Vector2) -> void:
	if tex == null:
		return
	var pivot_local := pivot_cell - feet
	var part_tf := Transform2D(0.0, pivot_local + off_cell) * Transform2D(rot, Vector2.ZERO) * Transform2D(0.0, -pivot_local)
	draw_set_transform_matrix(base_tf * part_tf)
	draw_texture_rect(tex, Rect2(-feet, cell), false)


## WeaponPivot 360°: apunta suavemente hacia _facing, con arco de tajo, estocada, retroceso
## y estela de barrido (slash smear) en ataques cuerpo a cuerpo.
func _draw_weapon_pivot(s: float, feet: Vector2, root_lift: float, torso_off: Vector2, state: String, t: float, time: float) -> void:
	if _weapon_data.is_empty():
		return
	var tex: Texture2D = _weapon_data["tex"]
	var grip: Vector2 = _weapon_data["grip"]
	var wsize := Vector2(_weapon_data["size"] as Vector2i)
	var is_prop := _weapon_kind == WeaponArt.PROP

	var hand_cell := HAND_SIDE if _dir == StudentHero.Dir.SIDE else HAND_FRONT
	var hand_x := (hand_cell.x - feet.x) * (-1.0 if _flip else 1.0)
	var hand_y := (hand_cell.y - feet.y) + root_lift + torso_off.y
	var hand_pos := Vector2(hand_x, hand_y) * s

	if is_prop:
		# Objetos de NPC (taza de café, laptop, monitor): van derechos con suave balanceo.
		var bob := sin(time * 2.4) * 1.2
		draw_set_transform(hand_pos + Vector2(0.0, bob), sin(time * 1.8) * 0.05, Vector2(s, s))
		draw_texture_rect(tex, Rect2(-grip, wsize), false)
		return

	var aim_angle := _facing.angle()
	# El sprite del arma apunta hacia arriba (-PI/2); sumar PI/2 la alinea con aim_angle.
	var base_rot := aim_angle + PI * 0.5
	var reach := Vector2.from_angle(aim_angle) * (6.0 * s)
	var swing_rot := 0.0
	var thrust := 0.0
	var flip_y := -1.0 if _facing.x < 0.0 else 1.0

	match state:
		"idle", "walk", "run":
			var sway := sin(_walk_phase if _walk_phase >= 0.0 else time * 2.4) * 0.14
			swing_rot = -0.35 * flip_y + sway
		"attack":
			if _weapon_kind == "dagger":
				# Estocada rápida hacia adelante.
				if t < 0.25:
					thrust = -5.0 * (t / 0.25)
				elif t < 0.60:
					thrust = lerpf(-5.0, 12.0, sin(((t - 0.25) / 0.35) * PI))
				else:
					thrust = lerpf(4.0, 0.0, (t - 0.60) / 0.40)
			else:
				# Barrido amplio con anticipación → tajo rápido → seguimiento.
				var start_a := -1.85 * flip_y
				var end_a := 1.95 * flip_y
				if t < 0.20:
					var k := t / 0.20
					swing_rot = lerpf(-0.35 * flip_y, start_a, k * k)
				elif t < 0.60:
					var k := (t - 0.20) / 0.40
					var ease_out := 1.0 - pow(1.0 - k, 3.0)
					swing_rot = lerpf(start_a, end_a, ease_out)
					thrust = 4.0 * sin(k * PI)
				else:
					var k := (t - 0.60) / 0.40
					swing_rot = lerpf(end_a, -0.35 * flip_y, k)
		"shoot":
			var kick := exp(-pow((t - 0.18) / 0.12, 2.0))
			thrust = -6.0 * kick
			swing_rot = -0.25 * flip_y * kick
		"cast", "channel", "aura":
			var pulse := sin(time * 9.0) if state == "channel" else sin(t * PI)
			reach = Vector2(0.0, -9.0 * s) + Vector2.from_angle(aim_angle) * (4.0 * s)
			base_rot = 0.0
			swing_rot = 0.18 * pulse
		"leap":
			swing_rot = lerpf(-1.6 * flip_y, 1.5 * flip_y, clampf(t * 1.4, 0.0, 1.0))
		"shout":
			reach = Vector2(0.0, -10.0 * s)
			base_rot = 0.0
			swing_rot = -0.15 * flip_y
		"summon":
			swing_rot = lerpf(-1.0 * flip_y, 1.2 * flip_y, sin(t * PI))

	var pivot_pos := hand_pos + reach + Vector2.from_angle(aim_angle) * (thrust * s)

	# --- Estela de tajo (Slash Smear Arc) durante el barrido cuerpo a cuerpo ---
	if state == "attack" and _weapon_kind != "dagger" and t >= 0.20 and t <= 0.68:
		_draw_slash_smear(hand_pos + Vector2.from_angle(aim_angle) * (4.0 * s), aim_angle, flip_y, t, s)

	draw_set_transform(pivot_pos, base_rot + swing_rot, Vector2(s, s))
	draw_texture_rect(tex, Rect2(-grip, wsize), false)


## Arco de estela aditivo de 3 capas durante un golpe cuerpo a cuerpo (Game Feel).
func _draw_slash_smear(center: Vector2, aim_angle: float, flip_y: float, t: float, s: float) -> void:
	var k := clampf((t - 0.20) / 0.48, 0.0, 1.0)
	var alpha := sin(k * PI) * (1.0 - 0.35 * k)
	if alpha <= 0.02:
		return
	var glow: Color = _pose.get("glow", Color("e8d8b0"))
	if glow == Color.WHITE:
		glow = Color("9fd8ff")
	var start_a := aim_angle - 1.55 * flip_y
	var cur_a := lerpf(start_a, aim_angle + 1.55 * flip_y, minf(1.0, k * 1.35))
	var tail_a := lerpf(start_a, cur_a, 0.25 + 0.65 * k)
	var r_out := 22.0 * s
	var r_in := 11.0 * s
	var steps := 10
	var pts := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(tail_a, cur_a, float(i) / steps)
		pts.append(center + Vector2.from_angle(a) * r_out)
	for i in range(steps, -1, -1):
		var a := lerpf(tail_a, cur_a, float(i) / steps)
		var width_k := float(i) / steps
		pts.append(center + Vector2.from_angle(a) * lerpf(r_out - 2.0, r_in, width_k))
	draw_set_transform(Vector2.ZERO)
	draw_colored_polygon(pts, Color(glow, 0.32 * alpha))
	var core_pts := PackedVector2Array()
	for i in steps + 1:
		var a := lerpf(lerpf(tail_a, cur_a, 0.35), cur_a, float(i) / steps)
		core_pts.append(center + Vector2.from_angle(a) * (r_out - 2.0))
	draw_polyline(core_pts, Color(glow.lightened(0.6), 0.85 * alpha), 3.0, true)
