class_name Sim
extends RefCounted
## El azar de la simulación (T254). Todo lo que decide algo del juego —qué enemigo sale,
## si un golpe es crítico, qué cae— tira de `Sim.randf()` y compañía, que salen de un
## generador sembrado con la semilla de la sesión: la misma semilla da la misma partida.
## Lo que solo se ve o se oye (chispas, temblor de cámara, tono de un sonido) usa `Sim.fx`,
## que va por libre y no gasta números de la simulación. En `scripts/game/` y
## `scripts/items/` no queda azar global (lo vigila una prueba).

## La simulación.
static var rng := RandomNumberGenerator.new()
## Lo visual y lo sonoro: nunca decide nada.
static var fx := RandomNumberGenerator.new()
## La semilla con la que se sembró (0: todavía ninguna).
static var session_seed := 0
static var _random_session := false


## Siembra la simulación. Con la misma semilla, la misma secuencia.
static func seed_session(value: int) -> void:
	session_seed = value
	_random_session = false
	rng.seed = hash([value, "simulacion"])   # (poner la semilla reinicia también el estado)


## Al entrar al mundo: en una partida en red, la semilla de la sesión (una sola vez por
## sesión, no en cada zona); jugando solo, una al azar la primera vez.
static func begin(net_seed := 0) -> void:
	if net_seed != 0:
		if net_seed != session_seed or _random_session:
			seed_session(net_seed)
		return
	if _random_session:
		return
	var fresh := RandomNumberGenerator.new()
	fresh.randomize()
	seed_session(int(fresh.randi() & 0x7fffffff) + 1)
	_random_session = true


## Una semilla nueva para otro generador (el del botín, el de la zona), sacada de la simulación.
static func derive() -> int:
	return int(rng.randi() & 0x7fffffff)


static func randf() -> float:
	return rng.randf()


static func randi() -> int:
	return rng.randi()


static func randf_range(from: float, to: float) -> float:
	return rng.randf_range(from, to)


static func randi_range(from: int, to: int) -> int:
	return rng.randi_range(from, to)


## Un elemento al azar (null si está vacío), como `Array.pick_random()`.
static func pick(list: Array) -> Variant:
	return list[rng.randi_range(0, list.size() - 1)] if not list.is_empty() else null


## Baraja en el sitio, como `Array.shuffle()`.
static func shuffle(list: Array) -> void:
	for i in range(list.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = list[i]
		list[i] = list[j]
		list[j] = tmp
