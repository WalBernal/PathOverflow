class_name SaveMeta
## Sello de sincronización de cada pieza guardada (T237): personaje, alijo y clasificación
## llevan `sync = {revision, updated_at, device_id, device_name}`. La revisión sube en uno
## en cada guardado; con ella y con el dispositivo se sabe, sin abrir la pieza, cuál de dos
## copias es más nueva y si las dos cambiaron por separado (T243, T244).
## El dispositivo es un id al azar por instalación (settings.cfg → [device]) con un nombre
## legible que el jugador podrá cambiar («PC de casa», «Celular»).

const SECTION := "device"


## Id de esta instalación (se crea la primera vez).
static func device_id() -> String:
	var id := String(GameSettings.get_value(SECTION, "id", ""))
	if id == "":
		id = new_device_id()
		GameSettings.set_value(SECTION, "id", id)
	return id


static func new_device_id() -> String:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return "%08x%08x" % [rng.randi(), rng.randi()]


## Nombre legible de esta instalación: el que puso el jugador o uno por defecto.
static func device_name() -> String:
	var name := String(GameSettings.get_value(SECTION, "name", ""))
	return name if name != "" else default_device_name(OS.get_name(), OS.get_model_name())


static func set_device_name(name: String) -> void:
	GameSettings.set_value(SECTION, "name", name.strip_edges().substr(0, 24))


## «Celular (Pixel 8)», «PC (Windows)»...
static func default_device_name(os_name: String, model: String) -> String:
	if os_name in ["Android", "iOS"]:
		return "Celular (%s)" % model if model != "" and model != "GenericDevice" else "Celular"
	return "PC (%s)" % os_name


## El sello siguiente al de `previous` (vacío = pieza que nunca lo tuvo: revisión 1).
static func next(previous: Dictionary, id := "", name := "", now := 0) -> Dictionary:
	return {
		"revision": revision(previous) + 1,
		"updated_at": now if now > 0 else int(Time.get_unix_time_from_system()),
		"device_id": id if id != "" else device_id(),
		"device_name": name if name != "" else device_name(),
	}


## Lo que viene de un archivo, saneado (los JSON traen los enteros como decimales).
static func sanitize(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or (raw as Dictionary).is_empty():
		return {}
	return {
		"revision": maxi(0, int(raw.get("revision", 0))),
		"updated_at": maxi(0, int(raw.get("updated_at", 0))),
		"device_id": String(raw.get("device_id", "")),
		"device_name": String(raw.get("device_name", "")),
	}


static func revision(sync: Dictionary) -> int:
	return maxi(0, int(sync.get("revision", 0)))


## Cómo queda `mine` frente a `theirs` (dos sellos de la misma pieza):
## "same" iguales · "newer" la mía es posterior · "older" la suya es posterior ·
## "conflict" misma revisión guardada en dispositivos distintos (cambiaron las dos).
static func compare(mine: Dictionary, theirs: Dictionary) -> String:
	var a := revision(mine)
	var b := revision(theirs)
	if a != b:
		return "newer" if a > b else "older"
	if String(mine.get("device_id", "")) == String(theirs.get("device_id", "")) \
			and int(mine.get("updated_at", 0)) == int(theirs.get("updated_at", 0)):
		return "same"
	return "same" if a == 0 else "conflict"
