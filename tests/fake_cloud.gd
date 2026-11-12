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
		"/rest/v1/rpc/amigo_codigo", "/rest/v1/rpc/amigo_agregar", "/rest/v1/rpc/amigo_quitar", "/rest/v1/rpc/amigo_bloquear", \
		"/rest/v1/rpc/amigo_invitar", "/rest/v1/rpc/amigos_latido", "/rest/v1/rpc/amigo_agregar_nombre", "/rest/v1/rpc/amigo_responder":
			if who == "":
				return _reply(401, {"code": "PGRST301", "message": "JWT expired"})
			if not friends_installed:
				return _reply(404, {"code": "PGRST202", "message": "Could not find the function"})
			return _reply(200, _friends(route.get_file(), who, data))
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


# --- Amigos (tools/nube/amigos.sql) ---

var friends_installed := true
var friend_codes := {}     # user_id → código
var links := {}            # "yo|otro" → bloqueado (bool)
var presence := {}         # user_id → {nombre, estado, sala, version, t}
var invites := {}          # "de|para" → {sala, t}
## El reloj del servidor (segundos): las pruebas lo adelantan para que alguien «se desconecte».
var now := 1000.0
var _codes := 0


func _friends(function: String, me: String, data: Dictionary) -> Variant:
	var other := String(data.get("p_id", ""))
	match function:
		"amigo_codigo":
			if not friend_codes.has(me) or bool(data.get("p_nuevo", false)):
				_codes += 1
				var text := ""
				var n := _codes * 7919 + 12345
				for i in 8:
					text += Friends.CODE_LETTERS[n % 32]
					n = (n >> 5) + i * 31 + 977
				friend_codes[me] = text
			return friend_codes[me]
		"amigo_agregar":
			var wanted := Friends.normalize_code(String(data.get("p_codigo", "")))
			other = ""
			for uid in friend_codes:
				if friend_codes[uid] == wanted:
					other = String(uid)
			if other == "":
				return "no_existe"
			return _friend_request(me, other)
		"amigo_agregar_nombre":
			var wanted_name := String(data.get("p_nombre", "")).strip_edges().to_lower()
			var found := {}
			for uid in presence:
				if String(presence[uid]["nombre"]).to_lower() == wanted_name and uid != me:
					found[uid] = true
			for uid in profiles:
				if String(profiles[uid]).to_lower() == wanted_name and uid != me:
					found[uid] = true
			if wanted_name.length() < 2 or found.is_empty():
				return "no_existe"
			if found.size() > 1:
				return "varios"
			return _friend_request(me, String(found.keys()[0]))
		"amigo_responder":
			if not asks.has(other + "|" + me):
				return "no_existe"
			asks.erase(other + "|" + me)
			if not bool(data.get("p_aceptar", false)):
				return "rechazada"
			return _make_friends(me, other)
		"amigo_quitar":
			for key in [me + "|" + other, other + "|" + me]:
				if links.get(key, true) == false:
					links.erase(key)
			invites.erase(me + "|" + other)
			invites.erase(other + "|" + me)
			asks.erase(me + "|" + other)
			return null
		"amigo_bloquear":
			if not links.has(me + "|" + other) and not links.has(other + "|" + me) and not asks.has(me + "|" + other) and not asks.has(other + "|" + me):
				return null
			if bool(data.get("p_bloquear", true)):
				if links.get(other + "|" + me, true) == false:
					links.erase(other + "|" + me)
				links[me + "|" + other] = true
				invites.erase(me + "|" + other)
				invites.erase(other + "|" + me)
				asks.erase(me + "|" + other)
				asks.erase(other + "|" + me)
			elif links.get(me + "|" + other, false) == true:
				links.erase(me + "|" + other)
			return null
		"amigo_invitar":
			if not _are_friends(me, other):
				return false
			invites[me + "|" + other] = {"sala": String(data.get("p_sala", "")), "t": now}
			return true
		"amigos_latido":
			presence[me] = {"nombre": String(data.get("p_nombre", "")), "estado": String(data.get("p_estado", "")), "sala": String(data.get("p_sala", "")),
				"version": String(data.get("p_version", "")), "t": now if bool(data.get("p_conectado", true)) else now - 3600.0}
			var out := {"amigos": [], "bloqueados": [], "invitaciones": [], "solicitudes": [], "enviadas": []}
			for key in asks:
				var ask: PackedStringArray = String(key).split("|")
				if ask[1] == me:
					out["solicitudes"].append({"id": ask[0], "nombre": _friend_name(ask[0])})
				elif ask[0] == me:
					out["enviadas"].append({"id": ask[1], "nombre": _friend_name(ask[1])})
			for key in links:
				var pair: PackedStringArray = String(key).split("|")
				if pair[0] != me:
					continue
				if links[key] == true:
					out["bloqueados"].append({"id": pair[1], "nombre": _friend_name(pair[1])})
				elif _are_friends(me, pair[1]):
					var p: Dictionary = presence.get(pair[1], {})
					var on := not p.is_empty() and now - float(p["t"]) < 90.0
					out["amigos"].append({"id": pair[1], "nombre": _friend_name(pair[1]), "conectado": on, "estado": String(p.get("estado", "")) if on else "",
						"sala": String(p.get("sala", "")) if on else "", "version": String(p.get("version", "")) if on else ""})
			for key in invites:
				var pair: PackedStringArray = String(key).split("|")
				if pair[1] == me and _are_friends(me, pair[0]) and now - float(invites[key]["t"]) < 180.0:
					out["invitaciones"].append({"id": pair[0], "nombre": _friend_name(pair[0]), "sala": invites[key]["sala"]})
			return out
	return null


var asks := {}             # "de|para" → true: solicitudes de amistad sin contestar


func _friend_request(me: String, other: String) -> String:
	if other == me:
		return "tu"
	if _are_friends(me, other):
		return "ya"
	if links.get(other + "|" + me, false) == true:
		return "enviada"   # me tiene bloqueado: no se manda nada y no se nota
	if asks.has(other + "|" + me):
		return _make_friends(me, other)
	if asks.has(me + "|" + other):
		return "pendiente"
	if links.get(me + "|" + other, false) == true:
		links.erase(me + "|" + other)
	asks[me + "|" + other] = true
	return "enviada"


func _make_friends(a: String, b: String) -> String:
	asks.erase(a + "|" + b)
	asks.erase(b + "|" + a)
	links[a + "|" + b] = false
	links[b + "|" + a] = false
	return "ok"


func _are_friends(a: String, b: String) -> bool:
	return links.get(a + "|" + b, true) == false and links.get(b + "|" + a, true) == false


func _friend_name(id: String) -> String:
	if profiles.has(id):
		return String(profiles[id])
	var shown := String((presence.get(id, {}) as Dictionary).get("nombre", ""))
	return shown if shown != "" else "Sin nombre"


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
