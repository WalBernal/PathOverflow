class_name Prof
extends RefCounted
## Cronómetro por función para la prueba de rendimiento (PerfTest, T278): cuánto tardan el
## `_process`, el `_physics_process` y el `_draw` de cada pieza del mundo y de la interfaz.
## Apagado no guarda nada (una comparación por llamada). Cada función medida es un envoltorio
## al final de su archivo que llama a `<nombre>__body`.

static var on := false
static var usec := {}


static func add(key: StringName, t0: int) -> void:
	if on:
		usec[key] = int(usec.get(key, 0)) + Time.get_ticks_usec() - t0


## Empieza a medir desde cero.
static func start() -> void:
	usec.clear()
	on = true


## Deja de medir y devuelve {función: microsegundos acumulados}.
static func stop() -> Dictionary:
	on = false
	var result := usec.duplicate()
	usec.clear()
	return result