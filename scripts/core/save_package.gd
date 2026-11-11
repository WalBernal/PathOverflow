class_name SavePackage
## Paquete de partida (T237): un espacio de guardado entero (personajes, alijo y
## clasificación) en una sola pieza que se puede llevar a otro dispositivo o subir a la
## nube. Cada pieza viaja con su sello de sincronización (SaveMeta), un resumen para
## enseñarla sin abrirla y una huella para saber que llegó entera.
##
## Al desempaquetar se valida todo antes de tocar nada y **siempre** se deja una copia de
## lo que hay en `user://copias/<fecha>/`: nunca se pisa una partida sin poder volver.
## Lo que no viene en el paquete no se borra.
##
##   var paquete := SavePackage.pack(CharacterSaves.slot_root(CharacterSaves.slot()))
##   var r := SavePackage.unpack(paquete, CharacterSaves.slot_root(CharacterSaves.slot()))

## Formato del paquete (no el de cada pieza: ese es CharacterData.SAVE_VERSION, etc.).
const FORMAT := 1
const BACKUPS_DIR := "user://copias"
## Copias que se conservan (las más viejas se borran al hacer una nueva).
const BACKUPS_KEPT := 10
## Versión más nueva que este juego sabe leer de cada tipo de pieza.
static var KINDS: Dictionary:
	get:
		return {"character": CharacterData.SAVE_VERSION, "stash": Stash.SAVE_VERSION, "ladder": Ladder.BOARD_VERSION}


## Empaqueta el espacio que vive en `root` («user://» o «user://espacio_2/»).
## `ladder_path`: la clasificación (es una sola para todos los espacios; "" = sin ella).
static func pack(root: String, ladder_path := Ladder.BOARD_PATH) -> Dictionary:
	var pieces: Array = []
	for data in CharacterSaves.list_all(root + "characters"):
		pieces.append(piece("character", String(data["id"]), data))
	var stash := _read_json(root + "stash.json")
	if not stash.is_empty():
		pieces.append(piece("stash", "stash", stash))
	if ladder_path != "":
		var ladder := _read_json(ladder_path)
		if not ladder.is_empty():
			pieces.append(piece("ladder", "ladder", ladder))
	return {
		"format": FORMAT,
		"game_version": GameVersion.full(),
		"created_at": int(Time.get_unix_time_from_system()),
		"device": {"id": SaveMeta.device_id(), "name": SaveMeta.device_name()},
		"pieces": pieces,
	}


## Una pieza del paquete: los datos tal cual, con su sello, su resumen y su huella.
static func piece(kind: String, id: String, data: Dictionary) -> Dictionary:
	return {
		"kind": kind,
		"id": id,
		"version": version_of(kind, data),
		"sync": SaveMeta.sanitize(data.get("sync", {})),
		"summary": summary(kind, data),
		"hash": hash_of(data),
		"data": data,
	}


static func version_of(kind: String, data: Dictionary) -> int:
	return int(data.get("save_version" if kind == "character" else "version", 1))


## Huella de unos datos: no depende del orden de las claves ni de si un número entero
## se leyó como decimal (un JSON releído los devuelve todos como decimales).
static func hash_of(data: Variant) -> String:
	return _canonical(data).sha256_text()


static func _canonical(v: Variant) -> String:
	if v is Dictionary:
		var keys: Array = v.keys().map(func(k: Variant) -> String: return String(k))
		keys.sort()
		var by_name := {}
		for k in v:
			by_name[String(k)] = v[k]
		var parts: PackedStringArray = []
		for k in keys:
			parts.append(JSON.stringify(k) + ":" + _canonical(by_name[k]))
		return "{" + ",".join(parts) + "}"
	if v is Array:
		var parts: PackedStringArray = []
		for item in v:
			parts.append(_canonical(item))
		return "[" + ",".join(parts) + "]"
	if v is float or v is int:
		var f := float(v)
		# Los decimales, con 10 cifras significativas: un número que va y vuelve como
		# texto (el archivo, la nube) puede cambiar en la cifra 15 y no debe cambiar la huella.
		return str(int(f)) if is_finite(f) and f == floorf(f) and absf(f) < 9.0e15 else "%.9e" % f
	return JSON.stringify(v)


## Lo que se enseña de una pieza sin abrirla (T240: las dos columnas de «este
## dispositivo» y «la nube»).
static func summary(kind: String, data: Dictionary) -> Dictionary:
	match kind:
		"character":
			var flags: Dictionary = data.get("flags", {}) if data.get("flags") is Dictionary else {}
			return {
				"name": String(data.get("name", "?")),
				"class_id": String(data.get("class_id", "")),
				"ascendancy_id": String(data.get("ascendancy_id", "")),
				"level": int(data.get("level", 1)),
				"zone": String(flags.get("zone", "")),
				"play_time": float(data.get("play_time", 0.0)),
				"last_played": int(data.get("last_played", 0)),
			}
		"stash":
			var items := 0
			for tab in data.get("tabs", []):
				if tab is Array:
					for item in tab:
						if item is Dictionary:
							items += 1
			return {"items": items}
		"ladder":
			var bosses: Dictionary = data.get("bosses", {}) if data.get("bosses") is Dictionary else {}
			return {"waves": (data.get("waves", []) as Array).size() if data.get("waves") is Array else 0, "bosses": bosses.size()}
	return {}


## "" si el paquete se puede desempaquetar; si no, el motivo, para enseñarlo tal cual.
static func validate(pkg: Variant) -> String:
	if not (pkg is Dictionary) or not (pkg.get("pieces") is Array):
		return "Esto no es una partida de Path Overflow."
	if int(pkg.get("format", 0)) > FORMAT:
		return "Esta partida se guardó con una versión más nueva del juego (%s). Actualiza para abrirla." % String(pkg.get("game_version", "?"))
	if int(pkg.get("format", 0)) < 1:
		return "Esto no es una partida de Path Overflow."
	for p in pkg["pieces"]:
		if not (p is Dictionary) or not (p.get("data") is Dictionary):
			return "La partida llegó incompleta. Vuelve a intentarlo."
		var kind := String(p.get("kind", ""))
		if not KINDS.has(kind):
			return "Esta partida se guardó con una versión más nueva del juego (%s). Actualiza para abrirla." % String(pkg.get("game_version", "?"))
		if version_of(kind, p["data"]) > int(KINDS[kind]):
			return "Esta partida se guardó con una versión más nueva del juego (%s). Actualiza para abrirla." % String(pkg.get("game_version", "?"))
		if hash_of(p["data"]) != String(p.get("hash", "")):
			return "La partida llegó dañada (%s). Vuelve a intentarlo." % _piece_name(p)
		if kind == "character" and (String(p["data"].get("id", "")) == "" or String(p["data"].get("class_id", "")) == "" \
				or String(p["data"].get("id", "")) != String(p.get("id", "")) or not String(p["data"]["id"]).is_valid_filename()):
			return "La partida llegó dañada (%s). Vuelve a intentarlo." % _piece_name(p)
	return ""


static func _piece_name(p: Dictionary) -> String:
	match String(p.get("kind", "")):
		"character":
			return String((p.get("summary", {}) as Dictionary).get("name", p.get("id", "personaje")))
		"stash":
			return "alijo"
		"ladder":
			return "clasificación"
	return "pieza"


## Desempaqueta en `root`. Devuelve {error, backup, written}: `error` vacío si todo fue
## bien; `backup`, la carpeta con la copia de lo que había; `written`, las piezas escritas.
## `only`: ids de las piezas que se quieren (vacío = todas).
static func unpack(pkg: Variant, root: String, ladder_path := Ladder.BOARD_PATH, only: Array = [],
		backups_dir := BACKUPS_DIR) -> Dictionary:
	var problem := validate(pkg)
	if problem != "":
		return {"error": problem, "backup": "", "written": []}
	var backup_dir := backup(root, ladder_path, backups_dir)
	if backup_dir == "":
		return {"error": "No se pudo hacer la copia de seguridad: no se cambió nada.", "backup": "", "written": []}
	var written: Array = []
	for p in pkg["pieces"]:
		var id := String(p["id"])
		if not only.is_empty() and not only.has(id):
			continue
		var err := OK
		match String(p["kind"]):
			"character":
				err = CharacterSaves.write(p["data"], root + "characters")
			"stash":
				err = _write_json(root + "stash.json", p["data"])
			"ladder":
				if ladder_path != "":
					err = _write_json(ladder_path, p["data"])
		if err != OK:
			return {"error": "No se pudo escribir %s (%s). Lo anterior está en la copia." % [_piece_name(p), error_string(err)],
				"backup": backup_dir, "written": written}
		written.append(id)
	return {"error": "", "backup": backup_dir, "written": written}


## Copia el espacio de `root` tal como está a una carpeta nueva de `backups_dir`.
## Devuelve la carpeta ("" si no se pudo). Conserva las BACKUPS_KEPT más recientes.
static func backup(root: String, ladder_path := Ladder.BOARD_PATH, backups_dir := BACKUPS_DIR) -> String:
	var dir := _new_backup_dir(backups_dir, "")
	if DirAccess.make_dir_recursive_absolute(dir + "/characters") != OK:
		return ""
	var chars := root + "characters"
	if DirAccess.dir_exists_absolute(chars):
		for f in DirAccess.get_files_at(chars):
			if f.ends_with(".json") and _copy(chars + "/" + f, dir + "/characters/" + f) != OK:
				return ""
	for pair in [[root + "stash.json", dir + "/stash.json"], [ladder_path, dir + "/ladder.json"]]:
		if String(pair[0]) != "" and FileAccess.file_exists(pair[0]) and _copy(pair[0], pair[1]) != OK:
			return ""
	_prune(backups_dir)
	return dir


## Guarda unas piezas sueltas como una copia más (T244: la versión de la nube que se va a
## sustituir al resolver un conflicto). `tag` se añade al nombre de la carpeta. Devuelve
## la carpeta ("" si no se pudo).
static func backup_pieces(pieces: Array, backups_dir := BACKUPS_DIR, tag := "nube") -> String:
	var dir := _new_backup_dir(backups_dir, tag)
	if DirAccess.make_dir_recursive_absolute(dir + "/characters") != OK:
		return ""
	for p in pieces:
		if not (p is Dictionary) or not (p.get("data") is Dictionary):
			return ""
		var err := OK
		match String(p.get("kind", "")):
			"character":
				if not String(p.get("id", "")).is_valid_filename():
					return ""
				err = _write_json("%s/characters/%s.json" % [dir, p["id"]], p["data"])
			"stash":
				err = _write_json(dir + "/stash.json", p["data"])
			"ladder":
				err = _write_json(dir + "/ladder.json", p["data"])
		if err != OK:
			return ""
	_prune(backups_dir)
	return dir


## Carpeta para una copia nueva: «<fecha>_<hora>_<nnn>[_<tag>]». El número cuenta las
## copias de ese mismo segundo, para que el orden alfabético sea siempre el del tiempo.
static func _new_backup_dir(backups_dir: String, tag: String) -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	var same := 0
	if DirAccess.dir_exists_absolute(backups_dir):
		for name in DirAccess.get_directories_at(backups_dir):
			if name.begins_with(stamp):
				same += 1
	var dir := "%s/%s_%03d%s" % [backups_dir, stamp, same, "" if tag == "" else "_" + tag]
	while DirAccess.dir_exists_absolute(dir):
		same += 1
		dir = "%s/%s_%03d%s" % [backups_dir, stamp, same, "" if tag == "" else "_" + tag]
	return dir


## «11-11-2026 · 06:40» (y de dónde salió) a partir del nombre de la carpeta de una copia.
static func backup_title(name: String) -> String:
	var parts := name.split("_")
	if parts.size() < 2 or parts[0].split("-").size() != 3:
		return name
	var d := parts[0].split("-")
	var t := parts[1].split("-")
	var title := "%s-%s-%s · %s:%s" % [d[2], d[1], d[0], t[0], t[1] if t.size() > 1 else "00"]
	if parts.has("nube"):
		title += " · versión de la nube"
	return title


## Copias que hay, de la más nueva a la más vieja: [{dir, name, characters}].
static func list_backups(backups_dir := BACKUPS_DIR) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not DirAccess.dir_exists_absolute(backups_dir):
		return out
	var names := Array(DirAccess.get_directories_at(backups_dir))
	names.sort()
	names.reverse()
	for name in names:
		var dir := "%s/%s" % [backups_dir, name]
		var chars := CharacterSaves.list_all(dir + "/characters")
		out.append({"dir": dir, "name": name, "title": backup_title(name), "characters": chars.size(),
			"names": chars.map(func(c: Dictionary) -> String: return "%s (nv %d)" % [c.get("name", "?"), int(c.get("level", 1))]),
			"stash": FileAccess.file_exists(dir + "/stash.json")})
	return out


## Devuelve el espacio de `root` a como estaba en la copia `backup_dir` (antes hace otra
## copia de lo que hay, para poder deshacer el deshacer). Vacío si fue bien; si no, el motivo.
static func restore(backup_dir: String, root: String, ladder_path := Ladder.BOARD_PATH, backups_dir := BACKUPS_DIR) -> String:
	if not DirAccess.dir_exists_absolute(backup_dir):
		return "Esa copia ya no existe."
	return String(unpack(pack(backup_dir + "/", backup_dir + "/ladder.json" if ladder_path != "" else ""), root, ladder_path, [], backups_dir)["error"])


static func _prune(backups_dir: String) -> void:
	var names := Array(DirAccess.get_directories_at(backups_dir))
	names.sort()
	while names.size() > BACKUPS_KEPT:
		_remove_dir("%s/%s" % [backups_dir, names.pop_front()])


static func _remove_dir(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_remove_dir(dir + "/" + sub)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(dir)


static func _copy(from: String, to: String) -> Error:
	return DirAccess.copy_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## Escritura segura: a un .tmp y luego se sustituye (nunca queda un archivo a medias).
static func _write_json(path: String, data: Dictionary) -> Error:
	var err := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if err != OK:
		return err
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(data))
	f.close()
	return DirAccess.rename_absolute(path + ".tmp", path)
