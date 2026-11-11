extends SceneTree
## Prueba pequeña del servicio de cuentas (T236, docs/cuentas_propuesta.md): pedir el
## código al correo, entrar con él, escribir una fila propia y leerla. Sin interfaz.
## Lee la dirección y la clave pública de nube.cfg (copia de nube.example.cfg).
##
##   ... --headless --path . -s tools/prueba_nube.gd -- correo tu@correo.com
##   ... --headless --path . -s tools/prueba_nube.gd -- correo tu@correo.com codigo 123456

const CONFIG := "res://nube.cfg"
const TIMEOUT := 15.0

var _url := ""
var _key := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var email := _arg(args, "correo")
	var code := _arg(args, "codigo")
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG) != OK:
		_fail("No encuentro nube.cfg: copia nube.example.cfg y pega la URL y la clave pública del proyecto.")
		return
	_url = String(cfg.get_value("nube", "url", "")).trim_suffix("/")
	_key = String(cfg.get_value("nube", "clave_publica", ""))
	if not _url.begins_with("https://") or _key == "" or _key.begins_with("PEGA") or _url.contains("TU-PROYECTO"):
		_fail("nube.cfg sigue con los datos de ejemplo.")
		return
	if _key.contains("service_role") or _key.begins_with("sb_secret_"):
		_fail("Esa es una clave secreta: aquí va solo la pública (publishable / anon). Cámbiala y, si la pegaste en algún sitio, regenérala.")
		return
	if not email.contains("@"):
		_fail("Falta el correo:  -- correo tu@correo.com  [codigo 123456]")
		return
	if code == "":
		var r := await _post("/auth/v1/otp", {"email": email, "create_user": true}, "")
		if r["code"] != 200:
			_fail("Pedir el código: %d %s" % [r["code"], r["text"]])
			return
		print("Código pedido a %s. Mira el correo y vuelve a correr esto añadiendo:  codigo 123456" % email)
		print("(Si el correo trae solo un enlace, falta {{ .Token }} en la plantilla «Magic Link».)")
		quit(0)
		return
	var session := await _post("/auth/v1/verify", {"type": "email", "email": email, "token": code}, "")
	if session["code"] != 200 or not (session["json"] is Dictionary) or String(session["json"].get("access_token", "")) == "":
		_fail("Entrar con el código: %d %s" % [session["code"], session["text"]])
		return
	var token := String(session["json"]["access_token"])
	var user_id := String((session["json"].get("user", {}) as Dictionary).get("id", ""))
	print("1/3 sesión iniciada (cuenta %s…)" % user_id.left(8))
	var note := "hola desde Path Overflow %s · %s" % [ProjectSettings.get_setting("application/config/version", "?"), Time.get_datetime_string_from_system()]
	var w := await _request(HTTPClient.METHOD_POST, "/rest/v1/prueba", {"user_id": user_id, "nota": note}, token,
		["Prefer: resolution=merge-duplicates,return=representation"])
	if w["code"] != 200 and w["code"] != 201:
		_fail("Escribir la fila: %d %s  (¿ejecutaste tools/nube/prueba.sql?)" % [w["code"], w["text"]])
		return
	print("2/3 fila escrita")
	var rd := await _request(HTTPClient.METHOD_GET, "/rest/v1/prueba?select=nota,updated_at", null, token, [])
	if rd["code"] != 200 or not (rd["json"] is Array) or (rd["json"] as Array).size() != 1 or String(rd["json"][0].get("nota", "")) != note:
		_fail("Leer la fila: %d %s" % [rd["code"], rd["text"]])
		return
	print("3/3 fila leída: «%s»" % rd["json"][0]["nota"])
	# Sin sesión no se debe ver nada (la regla de «solo lo mío»).
	var anon := await _request(HTTPClient.METHOD_GET, "/rest/v1/prueba?select=nota", null, "", [])
	if anon["json"] is Array and not (anon["json"] as Array).is_empty():
		_fail("SIN sesión se ven filas: la regla de la tabla no está puesta. Ejecuta tools/nube/prueba.sql.")
		return
	print("sin sesión no se ve ninguna fila (bien)")
	print("PRUEBA OK")
	quit(0)


func _arg(args: PackedStringArray, key: String) -> String:
	var i := args.find(key)
	return args[i + 1] if i >= 0 and i + 1 < args.size() else ""


func _fail(message: String) -> void:
	printerr("PRUEBA FALLIDA · " + message)
	quit(1)


func _post(path: String, body: Dictionary, token: String) -> Dictionary:
	return await _request(HTTPClient.METHOD_POST, path, body, token, [])


## Una petición al servicio: {code, text, json}. `token`: la sesión (vacío = sin sesión).
func _request(method: int, path: String, body: Variant, token: String, extra: Array) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = TIMEOUT
	root.add_child(http)
	var headers := PackedStringArray(["apikey: " + _key, "Content-Type: application/json"])
	if token != "":
		headers.append("Authorization: Bearer " + token)
	for h in extra:
		headers.append(String(h))
	var err := http.request(_url + path, headers, method, "" if body == null else JSON.stringify(body))
	if err != OK:
		http.queue_free()
		return {"code": 0, "text": "no se pudo enviar (error %d)" % err, "json": null}
	var res: Array = await http.request_completed
	http.queue_free()
	var text := (res[3] as PackedByteArray).get_string_from_utf8()
	if res[0] != HTTPRequest.RESULT_SUCCESS:
		return {"code": 0, "text": "sin respuesta (resultado %d: ¿hay conexión? ¿la URL es la del proyecto?)" % res[0], "json": null}
	return {"code": int(res[1]), "text": text.left(300), "json": JSON.parse_string(text) if text != "" else null}
