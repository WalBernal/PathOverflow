class_name BossGroup
extends RefCounted
## Lo que un jefe le hace a un grupo y no a un jugador solo (T268): dos ataques que se
## turnan y que no se esquivan corriendo, sino colocándose bien.
##
## - **Repartirse** («fork bomb»): cada jugador queda marcado con un anillo; al estallar,
##   cada marca daña a los **demás** que estén dentro. Juntos, os matáis entre vosotros.
## - **Juntarse** («carga compartida»): un golpe enorme sobre uno; se reparte entre todos
##   los que estén dentro de su anillo. Solo, casi te mata.
##
## Lógica pura: el mundo (el del anfitrión) le da el paso del tiempo y aplica el daño.

const SPREAD := "spread"
const STACK := "stack"
## Segundos de aviso antes de que estalle.
const WARN := 2.8
const SPREAD_RADIUS := 150.0
const STACK_RADIUS := 130.0
## Repartirse: parte de su vida máxima que pierde cada uno por cada marca ajena que le pille.
const SPREAD_DAMAGE := 0.3
## Juntarse: parte de la vida máxima de cada uno que cae sobre el anillo, a repartir.
const STACK_DAMAGE := 0.9
const NAMES := {SPREAD: "Fork bomb", STACK: "Carga compartida"}
const TEXTS := {SPREAD: "¡Repartíos! Cada marca daña a los demás que tenga cerca.", STACK: "¡Juntaos con %s! El golpe se reparte entre los que estén a su lado."}
const COLORS := {SPREAD: "ff6a5a", STACK: "5cd0ff"}

## El ataque en curso ("" = ninguno), cuánto le queda y a quién apunta (índices de jugador).
var kind := ""
var left := 0.0
var targets: Array = []
var _cooldown := -1.0
var _next := SPREAD
## Cuántos ha lanzado (para el informe y las pruebas).
var done := 0


## Cada cuánto lanza uno: con más jugadores, más seguido.
static func interval(players: int) -> float:
	return clampf(16.0 - 2.0 * (players - 2), 10.0, 16.0)


func reset() -> void:
	kind = ""
	left = 0.0
	targets = []
	_cooldown = -1.0
	_next = SPREAD


## Un paso. `alive`: quién está en pie, por índice de jugador. Devuelve "start" (acaba de
## empezar un ataque: avisar), "resolve" (estalla: aplicar `damage`), o "".
func tick(delta: float, alive: Array, rng: RandomNumberGenerator = null) -> String:
	var standing: Array = []
	for i in alive.size():
		if alive[i]:
			standing.append(i)
	if standing.size() < 2:
		reset()   # con uno solo en pie no hay nada que repartir ni con quién juntarse
		return ""
	if kind != "":
		left -= delta
		if left <= 0.0:
			return "resolve"
		return ""
	if _cooldown < 0.0:
		_cooldown = interval(alive.size()) * 0.6   # el primero llega antes
	_cooldown -= delta
	if _cooldown > 0.0:
		return ""
	kind = _next
	_next = STACK if kind == SPREAD else SPREAD
	left = WARN
	if kind == SPREAD:
		targets = standing
	else:
		targets = [standing[(rng.randi() if rng != null else done) % standing.size()]]
	return "start"


## El daño que le toca a cada jugador al estallar (misma longitud que `positions`), y el
## ataque queda terminado. `max_lives`: la vida máxima de cada uno.
func resolve(positions: Array, alive: Array, max_lives: Array) -> Array:
	var out := damage(kind, targets, positions, alive, max_lives)
	done += 1
	kind = ""
	targets = []
	_cooldown = interval(alive.size())
	return out


static func damage(p_kind: String, p_targets: Array, positions: Array, alive: Array, max_lives: Array) -> Array:
	var out: Array = []
	out.resize(positions.size())
	out.fill(0.0)
	if p_kind == SPREAD:
		for t in p_targets:
			if t >= positions.size() or not alive[t]:
				continue
			for o in positions.size():
				if o != t and alive[o] and (positions[o] as Vector2).distance_to(positions[t]) <= SPREAD_RADIUS:
					out[o] += float(max_lives[o]) * SPREAD_DAMAGE
	elif p_kind == STACK:
		for t in p_targets:
			if t >= positions.size():
				continue
			var inside: Array = []
			for o in positions.size():
				if alive[o] and (o == t or (positions[o] as Vector2).distance_to(positions[t]) <= STACK_RADIUS):
					inside.append(o)
			for o in inside:
				out[o] += float(max_lives[o]) * STACK_DAMAGE / inside.size()
	return out


static func radius_of(p_kind: String) -> float:
	return SPREAD_RADIUS if p_kind == SPREAD else STACK_RADIUS


## El aviso al empezar: «Fork bomb\n¡Repartíos!…».
static func announce(p_kind: String, target_name := "") -> String:
	var text := String(TEXTS.get(p_kind, ""))
	return "%s\n%s" % [NAMES.get(p_kind, ""), (text % target_name) if text.contains("%s") else text]
