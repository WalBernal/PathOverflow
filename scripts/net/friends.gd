class_name Friends
extends RefCounted
## Amigos (T264): la lista de amigos de la cuenta, qué está haciendo cada uno y las
## invitaciones a su partida (tools/nube/amigos.sql). Todo pasa por funciones del
## servicio de cuentas que solo enseñan a cada cuenta lo de sus amigos: nadie que no lo
## sea ve si estás conectado.
##
## Un «latido» cada medio minuto (`tick`, desde un temporizador de GameData) apunta qué
## estoy haciendo y trae lo de mis amigos. Sin cuenta, o con la nube sin configurar, no
## hace nada.
##
##   var amigos := Friends.new(nube)
##   amigos.status = func() -> Dictionary: return {name, text, room}
##   await amigos.beat()          # amigos.friends, .blocked, .invitations

## Cambió la lista (o falló el latido: `problem`).
signal changed
## Un amigo me invita a su partida: {id, name, room}. Una vez por invitación.
signal invited(invitation: Dictionary)

const CODE_LENGTH := 8
const CODE_LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
## Segundos entre latidos.
const BEAT := 30.0
const RESULTS := {
	"ok": "Añadido. Ya os veis en la lista.",
	"ya": "Ya erais amigos. La base de datos lo confirma.",
	"tu": "Ese es tu propio código. Hacerse amigo de uno mismo está bien, pero no cuenta.",
	"lleno": "No caben más amigos (100). Alguno de los dos tendrá que hacer limpieza.",
	"no_existe": "No hay nadie con ese código. Revísalo: son 8 letras y números, como K7QM-2XRT.",
	"sin_activar": "Los amigos todavía no están activados en la nube de esta versión.",
}

var cloud: CloudClient
## Qué estoy haciendo: func() -> {name, text, room}. `room` es el código de mi partida por
## internet ("" si no hay): con él mis amigos pueden unirse con un toque.
var status := Callable()
var version := ""
var friends: Array = []       # [{id, name, online, text, room, version}]
var blocked: Array = []       # [{id, name}]
var invitations: Array = []   # [{id, name, room}]
var code := ""
## "" o por qué no se pudo traer la lista (para enseñarlo).
var problem := ""
var loaded := false
## Para las capturas y las pruebas de dos juegos: sin latidos.
static var suspended := false

var _seen := {}       # "id|sala" de las invitaciones ya avisadas
var _busy := false
var _was_signed := false


func _init(p_cloud: CloudClient = null, p_version := "") -> void:
	cloud = p_cloud
	version = p_version
	if cloud != null:
		cloud.session_changed.connect(_on_session_changed)
		_was_signed = cloud.signed_in()


func available() -> bool:
	return cloud != null and cloud.configured() and cloud.signed_in()


func _on_session_changed() -> void:
	if cloud.signed_in() == _was_signed:
		return   # solo se renovó la sesión
	_was_signed = cloud.signed_in()
	# Otra cuenta (o ninguna): lo de la anterior no se queda a la vista.
	friends = []
	blocked = []
	invitations = []
	code = ""
	problem = ""
	loaded = false
	_seen.clear()
	changed.emit()


## El latido periódico (desde un temporizador).
func tick() -> void:
	if not suspended and not AutoSync.suspended and available() and not _busy:
		await beat()


## Apunta qué estoy haciendo y trae lo de mis amigos. {ok} o el error.
func beat(online := true) -> Dictionary:
	if not available():
		return CloudClient.fail("sin_sesion")
	_busy = true
	var mine: Dictionary = status.call() if status.is_valid() else {}
	var r: Dictionary = await cloud.api(HTTPClient.METHOD_POST, "/rest/v1/rpc/amigos_latido", {
		"p_nombre": String(mine.get("name", "")).left(24), "p_estado": String(mine.get("text", "")).left(80),
		"p_sala": String(mine.get("room", "")), "p_version": version, "p_conectado": online})
	_busy = false
	if not r["ok"]:
		problem = _message(r)
		changed.emit()
		return r
	problem = ""
	loaded = true
	var json: Dictionary = r["json"] if r["json"] is Dictionary else {}
	friends = _rows(json.get("amigos"), func(d: Dictionary) -> Dictionary:
		return {"id": String(d.get("id", "")), "name": String(d.get("nombre", "?")), "online": bool(d.get("conectado", false)),
			"text": String(d.get("estado", "")), "room": String(d.get("sala", "")), "version": String(d.get("version", ""))})
	blocked = _rows(json.get("bloqueados"), func(d: Dictionary) -> Dictionary:
		return {"id": String(d.get("id", "")), "name": String(d.get("nombre", "?"))})
	invitations = _rows(json.get("invitaciones"), func(d: Dictionary) -> Dictionary:
		return {"id": String(d.get("id", "")), "name": String(d.get("nombre", "?")), "room": String(d.get("sala", ""))})
	var current := {}
	for inv in invitations:
		var key := "%s|%s" % [inv["id"], inv["room"]]
		current[key] = true
		if not _seen.has(key):
			invited.emit(inv)
	_seen = current
	changed.emit()
	return {"ok": true}


## Mi código de amigo (con `renew`, uno nuevo: el anterior deja de valer). {ok, code}.
func my_code(renew := false) -> Dictionary:
	if code != "" and not renew:
		return {"ok": true, "code": code}
	var r: Dictionary = await _call("amigo_codigo", {"p_nuevo": renew})
	if not r["ok"]:
		return r
	code = normalize_code(String(r["json"]) if r["json"] != null else "")
	return {"ok": true, "code": code}


## Añade a quien tiene ese código. {ok, message} (el mensaje se enseña tal cual).
func add(friend_code: String) -> Dictionary:
	var clean := normalize_code(friend_code)
	if not valid_code(clean):
		return {"ok": false, "error": "no_existe", "message": RESULTS["no_existe"]}
	var r: Dictionary = await _call("amigo_agregar", {"p_codigo": clean})
	if not r["ok"]:
		return r
	var result := String(r["json"]) if r["json"] != null else ""
	if result != "ok":
		return {"ok": false, "error": result, "message": String(RESULTS.get(result, CloudClient.ERRORS["servidor"]))}
	await beat()
	return {"ok": true, "message": RESULTS["ok"]}


func remove(id: String) -> Dictionary:
	return await _change("amigo_quitar", {"p_id": id})


## Bloquea (deja de ser amigo y no puede volver a añadirme) o desbloquea.
func block(id: String, on := true) -> Dictionary:
	return await _change("amigo_bloquear", {"p_id": id, "p_bloquear": on})


## Invita a un amigo a la partida con ese código de sala.
func invite(id: String, room: String) -> Dictionary:
	var r: Dictionary = await _call("amigo_invitar", {"p_id": id, "p_sala": room})
	if r["ok"] and r["json"] != true:
		return {"ok": false, "error": "no_existe", "message": "Ya no es tu amigo."}
	return {"ok": true} if r["ok"] else r


func friend(id: String) -> Dictionary:
	for f in friends:
		if f["id"] == id:
			return f
	return {}


func online_count() -> int:
	return friends.filter(func(f: Dictionary) -> bool: return f["online"]).size()


func _change(function: String, args: Dictionary) -> Dictionary:
	var r: Dictionary = await _call(function, args)
	if not r["ok"]:
		return r
	await beat()
	return {"ok": true}


func _call(function: String, args: Dictionary) -> Dictionary:
	if not available():
		return CloudClient.fail("sin_sesion")
	var r: Dictionary = await cloud.api(HTTPClient.METHOD_POST, "/rest/v1/rpc/" + function, args)
	if not r["ok"]:
		r["message"] = _message(r)
	return r


## El servicio sin las funciones de amigos (amigos.sql sin ejecutar) responde un error
## genérico: se dice claro en vez de «error del servidor».
static func _message(r: Dictionary) -> String:
	return RESULTS["sin_activar"] if String(r.get("error", "")) in ["servidor", "no_existe"] else String(r.get("message", CloudClient.ERRORS["servidor"]))


static func _rows(list: Variant, convert: Callable) -> Array:
	var out: Array = []
	for d in (list as Array if list is Array else []):
		if d is Dictionary and String(d.get("id", "")) != "":
			out.append(convert.call(d))
	return out


# --- Códigos y textos ---

## «k7qm 2xrt», «K7QM-2XRT»… → «K7QM2XRT».
static func normalize_code(text: String) -> String:
	var out := ""
	for ch in text.to_upper():
		if CODE_LETTERS.contains(ch):
			out += ch
	return out


static func valid_code(clean: String) -> bool:
	return clean.length() == CODE_LENGTH and normalize_code(clean) == clean


## Como se enseña y se dicta: «K7QM-2XRT».
static func format_code(clean: String) -> String:
	return clean if clean.length() != CODE_LENGTH else clean.left(4) + "-" + clean.substr(4)


## Lo que ven mis amigos: «Incidente, oleada 12», «Sótano de Legacy»…
static func activity(zone_name: String, wave := 0, waiting := false) -> String:
	if waiting:
		return "Incidente, sala de espera"
	if wave > 0:
		return "Incidente, oleada %d" % wave
	return zone_name if zone_name != "" else "En la lista de personajes"


## «Lain · Incidente, oleada 12» o «Lain · desconectado».
static func friend_line(f: Dictionary) -> String:
	if not bool(f.get("online", false)):
		return "desconectado"
	var text := String(f.get("text", ""))
	return text if text != "" else "conectado"


## ¿Puedo unirme a su partida con un toque? (Tiene una abierta por internet y vamos en
## la misma versión.)
static func can_join(f: Dictionary, my_version: String) -> bool:
	return bool(f.get("online", false)) and String(f.get("room", "")) != "" and String(f.get("version", "")) == my_version


## «2 amigos conectados», «1 amigo conectado», «Amigos».
static func button_text(online: int) -> String:
	if online <= 0:
		return "AMIGOS"
	return "AMIGOS · %d conectado%s" % [online, "" if online == 1 else "s"]


## Lo que se copia para dárselo a alguien.
static func share_text(clean: String) -> String:
	return "Path Overflow: añádeme con mi código de amigo %s (Jugar con alguien → Amigos)." % format_code(clean)
