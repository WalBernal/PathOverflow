class_name OnlineLadder
extends RefCounted
## Clasificación en línea (T246): las marcas del banco de oleadas y de cada jefe de todas
## las cuentas, con el nombre público que elige cada una (tools/nube/clasificacion.sql).
## Solo cuentan las marcas hechas desde esta versión, y el servidor rechaza lo imposible.
## De cada cuenta se guarda la mejor marca por tabla y por clase; reenviarla no la empeora.

const WAVES := "waves"
const TOP := 20
const NAME_MIN := 2
const NAME_MAX := 20
## Nombres que no se aceptan como nombre público (trozos, en minúsculas).
const BLOCKED := ["admin", "moderador", "soporte", "puta", "puto", "mierda", "nazi", "hitler", "verga", "pendej"]

var cloud: CloudClient


func _init(p_cloud: CloudClient) -> void:
	cloud = p_cloud


func available() -> bool:
	return cloud != null and cloud.configured() and cloud.signed_in()


static func boss_board(boss_id: String) -> String:
	return "boss:" + boss_id


## "" si el nombre público vale; si no, el motivo para enseñarlo.
static func check_name(name: String) -> String:
	var clean := name.strip_edges()
	if clean.length() < NAME_MIN or clean.length() > NAME_MAX:
		return CloudClient.ERRORS["nombre"]
	if RegEx.create_from_string("^[\\p{L}\\p{N} _-]+$").search(clean) == null:
		return CloudClient.ERRORS["nombre"]
	var low := clean.to_lower()
	for word in BLOCKED:
		if low.contains(word):
			return "Ese nombre no. Busca otro que puedas decir en la daily."
	return ""


## El nombre público de esta cuenta ("" si aún no tiene). {ok, name}.
func public_name() -> Dictionary:
	var r: Dictionary = await cloud.api(HTTPClient.METHOD_GET, "/rest/v1/perfiles?select=nombre&user_id=eq.%s" % cloud.user_id().uri_encode())
	if not r["ok"]:
		return r
	var rows: Array = r["json"] if r["json"] is Array else []
	return {"ok": true, "name": String(rows[0].get("nombre", "")) if not rows.is_empty() and rows[0] is Dictionary else ""}


func set_public_name(name: String) -> Dictionary:
	var problem := check_name(name)
	if problem != "":
		return {"ok": false, "error": "nombre", "message": problem}
	var r: Dictionary = await cloud.api(HTTPClient.METHOD_POST, "/rest/v1/perfiles?on_conflict=user_id",
		{"nombre": name.strip_edges()}, ["Prefer: resolution=merge-duplicates,return=minimal"])
	return {"ok": true, "name": name.strip_edges()} if r["ok"] else r


## Las marcas de un personaje que se pueden enviar: [{board, class_id, personaje, nivel, waves, seconds}].
static func marks_of(character_data: Dictionary) -> Array:
	var flags: Dictionary = character_data.get("flags", {}) if character_data.get("flags") is Dictionary else {}
	var l: Dictionary = flags.get("ladder", {}) if flags.get("ladder") is Dictionary else {}
	var base := {"class_id": String(character_data.get("class_id", "")), "personaje": String(character_data.get("name", "?")).left(24),
		"nivel": clampi(int(character_data.get("level", 1)), 1, 100)}
	var out: Array = []
	if bool(l.get("online", false)) and int(l.get("best_wave", 0)) > 0:
		var m := base.duplicate()
		m.merge({"board": WAVES, "waves": int(l["best_wave"]), "seconds": float(l.get("best_time", 0.0))})
		out.append(m)
	var sendable: Dictionary = l.get("bosses_online", {}) if l.get("bosses_online") is Dictionary else {}
	var bosses: Dictionary = l.get("bosses", {}) if l.get("bosses") is Dictionary else {}
	for boss_id in bosses:
		if bool(sendable.get(boss_id, false)):
			var m := base.duplicate()
			m.merge({"board": boss_board(String(boss_id)), "waves": 0, "seconds": float(bosses[boss_id])})
			out.append(m)
	return out


## ¿`a` es mejor marca que `b` en su tabla?
static func better(a: Dictionary, b: Dictionary) -> bool:
	if String(a.get("board", "")) == WAVES:
		return int(a["waves"]) > int(b["waves"]) or (int(a["waves"]) == int(b["waves"]) and float(a["seconds"]) < float(b["seconds"]))
	return float(a["seconds"]) < float(b["seconds"])


## De todas las marcas de unos personajes, la mejor por tabla y clase (lo que guarda el servidor).
static func best_marks(characters: Array) -> Array:
	var best := {}
	for data in characters:
		for m in marks_of(data):
			var key := "%s|%s" % [m["board"], m["class_id"]]
			if not best.has(key) or better(m, best[key]):
				best[key] = m
	return best.values()


## Envía las marcas (el servidor se queda con la mejor de cada tabla y clase). {ok, sent, rejected}.
func submit(marks: Array) -> Dictionary:
	var sent := 0
	var rejected := 0
	for m in marks:
		var r: Dictionary = await cloud.api(HTTPClient.METHOD_POST, "/rest/v1/marcas?on_conflict=user_id,board,class_id", m,
			["Prefer: resolution=merge-duplicates,return=minimal"])
		if r["ok"]:
			sent += 1
		elif r["error"] == "marca":
			rejected += 1
		else:
			r["sent"] = sent
			return r
	return {"ok": true, "sent": sent, "rejected": rejected}


## Los mejores de una tabla (y de una clase, si se da): {ok, rows: [{nombre, personaje, class_id, nivel, waves, seconds, mio}]}.
func top(board: String, class_id := "", limit := TOP) -> Dictionary:
	var path := "/rest/v1/clasificacion?select=nombre,personaje,class_id,nivel,waves,seconds,mio&board=eq.%s" % board.uri_encode()
	if class_id != "":
		path += "&class_id=eq.%s" % class_id.uri_encode()
	path += "&order=%s&limit=%d" % ["waves.desc,seconds.asc" if board == WAVES else "seconds.asc", limit]
	var r: Dictionary = await cloud.api(HTTPClient.METHOD_GET, path)
	if not r["ok"]:
		return r
	return {"ok": true, "rows": r["json"] if r["json"] is Array else []}


## Puesto de una marca en su tabla (1 = la mejor). {ok, rank}.
func rank(mark: Dictionary, class_id := "") -> Dictionary:
	var r: Dictionary = await cloud.api(HTTPClient.METHOD_POST, "/rest/v1/rpc/puesto",
		{"p_board": String(mark["board"]), "p_class": class_id, "p_waves": int(mark.get("waves", 0)), "p_seconds": float(mark["seconds"])})
	if not r["ok"]:
		return r
	return {"ok": true, "rank": int(r["json"]) if r["json"] != null else 0}


## «12 oleadas en 3:05» o «1:42» (jefes).
static func mark_text(row: Dictionary, board: String) -> String:
	if board == WAVES:
		return "%d oleadas en %s" % [int(row.get("waves", 0)), Ladder.format_time(float(row.get("seconds", 0.0)))]
	return Ladder.format_time(float(row.get("seconds", 0.0)))
