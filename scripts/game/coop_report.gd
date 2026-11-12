class_name CoopReport
extends RefCounted
## El informe de equipo del Incidente cooperativo (T260), con forma de log de build como el
## de las zonas (ZoneReport): cuántas oleadas, quién hizo más daño, quién reanimó más, las
## caídas y «la muerte más tonta» del grupo. Lógica pura: las líneas son [texto, tipo] con
## tipo "ok", "fail" o "info", las mismas que pinta ZoneReportPanel, y viajan tal cual a
## los invitados.

## `data`: {waves, seconds, reason, rank, players: [{name, damage, kills, deaths, revives}],
## death: {who, name, rarity, wave}}.
static func lines(data: Dictionary) -> Array:
	var players: Array = data.get("players", [])
	var waves := int(data.get("waves", 0))
	var out := []
	var head := "$ make incidente -j%d — %s en %s" % [players.size(), "%d %s" % [waves, "oleada" if waves == 1 else "oleadas"] if waves > 0 else "ni una oleada",
		ZoneReport._duration(float(data.get("seconds", 0.0)))]
	out.append([head, "ok" if waves > 0 else "fail"])
	if String(data.get("reason", "")) != "":
		out.append([String(data["reason"]), "info"])
	out.append(["equipo: %s" % join_names(players.map(func(p: Dictionary) -> String: return String(p.get("name", "?")))), "info"])
	var total := 0.0
	for p in players:
		total += float(p.get("damage", 0.0))
	if total > 0.0:
		var top := _best(players, "damage")
		out.append(["más daño: %s (%s, %d %%)" % [top["name"], _big(float(top["damage"])), roundi(float(top["damage"]) / total * 100.0)], "info"])
	var saver := _best(players, "revives")
	if not saver.is_empty() and int(saver["revives"]) > 0:
		out.append(["más reanimaciones: %s (%d)" % [saver["name"], int(saver["revives"])], "ok"])
	var falls: PackedStringArray = []
	var fallen := 0
	for p in players:
		if int(p.get("deaths", 0)) > 0:
			fallen += int(p["deaths"])
			falls.append("%s ×%d" % [p["name"], int(p["deaths"])])
	out.append(["caídas: %d (%s)" % [fallen, ", ".join(falls)], "fail"] if fallen > 0 else ["caídas: ninguna. Sospechoso.", "ok"])
	var death: Dictionary = data.get("death", {})
	if not death.is_empty():
		var how := "un «%s» normal. Sin afijos. Nada." % death["name"] if int(death.get("rarity", 0)) == Rarity.Enemy.NORMAL \
			else "«%s» (%s)" % [death["name"], String(Rarity.ENEMY_INFO[clampi(int(death.get("rarity", 0)), 0, 3)]["name"]).to_lower()]
		out.append(["la muerte más tonta: %s, por %s%s" % [death.get("who", "alguien"), how, " En la oleada %d." % int(death["wave"]) if int(death.get("wave", 0)) > 0 else ""], "fail"])
	if int(data.get("rank", 0)) > 0:
		out.append(["tabla de equipos: puesto %d" % int(data["rank"]), "ok"])
	return out


## Apunta una caída para «la muerte más tonta»: gana la del enemigo de menor rareza (y, a
## igual rareza, la primera). `hitter`: de EnemyManager (name, rarity). Devuelve la que queda.
static func dumbest(old: Dictionary, who: String, hitter: Dictionary, wave: int) -> Dictionary:
	var rarity := int(hitter.get("rarity", Rarity.Enemy.UNIQUE))
	if old.is_empty() or rarity < int(old["rarity"]):
		return {"who": who, "name": String(hitter.get("name", "algo")), "rarity": rarity, "wave": wave}
	return old


## «Lain», «Lain y Maven», «Lain, Maven y Kernel Sanders».
static func join_names(names: Array) -> String:
	if names.size() <= 1:
		return String(names[0]) if names.size() == 1 else "nadie"
	return "%s y %s" % [", ".join(PackedStringArray(names.slice(0, names.size() - 1))), names[names.size() - 1]]


static func _best(players: Array, key: String) -> Dictionary:
	var best := {}
	for p in players:
		if best.is_empty() or float(p.get(key, 0.0)) > float(best.get(key, 0.0)):
			best = p
	return best


static func _big(n: float) -> String:
	var s := str(roundi(n))
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += " "
		out += s[i]
	return out


## Lo que llega de otro juego: una lista de [texto, tipo] de tamaño razonable.
static func clean(raw: Variant) -> Array:
	var out := []
	if raw is Array:
		for l in (raw as Array).slice(0, 16):
			if l is Array and l.size() == 2 and l[0] is String and l[1] is String:
				out.append([String(l[0]).left(200), String(l[1]) if String(l[1]) in ["ok", "fail", "info"] else "info"])
	return out
