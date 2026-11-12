class_name QuestLog
extends RefCounted
## Misiones del personaje (data/quests.json). Lógica pura: el estado vive en
## character.flags["quests"] = {id: {step, count, done}} y se guarda con él.
## World le avisa de lo que pasa (zonas, muertes, diálogos, objetos) y ella
## avanza los pasos y emite señales para la UI y las recompensas.

signal quest_started(id: String)
signal quest_progressed(id: String)
signal quest_completed(id: String)

const DATA_PATH := "res://data/quests.json"
const RARITY_BY_NAME := {"normal": 0, "special": 1, "elite": 2, "unique": 3}

static var _db: Dictionary = {}

var character: CharacterData
var defs: Dictionary


static func database() -> Dictionary:
	if _db.is_empty():
		var data = DataLoader.load_json(DATA_PATH)
		if data is Dictionary:
			_db = data.get("quests", {})
	return _db


## Texto de las recompensas de una misión (para avisar al aceptarla):
## «placa Proceso Hijo, RAM Multicanal Mayor, 1 punto de pasiva, objeto único...».
## `skills`: la base de datos de habilidades (skills y rams).
static func reward_text(def: Dictionary, skills: Variant) -> String:
	var parts := PackedStringArray()
	for r in def.get("rewards", []):
		match String(r.get("type", "")):
			"give_item":
				if r.get("kind", "") == "motherboard":
					parts.append("placa «%s»" % skills.skills.get(r.get("id", ""), {}).get("name", r.get("id", "")))
				else:
					parts.append("RAM «%s»" % skills.rams.get(r.get("id", ""), {}).get("name", r.get("id", "")))
			"give_matching_ram":
				parts.append("una RAM que encaje")
			"give_random":
				parts.append({"flask": "una poción", "ram": "una RAM", "magic": "un objeto mágico", "rare": "un objeto raro", "unique": "un único",
					"ultra_rare": "un objeto muy raro", "set": "una pieza de conjunto"}.get(String(r.get("rarity", "rare")), "un objeto"))
			"passive_point":
				var n := int(r.get("amount", 1))
				parts.append("%d punto%s de pasiva" % [n, "" if n == 1 else "s"])
			"refill":
				parts.append("pociones llenas")
	if def.has("experience"):
		parts.append("%d de experiencia" % int(def["experience"]))
	return ", ".join(parts)


func _init(p_character: CharacterData, p_defs: Dictionary = {}) -> void:
	character = p_character
	defs = p_defs if not p_defs.is_empty() else database()
	if not character.flags.get("quests") is Dictionary:
		character.flags["quests"] = {}


## Arranca las misiones automáticas y pone al día los pasos que ya se cumplen
## (personajes de antes de las misiones, banderas que ya tenían...).
func start_auto() -> void:
	# Personajes de antes de las misiones: las zonas con waypoint descubierto cuentan como visitadas.
	if not character.flags.has("visited_zones"):
		character.flags["visited_zones"] = character.flags.get("waypoints", []).duplicate()
	for id in defs:
		if defs[id].get("auto_start", false) and not _states().has(id):
			start(id)
	refresh()


func _states() -> Dictionary:
	return character.flags["quests"]


func state(id: String) -> Dictionary:
	return _states().get(id, {})


func is_active(id: String) -> bool:
	return _states().has(id) and not _states()[id].get("done", false)


func is_done(id: String) -> bool:
	return _states().has(id) and _states()[id].get("done", false)


func start(id: String) -> bool:
	if not defs.has(id) or _states().has(id):
		return false
	_states()[id] = {"step": 0, "count": 0, "done": false}
	character.flags["quest_%s_started" % id] = true
	quest_started.emit(id)
	refresh()
	return true


func current_step(id: String) -> Dictionary:
	var steps: Array = defs.get(id, {}).get("steps", [])
	var i := int(state(id).get("step", 0))
	return steps[i] if i < steps.size() else {}


## Texto del paso actual, con progreso si es de eliminar enemigos.
func step_text(id: String) -> String:
	var step := current_step(id)
	if step.is_empty():
		return ""
	var text: String = step.get("text", "")
	if step.get("type", "") == "kill":
		text += " (%d/%d)" % [mini(int(state(id).get("count", 0)), int(step.get("count", 1))), int(step.get("count", 1))]
	elif step.get("type", "") == "collect" and step.has("items"):
		text += " (%d/%d)" % [_collected(step), step["items"].size()]
	return text


## La misión a la vista (T154): «Nombre: paso» de la primera activa (la principal
## primero); "" si no hay ninguna con un paso pendiente.
func short_goal() -> String:
	for id in active_ids():
		var step := step_text(id)
		if step != "":
			return "%s: %s" % [defs[id].get("name", id), step]
	return ""


## Objetivo corto al entrar en la partida (T154): la misión a la vista o, sin
## misiones, limpiar la zona; nada en una zona segura sin misiones.
static func entry_goal(quest_goal: String, safe: bool, enemy_count: int) -> String:
	if quest_goal != "":
		return "Objetivo · " + quest_goal
	if not safe and enemy_count > 0:
		return "Objetivo · limpia esta zona (0/%d)" % enemy_count
	return ""


func _collected(step: Dictionary) -> int:
	var n := 0
	for item_id in step.get("items", []):
		if character.flags.has("item_" + String(item_id)):
			n += 1
	return n


## Activas, la principal primero.
func active_ids() -> Array[String]:
	var result: Array[String] = []
	for id in _states():
		if is_active(id) and defs.has(id):
			result.append(id)
	result.sort_custom(func(a: String, b: String) -> bool:
		return defs[a].get("main", false) and not defs[b].get("main", false))
	return result


func notify_zone(zone_id: String) -> void:
	var visited: Array = character.flags.get("visited_zones", [])
	if not visited.has(zone_id):
		visited.append(zone_id)
		character.flags["visited_zones"] = visited
	refresh()


func notify_kill(zone_id: String, rarity: int, type_id := "") -> void:
	for id in active_ids():
		var step := current_step(id)
		if step.get("type", "") != "kill":
			continue
		if step.get("zone", "") != "" and step["zone"] != zone_id:
			continue
		if rarity < int(RARITY_BY_NAME.get(step.get("min_rarity", "normal"), 0)):
			continue
		if step.get("enemy_type", "") != "" and step["enemy_type"] != type_id:
			continue
		_states()[id]["count"] = int(_states()[id].get("count", 0)) + 1
		quest_progressed.emit(id)
	refresh()


# --- En grupo (T267): avanza la historia del anfitrión, y quien va por la misma misión
# también la cumple; a los demás no se les adelanta nada ---

## Por dónde va la historia: {quest, step} de la primera misión activa (la principal
## primero); {quest: "", step: 0} si no hay ninguna.
func main_progress() -> Dictionary:
	var ids := active_ids()
	return {"quest": ids[0], "step": int(state(ids[0]).get("step", 0))} if not ids.is_empty() else {"quest": "", "step": 0}


## ¿He llegado ya en mi historia a donde va el anfitrión? Sí si ya estuve en esa zona, o
## si la misión por la que va él la tengo en el mismo paso o más adelante (o hecha).
func reached(zone_id: String, host_quest: String, host_step: int) -> bool:
	if (character.flags.get("visited_zones", []) as Array).has(zone_id):
		return true
	if host_quest == "" or not defs.has(host_quest):
		return false
	return is_done(host_quest) or (is_active(host_quest) and int(state(host_quest).get("step", 0)) >= host_step)


## El anfitrión consiguió la bandera `flag` (un objeto de misión recogido, un jefe caído…):
## me vale solo si el paso en el que estoy de alguna misión pide justo eso. True si la tomé.
func share_flag(flag: String) -> bool:
	if flag == "" or character.flags.has(flag):
		return false
	for id in active_ids():
		var step := current_step(id)
		var wanted := false
		match String(step.get("type", "")):
			"flag":
				wanted = String(step.get("flag", "")) == flag
			"collect":
				if step.has("items"):
					for item_id in step["items"]:
						wanted = wanted or flag == "item_" + String(item_id)
				else:
					wanted = flag == "item_" + String(step.get("item", ""))
		if wanted:
			character.flags[flag] = true
			quest_progressed.emit(id)
			refresh()
			return true
	return false


## Entrega (paso turn_in): la llama la acción de diálogo quest_advance.
func advance(id: String) -> bool:
	if not is_active(id) or current_step(id).get("type", "") != "turn_in":
		return false
	_next_step(id)
	refresh()
	return true


## ¿Algún paso actual es entregar a este NPC?
func npc_has_turn_in(npc_id: String) -> bool:
	for id in active_ids():
		var step := current_step(id)
		if step.get("type", "") == "turn_in" and step.get("npc", "") == npc_id:
			return true
	return false


## ¿Este NPC tiene una misión que aún no se ha aceptado?
func npc_offers_quest(npc_id: String) -> bool:
	for id in defs:
		if defs[id].get("giver", "") == npc_id and not _states().has(id):
			return true
	return false


## Avanza todos los pasos que ya se cumplen.
func refresh() -> void:
	for id in _states().keys():
		if not is_active(id) or not defs.has(id):
			continue
		_skip_to_satisfied_flag(id)
		var guard := 0
		while is_active(id) and _satisfied(id, current_step(id)) and guard < 64:
			_next_step(id)
			guard += 1
		_update_ready_flag(id)


## Si un paso posterior ya se cumple (p. ej. personajes que ya mataron al jefe,
## o que fueron al campamento sin hablar con B.O.B.), se salta hasta él.
## No aplica a pasos de eliminar ni de entregar.
func _skip_to_satisfied_flag(id: String) -> void:
	var steps: Array = defs[id].get("steps", [])
	var i := int(state(id).get("step", 0))
	for j in range(steps.size() - 1, i, -1):
		if steps[j].get("type", "") in ["flag", "talk", "reach_zone", "collect"] and _satisfied(id, steps[j]):
			_states()[id]["step"] = j
			_states()[id]["count"] = 0
			quest_progressed.emit(id)
			return


func _satisfied(id: String, step: Dictionary) -> bool:
	match step.get("type", ""):
		"talk":
			return character.flags.has("talked_" + String(step.get("npc", "")))
		"reach_zone":
			return character.flags.get("visited_zones", []).has(step.get("zone", ""))
		"flag":
			return character.flags.has(step.get("flag", ""))
		"kill":
			return int(state(id).get("count", 0)) >= int(step.get("count", 1))
		"collect":
			if step.has("items"):
				return _collected(step) >= step["items"].size()
			return character.flags.has("item_" + String(step.get("item", "")))
	return false   # turn_in y desconocidos: no se cumplen solos


func _next_step(id: String) -> void:
	var s: Dictionary = _states()[id]
	s["step"] = int(s.get("step", 0)) + 1
	s["count"] = 0
	if s["step"] >= defs[id].get("steps", []).size():
		s["done"] = true
		character.flags["quest_%s_done" % id] = true
		character.flags.erase("quest_%s_ready" % id)
		quest_completed.emit(id)
		for other in defs:
			if defs[other].get("starts_after", "") == id:
				start(other)
	else:
		quest_progressed.emit(id)


func _update_ready_flag(id: String) -> void:
	var key := "quest_%s_ready" % id
	if is_active(id) and current_step(id).get("type", "") == "turn_in":
		character.flags[key] = true
	else:
		character.flags.erase(key)
