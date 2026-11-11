class_name FakeCloud
extends RefCounted
## Servidor de mentira para probar CloudClient sin internet (T238): imita lo justo de
## Supabase (cuentas con correo y contraseña, sesiones que caducan, la tabla `piezas` con
## «cada cuenta solo ve lo suyo») y deja provocar cortes, esperas agotadas y errores.
##
##   var server := FakeCloud.new()
##   client.transport = server.handle

const URL := "https://fake.supabase.test"
const KEY := "sb_publishable_fake"

var users := {}        # correo → {id, password}
var tokens := {}       # access_token → user_id
var refresh := {}      # refresh_token → user_id
var rows := {}         # user_id → {"kind/id": fila}
var profiles := {}     # user_id → nombre público
var marks := {}        # "user|board|class" → marca
var requests: Array = []   # [método, ruta] de cada petición recibida
## Lo siguiente falla así (un HTTPRequest.RESULT_*) las próximas `fail_times` veces.
var fail_result := HTTPRequest.RESULT_SUCCESS
var fail_times := 0
## Corta la petición número `cut_after` de las que lleguen a partir de ahora (0 = la
## siguiente) y solo esa. -1 = ninguna.
var cut_after := -1
## La próxima respuesta lleva este código (p. ej. 429 o 500), una vez.
var force_code := 0
var confirm_required := false
var max_pieces := 64
var _n := 0


func handle(method: int, url: String, headers: PackedStringArray, body: String) -> Dictionary:
	var path := url.trim_prefix(URL)
	requests.append([method, path.get_slice("?", 0)])
	if cut_after >= 0:
		cut_after -= 1
		if cut_after < 0:
			return {"result": fail_result if fail_result != HTTPRequest.RESULT_SUCCESS else HTTPRequest.RESULT_CANT_CONNECT, "code": 0, "text": ""}
	if fail_times > 0:
		fail_times -= 1
		return {"result": fail_result, "code": 0, "text": ""}
	if force_code != 0:
		var c := force_code
		force_code = 0
		return _reply(c, {"code": c, "error_code": "over_request_rate_limit" if c == 429 else "unexpected_failure", "msg": "forzado"})
	if not ("apikey: " + KEY) in headers:
		return _reply(401, {"message": "Invalid API key"})
	var data: Variant = JSON.parse_string(body) if body != "" else {}
	var who := ""
	for h in headers:
		if h.begins_with("Authorization: Bearer "):
			who = String(tokens.get(h.trim_prefix("Authorization: Bearer "), ""))
	var route := path.get_slice("?", 0)
	var query := path.get_slice("?", 1) if path.contains("?") else ""
	match route:
		"/auth/v1/signup":
			var mail := String(data.get("email", ""))
			if users.has(mail):
				return _reply(422, {"code": 422, "error_code": "user_already_exists", "msg": "User already registered"})
			if String(data.get("password", "")) == "password":
				return _reply(422, {"code": 422, "error_code": "weak_password", "msg": "Password is too weak"})
			_n += 1
			users[mail] = {"id": "user-%d" % _n, "password": String(data.get("password", ""))}
			if confirm_required:
				return _reply(200, {"id": users[mail]["id"], "email": mail})
			return _reply(200, _session(mail))
		"/auth/v1/token":
			if query.contains("grant_type=password"):
				var mail := String(data.get("email", ""))
				if not users.has(mail) or users[mail]["password"] != String(data.get("password", "")):
					return _reply(400, {"code": 400, "error_code": "invalid_credentials", "msg": "Invalid login credentials"})
				if confirm_required:
					return _reply(400, {"code": 400, "error_code": "email_not_confirmed", "msg": "Email not confirmed"})
				return _reply(200, _session(mail))
			var rt := String(data.get("refresh_token", ""))
			if not refresh.has(rt):
				return _reply(400, {"code": 400, "error_code": "refresh_token_not_found", "msg": "Invalid Refresh Token"})
			var uid := String(refresh[rt])
			refresh.erase(rt)   # cada refresh token vale una vez
			for mail in users:
				if users[mail]["id"] == uid:
					return _reply(200, _session(mail))
			return _reply(400, {"error_code": "refresh_token_not_found"})
		"/auth/v1/logout":
			return _reply(204, null) if who != "" else _reply(401, {"error_code": "bad_jwt"})
		"/auth/v1/recover":
			return _reply(200, {})
		"/rest/v1/perfiles":
			if who == "":
				return _reply(401, {"code": "PGRST301", "message": "JWT expired"})
			if method == HTTPClient.METHOD_GET:
				var wanted := _filter(query, "user_id")
				return _reply(200, [{"nombre": profiles[wanted]}] if profiles.has(wanted) else [])
			var new_name := String(data.get("nombre", ""))
			if new_name.length() < 2 or new_name.length() > 20:
				return _reply(400, {"code": "23514", "message": "new row for relation \"perfiles\" violates check constraint"})
			for other in profiles:
				if other != who and String(profiles[other]).to_lower() == new_name.to_lower():
					return _reply(409, {"code": "23505", "message": "duplicate key value violates unique constraint \"perfiles_nombre_unico\""})
			profiles[who] = new_name
			return _reply(201, null)
		"/rest/v1/marcas":
			if who == "":
				return _reply(401, {"code": "PGRST301", "message": "JWT expired"})
			var is_waves := String(data.get("board", "")) == "waves"
			var w := int(data.get("waves", 0))
			var s := float(data.get("seconds", 0.0))
			if (is_waves and (w < 1 or w > 500 or s < w * 2.0)) or (not is_waves and (w != 0 or s < 5.0)):
				return _reply(400, {"code": "23514", "message": "new row for relation \"marcas\" violates check constraint \"marcas_posibles\""})
			var mark_key := "%s|%s|%s" % [who, data.get("board", ""), data.get("class_id", "")]
			var old: Dictionary = marks.get(mark_key, {})
			var improves := old.is_empty() or (is_waves and (w > int(old["waves"]) or (w == int(old["waves"]) and s < float(old["seconds"])))) \
				or (not is_waves and s < float(old["seconds"]))
			if improves:
				var saved: Dictionary = data.duplicate(true)
				saved["user_id"] = who
				marks[mark_key] = saved
			return _reply(201, null)
		"/rest/v1/clasificacion":
			if who == "":
				return _reply(401, {"code": "PGRST301", "message": "JWT expired"})
			var board := _filter(query, "board")
			var only_class := _filter(query, "class_id")
			var found: Array = []
			for m in marks.values():
				if m["board"] == board and (only_class == "" or m["class_id"] == only_class):
					found.append({"nombre": String(profiles.get(m["user_id"], "Anónimo")), "personaje": m["personaje"], "class_id": m["class_id"],
						"nivel": m["nivel"], "waves": m["waves"], "seconds": m["seconds"], "mio": m["user_id"] == who})
			found.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return _better(board, x, y))
			var limit := 1000
			for part in query.split("&"):
				if part.begins_with("limit="):
					limit = int(part.trim_prefix("limit="))
			return _reply(200, found.slice(0, limit))
		"/rest/v1/rpc/puesto":
			if who == "":
				return _reply(401, {"code": "PGRST301", "message": "JWT expired"})
			var ahead := 0
			var probe := {"waves": int(data.get("p_waves", 0)), "seconds": float(data.get("p_seconds", 0.0))}
			for m in marks.values():
				if m["board"] == String(data.get("p_board", "")) and (String(data.get("p_class", "")) == "" or m["class_id"] == data["p_class"]) \
						and _better(String(data.get("p_board", "")), m, probe):
					ahead += 1
			return _reply(200, ahead + 1)
		"/rest/v1/rpc/borrar_mi_cuenta":
			if who == "":
				return _reply(401, {"code": "PGRST301", "message": "JWT expired"})
			for mail in users.keys():
				if users[mail]["id"] == who:
					users.erase(mail)
			rows.erase(who)   # (el «on delete cascade» de las tablas)
			profiles.erase(who)
			for mk in marks.keys():
				if marks[mk]["user_id"] == who:
					marks.erase(mk)
			for t in tokens.keys():
				if tokens[t] == who:
					tokens.erase(t)
			for t in refresh.keys():
				if refresh[t] == who:
					refresh.erase(t)
			return _reply(204, null)
		"/rest/v1/piezas":
			if who == "":
				return _reply(401, {"code": "PGRST301", "message": "JWT expired"})
			var mine: Dictionary = rows.get(who, {})
			rows[who] = mine
			var kind := _filter(query, "kind")
			var id := _filter(query, "id")
			match method:
				HTTPClient.METHOD_POST:
					var key := "%s/%s" % [data.get("kind", ""), data.get("id", "")]
					if not mine.has(key) and mine.size() >= max_pieces:
						return _reply(400, {"code": "P0001", "message": "demasiadas piezas"})
					mine[key] = data
					return _reply(201, null)
				HTTPClient.METHOD_GET:
					var out: Array = []
					var keys := mine.keys()
					keys.sort()
					for key in keys:
						var row: Dictionary = mine[key]
						if (kind == "" or row["kind"] == kind) and (id == "" or row["id"] == id):
							var copy := row.duplicate(true)
							if not query.contains(",data"):
								copy.erase("data")
							out.append(copy)
					return _reply(200, out)
				HTTPClient.METHOD_DELETE:
					mine.erase("%s/%s" % [kind, id])
					return _reply(204, null)
	return _reply(404, {"message": "no existe"})


## Hace caducar todas las sesiones abiertas (los refresh tokens siguen valiendo).
func expire_access_tokens() -> void:
	tokens.clear()


## Cierra del todo las sesiones (ni renovando).
func revoke_all() -> void:
	tokens.clear()
	refresh.clear()


func count(route: String) -> int:
	return requests.filter(func(r: Array) -> bool: return r[1] == route).size()


func _session(mail: String) -> Dictionary:
	_n += 1
	var uid := String(users[mail]["id"])
	var at := "access-%d" % _n
	var rt := "refresh-%d" % _n
	tokens[at] = uid
	refresh[rt] = uid
	return {"access_token": at, "refresh_token": rt, "expires_in": 3600, "user": {"id": uid, "email": mail}}


static func _better(board: String, x: Dictionary, y: Dictionary) -> bool:
	if board == "waves":
		return int(x["waves"]) > int(y["waves"]) or (int(x["waves"]) == int(y["waves"]) and float(x["seconds"]) < float(y["seconds"]))
	return float(x["seconds"]) < float(y["seconds"])


static func _filter(query: String, field: String) -> String:
	for part in query.split("&"):
		if part.begins_with(field + "=eq."):
			return part.trim_prefix(field + "=eq.").uri_decode()
	return ""


static func _reply(code: int, json: Variant) -> Dictionary:
	return {"result": HTTPRequest.RESULT_SUCCESS, "code": code, "text": "" if json == null else JSON.stringify(json)}
