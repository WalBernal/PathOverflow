extends SceneTree
## Prueba pequeña de los amigos contra la nube de verdad (T264, tools/nube/amigos.sql).
## No crea cuentas ni pide contraseñas, y no escribe el correo ni el código de nadie.
##   1. Sin sesión (solo la clave pública de nube.cfg): las tablas y las funciones de
##      amigos no se pueden tocar.
##   2. Si este equipo tiene una sesión guardada del juego: mi código, un latido (como
##      desconectado, para no aparecer en línea), y añadir mi propio código y uno que no
##      existe. No añade ni quita a nadie.
##
##   ... --headless --path . -s tools/prueba_amigos.gd

const TABLES := ["codigos_amigo", "amistades", "presencia", "invitaciones"]
const FUNCTIONS := {
	"amigo_codigo": {},
	"amigo_agregar": {"p_codigo": "ZZZZ2222"},
	"amigos_latido": {"p_nombre": "x", "p_estado": "", "p_sala": "", "p_version": ""},
}

var _bad := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CloudClient.CONFIG_PATH) != OK:
		printerr("No encuentro nube.cfg.")
		quit(1)
		return
	var url := String(cfg.get_value("nube", "url", "")).trim_suffix("/")
	var key := String(cfg.get_value("nube", "clave_publica", ""))
	if CloudClient.is_secret_key(key) or not url.begins_with("https://"):
		printerr("nube.cfg no vale (o trae una clave secreta).")
		quit(1)
		return

	# 1. Sin sesión.
	for table in TABLES:
		var r := await _anon(HTTPClient.METHOD_GET, url + "/rest/v1/%s?select=*&limit=1" % table, key, "")
		var closed: bool = r["code"] >= 400 or (r["json"] is Array and (r["json"] as Array).is_empty())
		_note(closed and r["code"] != 0, "sin sesión, la tabla %s no se lee (%d)" % [table, r["code"]])
	for function in FUNCTIONS:
		var r := await _anon(HTTPClient.METHOD_POST, url + "/rest/v1/rpc/" + function, key, JSON.stringify(FUNCTIONS[function]))
		_note(r["code"] >= 400, "sin sesión, la función %s no se puede llamar (%d)" % [function, r["code"]])

	# 2. Con la sesión guardada de este equipo, si hay.
	var cloud := CloudClient.new(root)
	if not cloud.load_session():
		print("(Este equipo no tiene una sesión guardada: la parte con cuenta no se prueba.)")
	else:
		var friends := Friends.new(cloud, String(ProjectSettings.get_setting("application/config/version", "")))
		# Las tablas tampoco se leen con sesión: solo por las funciones.
		for table in TABLES:
			var r: Dictionary = await cloud.api(HTTPClient.METHOD_GET, "/rest/v1/%s?select=*&limit=1" % table)
			_note(not r["ok"] or (r["json"] is Array and (r["json"] as Array).is_empty()), "con sesión, la tabla %s tampoco se lee directamente" % table)
		var c: Dictionary = await friends.my_code()
		_note(c["ok"] and Friends.valid_code(String(c.get("code", ""))), "mi código de amigo: 8 letras y cifras válidas%s" % ("" if c["ok"] else " — " + String(c.get("message", ""))))
		var again: Dictionary = await Friends.new(cloud).my_code()
		_note(again["ok"] and again.get("code", "") == c.get("code", "x"), "al pedirlo otra vez es el mismo")
		var b: Dictionary = await friends.beat(false)
		_note(b["ok"] and friends.loaded, "el latido responde con la lista (%d amigos, %d bloqueados, %d invitaciones)%s" % [
			friends.friends.size(), friends.blocked.size(), friends.invitations.size(), "" if b["ok"] else " — " + String(b.get("message", ""))])
		var own: Dictionary = await friends.add(String(c.get("code", "")))
		_note(not own["ok"] and own.get("error", "") == "tu", "añadir mi propio código: «%s»" % String(own.get("error", "ok")))
		var none: Dictionary = await friends.add("ZZZZ2222")
		_note(not none["ok"] and none.get("error", "") == "no_existe", "añadir un código que no es de nadie: «%s»" % String(none.get("error", "ok")))
		var inv: Dictionary = await friends.invite("00000000-0000-0000-0000-000000000000", "PRUEBA-01")
		_note(not inv["ok"], "invitar a quien no es mi amigo no se puede")
	print("PRUEBA OK" if _bad == 0 else "PRUEBA FALLIDA: %d" % _bad)
	quit(0 if _bad == 0 else 1)


func _note(ok: bool, text: String) -> void:
	_bad += 0 if ok else 1
	print("%s %s" % ["[OK]" if ok else "[FALLA]", text])


func _anon(method: int, url: String, key: String, body: String) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 15.0
	root.add_child(http)
	if http.request(url, PackedStringArray(["apikey: " + key, "Content-Type: application/json"]), method, body) != OK:
		http.queue_free()
		return {"code": 0, "json": null}
	var res: Array = await http.request_completed
	http.queue_free()
	var text := (res[3] as PackedByteArray).get_string_from_utf8()
	return {"code": int(res[1]) if res[0] == HTTPRequest.RESULT_SUCCESS else 0, "json": JSON.parse_string(text) if text != "" else null}
