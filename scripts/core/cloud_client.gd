class_name CloudClient
extends RefCounted
## Cliente de la nube (T238): cuenta con correo y contraseña en Supabase (decidido en
## T236), sesión que se mantiene sola y subir, listar, bajar y borrar las piezas de la
## partida (SavePackage.piece; tabla `piezas` de tools/nube/esquema.sql).
##
## Nada bloquea el juego: cada llamada es una corrutina con tiempo límite. Todas devuelven
## un diccionario con `ok` y, si falló, `error` (un nombre de ERRORS) y `message` (el texto
## para enseñar tal cual). La contraseña nunca se guarda: solo la sesión, cifrada con una
## clave de este dispositivo, en user://sesion.dat.
##
##   var nube := CloudClient.new(self)          # un nodo del árbol, para las peticiones
##   var r := await nube.sign_in(correo, clave)
##   if r.ok: var piezas := await nube.list_pieces()
##
## En las pruebas, `transport` se cambia por el servidor de mentira (tests/fake_cloud.gd).

signal session_changed

const CONFIG_PATH := "res://nube.cfg"
const SESSION_PATH := "user://sesion.dat"
const TIMEOUT := 15.0
## Segundos antes de caducar en los que la sesión ya se renueva.
const REFRESH_MARGIN := 90
const TABLE := "/rest/v1/piezas"
const PASSWORD_MIN := 8
## Lo que se pide de una pieza para enseñarla sin bajarla.
const LIST_FIELDS := "kind,id,version,revision,updated_at,device_id,device_name,summary,hash"

## Cada fallo con su nombre y su texto (con el humor de siempre).
const ERRORS := {
	"config": "La nube no está configurada en esta versión del juego.",
	"sin_red": "Sin conexión. La nube sigue ahí; tu wifi, no.",
	"tiempo": "La nube tardó demasiado en responder. Inténtalo otra vez.",
	"correo": "Eso no parece un correo.",
	"clave_corta": "La contraseña necesita al menos %d caracteres." % PASSWORD_MIN,
	"clave_debil": "Esa contraseña es demasiado fácil. Hasta para un becario.",
	"credenciales": "401: no eres tú, o sí pero escribiste mal. Revisa el correo y la contraseña.",
	"correo_registrado": "Ya hay una cuenta con ese correo. Prueba a entrar.",
	"correo_sin_confirmar": "Falta confirmar el correo: abre el enlace que te llegó y vuelve a entrar.",
	"sesion": "La sesión caducó. Vuelve a entrar.",
	"sin_sesion": "Primero hay que entrar con tu cuenta.",
	"cuota": "429: demasiadas peticiones. Respira y prueba en un minuto.",
	"demasiado": "Esa partida no cabe en la nube (demasiado grande o demasiadas piezas).",
	"no_existe": "Eso ya no está en la nube.",
	"nombre": "Ese nombre no vale: de 2 a 20 letras, números, espacios, «_» o «-».",
	"nombre_usado": "Ese nombre ya lo tiene otra cuenta. Sé original, como tus commits.",
	"marca": "El servidor no se cree esa marca. Y el servidor nunca miente.",
	"servidor": "La nube devolvió un error. No eres tú, es producción.",
}

## Cómo se envía una petición: func(method, url, headers, body) -> {result, code, text}.
## `result` es un HTTPRequest.RESULT_*. Por defecto, una petición de verdad.
var transport: Callable
## La hora (segundos Unix); en las pruebas se cambia para hacer caducar la sesión.
var clock: Callable = func() -> int: return int(Time.get_unix_time_from_system())
var session_path := SESSION_PATH

var _url := ""
var _key := ""
var _host: Node
var _session: Dictionary = {}


## `host`: un nodo del árbol donde colgar las peticiones (no hace falta con otro transporte).
func _init(host: Node = null, url := "", key := "") -> void:
	_host = host
	transport = _http
	if url != "":
		_url = url.trim_suffix("/")
		_key = key
	else:
		var cfg := ConfigFile.new()
		if cfg.load(CONFIG_PATH) == OK:
			_url = String(cfg.get_value("nube", "url", "")).trim_suffix("/")
			_key = String(cfg.get_value("nube", "clave_publica", ""))


## ¿Hay dirección y clave pública? (Sin ellas el juego funciona igual, sin nube.)
func configured() -> bool:
	return _url.begins_with("https://") and _key != "" and not _key.begins_with("PEGA") and not is_secret_key(_key)


## Una clave secreta no debe ir nunca dentro del juego: con ella no se arranca.
static func is_secret_key(key: String) -> bool:
	return key.begins_with("sb_secret_") or key.contains("service_role")


# --- Cuenta ---

func signed_in() -> bool:
	return String(_session.get("refresh_token", "")) != ""


func email() -> String:
	return String(_session.get("email", ""))


func user_id() -> String:
	return String(_session.get("user_id", ""))


## "" si el correo y la contraseña se pueden enviar; si no, el nombre del error.
static func check_credentials(mail: String, password: String) -> String:
	var m := mail.strip_edges()
	var at := m.find("@")
	if at < 1 or m.find(".", at) < at + 2 or m.ends_with(".") or m.contains(" "):
		return "correo"
	if password.length() < PASSWORD_MIN:
		return "clave_corta"
	return ""


func sign_up(mail: String, password: String) -> Dictionary:
	var problem := check_credentials(mail, password)
	if problem != "":
		return fail(problem)
	var r: Dictionary = await _send(HTTPClient.METHOD_POST, "/auth/v1/signup", {"email": mail.strip_edges(), "password": password}, false)
	if not r["ok"]:
		return r
	if not _take_session(r["json"]):
		return fail("correo_sin_confirmar")   # cuenta creada, pero el servicio pide confirmar
	return {"ok": true}


func sign_in(mail: String, password: String) -> Dictionary:
	if mail.strip_edges() == "" or password == "":
		return fail("credenciales")
	var r: Dictionary = await _send(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=password",
		{"email": mail.strip_edges(), "password": password}, false)
	if not r["ok"]:
		return r
	return {"ok": true} if _take_session(r["json"]) else fail("servidor")


## Cierra la sesión aquí y avisa al servicio (si no hay red, se cierra igual).
func sign_out() -> Dictionary:
	if signed_in():
		await _send(HTTPClient.METHOD_POST, "/auth/v1/logout?scope=local", {}, true, [], false)
	_set_session({})
	return {"ok": true}


## Borra la cuenta y todo lo que tiene en la nube (T241; la función `borrar_mi_cuenta`
## de tools/nube/esquema.sql). Lo guardado en este dispositivo no se toca. Si sale
## bien, la sesión se cierra aquí.
func delete_account() -> Dictionary:
	if not signed_in():
		return fail("sin_sesion")
	var r: Dictionary = await _send(HTTPClient.METHOD_POST, "/rest/v1/rpc/borrar_mi_cuenta", {}, true)
	if not r["ok"]:
		return r
	_set_session({})
	return {"ok": true}


## Manda el correo de «olvidé mi contraseña».
func recover(mail: String) -> Dictionary:
	if check_credentials(mail, "x".repeat(PASSWORD_MIN)) != "":
		return fail("correo")
	return _strip(await _send(HTTPClient.METHOD_POST, "/auth/v1/recover", {"email": mail.strip_edges()}, false))


## Un token de sesión vigente para presentarse ante otro servicio (el repetidor de las
## partidas por internet, T263). "" si no hay sesión. Si le queda poco, se renueva antes.
func fresh_token() -> String:
	if not signed_in():
		return ""
	if int(_session.get("expires_at", 0)) - int(clock.call()) < 120:
		await refresh()
	return String(_session.get("access_token", ""))


## Renueva la sesión con el refresh token. Si el servicio la rechaza, se cierra.
func refresh() -> Dictionary:
	if not signed_in():
		return fail("sin_sesion")
	var r: Dictionary = await _send(HTTPClient.METHOD_POST, "/auth/v1/token?grant_type=refresh_token",
		{"refresh_token": _session["refresh_token"]}, false)
	if not r["ok"]:
		if r["error"] in ["credenciales", "sesion"]:
			_set_session({})
			return fail("sesion")
		return r   # sin red, tiempo...: la sesión se conserva para otro intento
	return {"ok": true} if _take_session(r["json"]) else fail("servidor")


## Una petición con la sesión abierta a cualquier tabla o función del proyecto (la usa la
## clasificación en línea). {ok, json} o el error con su mensaje.
func api(method: int, path: String, body: Variant = null, extra: Array = []) -> Dictionary:
	return await _send(method, path, body, true, extra)


# --- Piezas de la partida ---

## Lo que hay en la nube, sin los datos: [{kind, id, version, sync, summary, hash}].
func list_pieces() -> Dictionary:
	var r: Dictionary = await _send(HTTPClient.METHOD_GET, TABLE + "?select=" + LIST_FIELDS + "&order=kind,id", null, true)
	if not r["ok"]:
		return r
	var out: Array = []
	for row in (r["json"] as Array if r["json"] is Array else []):
		if row is Dictionary:
			out.append(_piece_from_row(row))
	return {"ok": true, "pieces": out}


## Sube una pieza (SavePackage.piece); si ya estaba, la sustituye.
func upload_piece(piece: Dictionary) -> Dictionary:
	var sync: Dictionary = SaveMeta.sanitize(piece.get("sync", {}))
	var row := {
		"kind": String(piece.get("kind", "")),
		"id": String(piece.get("id", "")),
		"version": int(piece.get("version", 1)),
		"revision": SaveMeta.revision(sync),
		"updated_at": int(sync.get("updated_at", 0)),
		"device_id": String(sync.get("device_id", "")),
		"device_name": String(sync.get("device_name", "")),
		"summary": piece.get("summary", {}),
		"hash": String(piece.get("hash", "")),
		"data": piece.get("data", {}),
	}
	return _strip(await _send(HTTPClient.METHOD_POST, TABLE + "?on_conflict=user_id,kind,id", row, true,
		["Prefer: resolution=merge-duplicates,return=minimal"]))


## Baja una pieza entera. {ok, piece} con la forma de SavePackage.piece.
func download_piece(kind: String, id: String) -> Dictionary:
	var r: Dictionary = await _send(HTTPClient.METHOD_GET,
		"%s?select=%s,data&kind=eq.%s&id=eq.%s" % [TABLE, LIST_FIELDS, kind.uri_encode(), id.uri_encode()], null, true)
	if not r["ok"]:
		return r
	if not (r["json"] is Array) or (r["json"] as Array).is_empty() or not (r["json"][0] is Dictionary):
		return fail("no_existe")
	var piece := _piece_from_row(r["json"][0])
	piece["data"] = r["json"][0].get("data", {})
	return {"ok": true, "piece": piece}


func delete_piece(kind: String, id: String) -> Dictionary:
	return _strip(await _send(HTTPClient.METHOD_DELETE, "%s?kind=eq.%s&id=eq.%s" % [TABLE, kind.uri_encode(), id.uri_encode()], null, true))


static func _piece_from_row(row: Dictionary) -> Dictionary:
	return {
		"kind": String(row.get("kind", "")),
		"id": String(row.get("id", "")),
		"version": int(row.get("version", 1)),
		"sync": {
			"revision": int(row.get("revision", 0)),
			"updated_at": int(row.get("updated_at", 0)),
			"device_id": String(row.get("device_id", "")),
			"device_name": String(row.get("device_name", "")),
		},
		"summary": row.get("summary", {}) if row.get("summary") is Dictionary else {},
		"hash": String(row.get("hash", "")),
	}


# --- Sesión guardada ---

## Capturas y herramientas: como si en este equipo no hubiera ninguna sesión guardada
## (para que no salga el correo de quien las corre ni se toque su cuenta).
static var ignore_saved_session := false


## Carga la sesión guardada en este dispositivo (si hay). No toca la red.
func load_session() -> bool:
	_session = {}
	if FileAccess.file_exists(session_path) and not ignore_saved_session:
		var f := FileAccess.open_encrypted_with_pass(session_path, FileAccess.READ, _device_secret())
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and String(parsed.get("refresh_token", "")) != "":
				_session = parsed
	return signed_in()


func _set_session(s: Dictionary) -> void:
	_session = s
	if s.is_empty():
		if FileAccess.file_exists(session_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(session_path))
	else:
		var f := FileAccess.open_encrypted_with_pass(session_path, FileAccess.WRITE, _device_secret())
		if f != null:
			f.store_string(JSON.stringify(s))
			f.close()
	session_changed.emit()


## Guarda la sesión que devuelve el servicio. False si la respuesta no trae ninguna.
func _take_session(json: Variant) -> bool:
	if not (json is Dictionary) or String(json.get("access_token", "")) == "" or String(json.get("refresh_token", "")) == "":
		return false
	var user: Dictionary = json.get("user", {}) if json.get("user") is Dictionary else {}
	_set_session({
		"access_token": String(json["access_token"]),
		"refresh_token": String(json["refresh_token"]),
		"expires_at": int(clock.call()) + int(json.get("expires_in", 3600)),
		"user_id": String(user.get("id", _session.get("user_id", ""))),
		"email": String(user.get("email", _session.get("email", ""))),
	})
	return true


## La clave con la que se cifra la sesión: propia de este dispositivo y de esta instalación.
func _device_secret() -> String:
	return ("path-overflow:" + OS.get_unique_id() + ":" + SaveMeta.device_id()).sha256_text()


# --- Peticiones ---

static func fail(error: String) -> Dictionary:
	return {"ok": false, "error": error, "message": String(ERRORS.get(error, ERRORS["servidor"]))}


static func _strip(r: Dictionary) -> Dictionary:
	return {"ok": true} if r["ok"] else r


## Una petición. Con `auth`, lleva la sesión: la renueva antes si está por caducar y,
## si aun así el servicio responde 401, la renueva y lo intenta una vez más.
func _send(method: int, path: String, body: Variant, auth: bool, extra: Array = [], retry := true) -> Dictionary:
	if not configured():
		return fail("config")
	if auth:
		if not signed_in():
			return fail("sin_sesion")
		if int(_session.get("expires_at", 0)) - int(clock.call()) < REFRESH_MARGIN:
			var renewed: Dictionary = await refresh()
			if not renewed["ok"]:
				return renewed
	var headers := PackedStringArray(["apikey: " + _key, "Content-Type: application/json"])
	if auth:
		headers.append("Authorization: Bearer " + String(_session.get("access_token", "")))
	for h in extra:
		headers.append(String(h))
	var res: Dictionary = await transport.call(method, _url + path, headers, "" if body == null else JSON.stringify(body, "", true, true))
	var result := int(res.get("result", HTTPRequest.RESULT_CANT_CONNECT))
	if result == HTTPRequest.RESULT_TIMEOUT:
		return fail("tiempo")
	if result != HTTPRequest.RESULT_SUCCESS:
		return fail("sin_red")
	var code := int(res.get("code", 0))
	var text := String(res.get("text", ""))
	var json: Variant = JSON.parse_string(text) if text != "" else null
	if code >= 200 and code < 300:
		return {"ok": true, "json": json}
	var error := error_name(code, json)
	if auth and retry and code == 401:
		var again: Dictionary = await refresh()
		if not again["ok"]:
			return again
		return await _send(method, path, body, auth, extra, false)
	return fail(error)


## El nombre del fallo según lo que respondió el servicio.
static func error_name(code: int, json: Variant) -> String:
	var d: Dictionary = json if json is Dictionary else {}
	var tag := String(d.get("error_code", d.get("code", ""))).to_lower()
	var msg := (String(d.get("msg", "")) + " " + String(d.get("message", "")) + " " + String(d.get("error_description", ""))).to_lower()
	if code == 429 or tag.contains("rate_limit"):
		return "cuota"
	if tag == "user_already_exists" or tag == "email_exists" or msg.contains("already registered"):
		return "correo_registrado"
	if tag == "email_not_confirmed" or msg.contains("not confirmed"):
		return "correo_sin_confirmar"
	if tag == "weak_password":
		return "clave_debil"
	if tag == "invalid_credentials" or msg.contains("invalid login"):
		return "credenciales"
	if tag == "validation_failed" and msg.contains("email"):
		return "correo"
	if code == 401 or code == 403 or tag in ["bad_jwt", "session_not_found", "refresh_token_not_found", "refresh_token_already_used", "pgrst301"]:
		return "sesion"
	if tag == "23514" and msg.contains("marcas_posibles"):
		return "marca"
	if tag == "23514" and msg.contains("perfiles"):
		return "nombre"
	if tag == "23505" and msg.contains("perfiles"):
		return "nombre_usado"
	if code == 413 or tag == "23514" or tag == "p0001":
		return "demasiado"
	if code == 400 and String(d.get("error", "")) == "invalid_grant":
		return "credenciales"
	return "servidor"


## Una petición de verdad, con tiempo límite.
func _http(method: int, url: String, headers: PackedStringArray, body: String) -> Dictionary:
	if _host == null or not _host.is_inside_tree():
		return {"result": HTTPRequest.RESULT_CANT_CONNECT, "code": 0, "text": ""}
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	_host.add_child(http)
	if http.request(url, headers, method, body) != OK:
		http.queue_free()
		return {"result": HTTPRequest.RESULT_CANT_CONNECT, "code": 0, "text": ""}
	var res: Array = await http.request_completed
	http.queue_free()
	return {"result": int(res[0]), "code": int(res[1]), "text": (res[3] as PackedByteArray).get_string_from_utf8()}
