class_name CloudSync
extends RefCounted
## Subir y traer la partida a mano (T240): compara pieza a pieza lo que hay en este
## dispositivo (SavePackage) con lo que hay en la nube (CloudClient) y mueve lo que
## cambia. Nunca borra: lo que solo está en un lado se queda donde está. Al traer,
## SavePackage valida todo antes de tocar nada y deja copia de lo pisado, así que se
## puede deshacer.
##
## La sincronización automática (T243) usará la misma comparación.

## Estados de una pieza al comparar los dos lados.
const SAME := "same"                 # iguales
const LOCAL_NEWER := "local_newer"   # la de aquí es posterior
const CLOUD_NEWER := "cloud_newer"   # la de la nube es posterior
const CONFLICT := "conflict"         # cambiaron las dos por separado
const ONLY_LOCAL := "only_local"     # solo está aquí
const ONLY_CLOUD := "only_cloud"     # solo está en la nube

var cloud: CloudClient
## El espacio de guardado («user://» o «user://espacio_2/») y la clasificación.
var root := "user://"
var ladder_path := Ladder.BOARD_PATH
var backups_dir := SavePackage.BACKUPS_DIR
## La copia que dejó el último «traer» (para deshacerlo en esta sesión).
var last_backup := ""


func _init(p_cloud: CloudClient, p_root := "user://", p_ladder_path := Ladder.BOARD_PATH) -> void:
	cloud = p_cloud
	root = p_root
	ladder_path = p_ladder_path


## Las piezas de este dispositivo (con sus datos).
func local_pieces() -> Array:
	return SavePackage.pack(root, ladder_path)["pieces"]


## Cómo queda una pieza de aquí frente a la de la nube (cualquiera puede faltar: {}).
static func state_of(local: Dictionary, remote: Dictionary) -> String:
	if remote.is_empty():
		return ONLY_LOCAL
	if local.is_empty():
		return ONLY_CLOUD
	if String(local.get("hash", "")) == String(remote.get("hash", "x")):
		return SAME
	match SaveMeta.compare(local.get("sync", {}), remote.get("sync", {})):
		"newer":
			return LOCAL_NEWER
		"older":
			return CLOUD_NEWER
	return CONFLICT


## Las dos columnas: una fila por pieza, [{kind, id, local, cloud, state}], primero los
## personajes (el último jugado arriba), luego el alijo y la clasificación.
static func rows(local: Array, remote: Array) -> Array:
	var by_key := {}
	var order: Array = []
	for side in [["local", local], ["cloud", remote]]:
		for p in side[1]:
			var key := "%s/%s" % [p.get("kind", ""), p.get("id", "")]
			if not by_key.has(key):
				by_key[key] = {"kind": String(p.get("kind", "")), "id": String(p.get("id", "")), "local": {}, "cloud": {}}
				order.append(key)
			by_key[key][side[0]] = p
	var out: Array = []
	for key in order:
		var row: Dictionary = by_key[key]
		row["state"] = state_of(row["local"], row["cloud"])
		out.append(row)
	var rank := {"character": 0, "stash": 1, "ladder": 2}
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra := int(rank.get(a["kind"], 9))
		var rb := int(rank.get(b["kind"], 9))
		if ra != rb:
			return ra < rb
		return _last_played(a) > _last_played(b))
	return out


static func _last_played(row: Dictionary) -> int:
	var best := 0
	for side in ["local", "cloud"]:
		best = maxi(best, int(((row[side] as Dictionary).get("summary", {}) as Dictionary).get("last_played", 0)))
	return best


## Compara ahora: {ok, rows} (o el error de la nube).
func compare() -> Dictionary:
	var listed: Dictionary = await cloud.list_pieces()
	if not listed["ok"]:
		return listed
	return {"ok": true, "rows": rows(local_pieces(), listed["pieces"])}


## Las filas que «Guardar en la nube» va a subir, y de ellas las que pisan algo más nuevo.
static func to_upload(all_rows: Array) -> Array:
	return all_rows.filter(func(r: Dictionary) -> bool: return not (r["local"] as Dictionary).is_empty() and r["state"] != SAME)


## Las filas que «Traer de la nube» va a bajar.
static func to_download(all_rows: Array) -> Array:
	return all_rows.filter(func(r: Dictionary) -> bool: return not (r["cloud"] as Dictionary).is_empty() and r["state"] != SAME)


## De unas filas, las que pisarían una pieza más nueva (o cambiada por su cuenta) en el
## destino: `direction` = "up" (se pisa la nube) o "down" (se pisa este dispositivo).
static func overwrites(some_rows: Array, direction: String) -> Array:
	var risky := [CLOUD_NEWER, CONFLICT] if direction == "up" else [LOCAL_NEWER, CONFLICT]
	return some_rows.filter(func(r: Dictionary) -> bool: return r["state"] in risky)


## Sube las filas dadas (las de to_upload). {ok, done, total, error?, message?}.
## `progress`: func(done, total), opcional.
func upload(some_rows: Array, progress := Callable()) -> Dictionary:
	var done := 0
	for row in some_rows:
		var r: Dictionary = await cloud.upload_piece(row["local"])
		if not r["ok"]:
			r["done"] = done
			r["total"] = some_rows.size()
			return r
		done += 1
		if progress.is_valid():
			progress.call(done, some_rows.size())
	return {"ok": true, "done": done, "total": some_rows.size()}


## Trae las filas dadas (las de to_download). Primero baja todo y lo comprueba; solo si
## todo llegó bien se escribe, con copia de lo que había. {ok, done, total, backup, ...}.
func download(some_rows: Array, progress := Callable()) -> Dictionary:
	var pieces: Array = []
	for row in some_rows:
		var r: Dictionary = await cloud.download_piece(String(row["kind"]), String(row["id"]))
		if not r["ok"]:
			r["done"] = 0
			r["total"] = some_rows.size()
			return r
		pieces.append(r["piece"])
		if progress.is_valid():
			progress.call(pieces.size(), some_rows.size())
	if pieces.is_empty():
		return {"ok": true, "done": 0, "total": 0, "backup": ""}
	var result: Dictionary = SavePackage.unpack({"format": SavePackage.FORMAT, "game_version": GameVersion.full(), "pieces": pieces},
		root, ladder_path, [], backups_dir)
	if String(result["error"]) != "":
		return {"ok": false, "error": "paquete", "message": String(result["error"]), "done": (result["written"] as Array).size(),
			"total": some_rows.size(), "backup": String(result["backup"])}
	last_backup = String(result["backup"])
	return {"ok": true, "done": pieces.size(), "total": some_rows.size(), "backup": last_backup}


func can_undo() -> bool:
	return last_backup != "" and DirAccess.dir_exists_absolute(last_backup)


## Deja este dispositivo como estaba antes del último «traer». "" si fue bien.
func undo() -> String:
	if not can_undo():
		return "No hay nada que deshacer."
	var problem := SavePackage.restore(last_backup, root, ladder_path, backups_dir)
	if problem == "":
		last_backup = ""
	return problem


# --- Textos para enseñar una pieza ---

## Título y dos líneas de una pieza: ["Nubia", "Nivel 12 · Técnico de Soporte", "El Sandbox · 2 h 05 min"].
## `names` = {"classes": {id: nombre}, "zones": {id: nombre}} (lo que falte sale con su id).
static func describe(piece: Dictionary, names: Dictionary = {}) -> Array:
	var s: Dictionary = piece.get("summary", {}) if piece.get("summary") is Dictionary else {}
	match String(piece.get("kind", "")):
		"character":
			var class_id := String(s.get("class_id", ""))
			var zone := String(s.get("zone", ""))
			var where := String((names.get("zones", {}) as Dictionary).get(zone, zone))
			var played := UiStyle.play_time(float(s.get("play_time", 0.0)))
			return [String(s.get("name", "?")),
				"Nivel %d · %s" % [int(s.get("level", 1)), String((names.get("classes", {}) as Dictionary).get(class_id, class_id))],
				played if where == "" else "%s · %s" % [where, played]]
		"stash":
			var n := int(s.get("items", 0))
			return ["Alijo", "%d objeto%s" % [n, "" if n == 1 else "s"], ""]
		"ladder":
			return ["Récords", "%d marca%s de oleadas · %d jefe%s" % [int(s.get("waves", 0)), "" if int(s.get("waves", 0)) == 1 else "s",
				int(s.get("bosses", 0)), "" if int(s.get("bosses", 0)) == 1 else "s"], ""]
	return ["?", "", ""]


## «hace 3 días · PC de casa» (cuándo y dónde se guardó).
static func saved_line(piece: Dictionary) -> String:
	var sync: Dictionary = piece.get("sync", {}) if piece.get("sync") is Dictionary else {}
	var when := int(sync.get("updated_at", 0))
	var device := String(sync.get("device_name", ""))
	if when <= 0:
		return "Guardado antes de tener cuenta"
	return UiStyle.relative_time(when) if device == "" else "%s · %s" % [UiStyle.relative_time(when), device]


## Lo que se dice de cada estado, en una fila: [texto, lado más nuevo ("local", "cloud" o "")].
static func state_text(state: String) -> Array:
	match state:
		SAME:
			return ["Iguales ✓", ""]
		LOCAL_NEWER:
			return ["Más nueva aquí", "local"]
		CLOUD_NEWER:
			return ["Más nueva en la nube", "cloud"]
		CONFLICT:
			return ["Cambiaron las dos", ""]
		ONLY_LOCAL:
			return ["Solo aquí", "local"]
		ONLY_CLOUD:
			return ["Solo en la nube", "cloud"]
	return ["", ""]
