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
## Alguien quiere ser mi amigo: {id, name}. Una vez por solicitud.
signal requested(request: Dictionary)

const CODE_LENGTH := 8
const CODE_LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
## Segundos entre latidos.
const BEAT := 30.0
const RESULTS := {
	"enviada": "Solicitud enviada. Seréis amigos cuando la acepte.",
	"ok": "Ya sois amigos: os veis en la lista.",
	"ya": "Ya erais amigos. La base de datos lo confirma.",
	"tu": "Ese eres tú. Hacerse amigo de uno mismo está bien, pero no cuenta.",
	"pendiente": "Ya le mandaste una solicitud. Falta que la acepte.",
	"muchas": "Tienes demasiadas solicitudes sin contestar (30). Retira alguna antes de mandar más.",
	"lleno": "No caben más amigos (100). Alguno de los dos tendrá que hacer limpieza.",
	"no_existe": "No encuentro a nadie con ese código ni con ese nombre de personaje. Revísalo: el código son 8 letras y números, como K7QM-2XRT.",
	"varios": "Hay más de una cuenta con ese nombre de personaje. Pídele su código de amigo.",
	"rechazada": "Solicitud rechazada. No se le avisa.",
	"sin_activar": "Los amigos todavía no están activados en la nube de esta versión.",
}
## Lo que cuenta como que la petición salió bien.
const SENT := ["enviada", "ok"]

var cloud: CloudClient
## Qué estoy haciendo: func() -> {name, text, room}. `room` es el código de mi partida por
## internet ("" si no hay): con él mis amigos pueden unirse con un toque.
var status := Callable()
var version := ""
var friends: Array = []       # [{id, name, online, text, room, version}]
var blocked: Array = []       # [{id, name}]
var invitations: Array = []   # [{id, name, room}]
var requests: Array = []      # solicitudes de amistad que me han mandado: [{id, name}]
var sent: Array = []          # las que he mandado yo y siguen sin contestar: [{id, name}]
var code := ""
## "" o por qué no se pudo traer la lista (para enseñarlo).
var problem := ""
var loaded := false
## Para las capturas y las pruebas de dos juegos: sin latidos.
static var suspended := false

var _seen := {}       # "id|sala" de las invitaciones ya avisadas
var _seen_requests := {}   # id de las solicitudes de amistad ya avisadas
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
	requests = []
	sent = []
	code = ""
	problem = ""
	loaded = false
	_seen.clear()
	_seen_requests.clear()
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
	var person := func(d: Dictionary) -> Dictionary: return {"id": String(d.get("id", "")), "name": String(d.get("nombre", "?"))}
	requests = _rows(json.get("solicitudes"), person)
	sent = _rows(json.get("enviadas"), person)
	var asking := {}
	for req in requests:
		asking[req["id"]] = true
		if not _seen_requests.has(req["id"]):
			requested.emit(req)
	_seen_requests = asking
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


## Manda una solicitud de amistad a quien tiene ese código de amigo o, si no es un
## código, a quien juega con ese nombre de personaje. {ok, result, message} (el mensaje
## se enseña tal cual). Seréis amigos cuando la acepte.
func add(text: String) -> Dictionary:
	var clean := normalize_code(text)
	var result := "no_existe"
	if looks_like_code(text):
		var r: Dictionary = await _call("amigo_agregar", {"p_codigo": clean})
		if not r["ok"]:
			return r
		result = String(r["json"]) if r["json"] != null else ""
	if result == "no_existe" and valid_name(text):
		var r: Dictionary = await _call("amigo_agregar_nombre", {"p_nombre": text.strip_edges()})
		if not r["ok"]:
			return r
		result = String(r["json"]) if r["json"] != null else ""
	if not result in SENT:
		return {"ok": false, "error": result, "message": String(RESULTS.get(result, CloudClient.ERRORS["servidor"]))}
	await beat()
	return {"ok": true, "result": result, "message": RESULTS[result]}


## Acepta o rechaza la solicitud de amistad de esa cuenta. {ok, message}.
func answer(id: String, accept: bool) -> Dictionary:
	var r: Dictionary = await _call("amigo_responder", {"p_id": id, "p_aceptar": accept})
	if not r["ok"]:
		return r
	var result := String(r["json"]) if r["json"] != null else ""
	await beat()
	if not result in ["ok", "rechazada"]:
		return {"ok": false, "error": result, "message": String(RESULTS.get(result, CloudClient.ERRORS["servidor"]))}
	return {"ok": true, "result": result, "message": RESULTS[result]}


## Quita a un amigo (o retira la solicitud que le mandé).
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


## ¿Lo escrito puede ser un código de amigo? (8 letras y cifras de las que valen, con o
## sin guion o espacios en medio, y nada más.)
static func looks_like_code(text: String) -> bool:
	var bare := text.strip_edges().to_upper().replace("-", "").replace(" ", "")
	return valid_code(bare)


## ¿Lo escrito puede ser un nombre de personaje? (De 2 a 24 caracteres.)
static func valid_name(text: String) -> bool:
	var clean := text.strip_edges()
	return clean.length() >= 2 and clean.length() <= 24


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


## «AMIGOS», «AMIGOS · 2 conectados», «AMIGOS · 1 solicitud» (las solicitudes mandan).
static func button_text(online: int, asking := 0) -> String:
	if asking > 0:
		return "AMIGOS · %d solicitud%s" % [asking, "" if asking == 1 else "es"]
	if online <= 0:
		return "AMIGOS"
	return "AMIGOS · %d conectado%s" % [online, "" if online == 1 else "s"]


## Lo que se copia para dárselo a alguien.
static func share_text(clean: String) -> String:
	return "Path Overflow: añádeme con mi código de amigo %s (Jugar con alguien → Amigos)." % format_code(clean)
