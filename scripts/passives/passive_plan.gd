class_name PassivePlan
extends RefCounted
## Planificador del árbol (T83). Un plan es una lista de nodos marcados sin gastar
## puntos, conectados a lo asignado (se calcula con una asignación «sombra» = lo
## asignado + lo planeado, así que los caminos y lo que se puede quitar siguen las
## mismas reglas). Aplicar el plan asigna los nodos en el orden en que se marcaron,
## hasta donde lleguen los puntos. Lleva el historial para deshacer y rehacer (lo
## asignado, las maestrías y el plan) y exporta la build como código de texto.

const HISTORY_MAX := 60
const CODE_PREFIX := "PO2:"

var real: PassiveAllocation
var shadow: PassiveAllocation
var _planned: Array[int] = []
var _undo: Array = []
var _redo: Array = []


func _init(p_real: PassiveAllocation) -> void:
	real = p_real
	_sync()


func planned_ids() -> Array[int]:
	return _planned.duplicate()


func is_planned(id: int) -> bool:
	return _planned.has(id)


## Marca el camino hasta `target` (desde lo asignado o lo ya planeado). Devuelve cuántos nodos añadió.
func plan_path(target: int) -> int:
	var path := shadow.find_path(target)
	if path.is_empty():
		return 0
	push_history()
	_planned.append_array(path)
	_sync()
	return path.size()


## Quita un nodo del plan si no deja otros planeados sin conexión.
func unplan(id: int) -> bool:
	if not _planned.has(id) or not shadow.can_refund(id):
		return false
	push_history()
	_planned.erase(id)
	_sync()
	return true


## Sustituye el plan por estos nodos (importar una build en partida: lo que no está
## asignado queda planeado; lo que no conecta, fuera). Devuelve cuántos quedan planeados.
func set_plan(ids: Array) -> int:
	push_history()
	_planned.clear()
	for raw in ids:
		var id := int(raw)
		if not real.is_allocated(id) and not _planned.has(id):
			_planned.append(id)
	_sync()
	return _planned.size()


## Vuelve a calcular la sombra (lo asignado cambió por fuera: maestrías, ascendencia, carga).
func refresh() -> void:
	_sync()


func clear_plan() -> void:
	if _planned.is_empty():
		return
	push_history()
	_planned.clear()
	_sync()


## Puntos que faltan para todo el plan.
func points_missing(available: int) -> int:
	return maxi(0, _planned.size() - available)


## Asigna lo planeado (en orden, cada nodo cuando ya toca algo asignado) mientras
## haya puntos. Devuelve los puntos gastados; lo asignado sale del plan.
func apply(points: int) -> int:
	if _planned.is_empty() or points <= 0:
		return 0
	push_history()
	var spent := 0
	var progress := true
	while progress and spent < points:
		progress = false
		for id in _planned.duplicate():
			if spent >= points:
				break
			if real.can_allocate(id) and real.allocate_path(id, 1) == 1:
				_planned.erase(id)
				spent += 1
				progress = true
	_planned = _planned.filter(func(id: int) -> bool: return not real.is_allocated(id))
	_sync()
	return spent


# --- Historial ---

func snapshot() -> Dictionary:
	return {"real": real.get_allocated_ids(), "masteries": real.mastery_choices_dict(), "plan": _planned.duplicate()}


## Guarda el estado actual antes de un cambio (lo llama quien cambia lo asignado).
func push_history() -> void:
	_undo.append(snapshot())
	if _undo.size() > HISTORY_MAX:
		_undo.pop_front()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(snapshot())
	_restore(_undo.pop_back())
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(snapshot())
	_restore(_redo.pop_back())
	return true


func clear_history() -> void:
	_undo.clear()
	_redo.clear()


func _restore(state: Dictionary) -> void:
	real.load_mastery_choices(state["masteries"])   # antes: load_ids avisa del cambio y se recalcula con ellas
	real.load_ids(state["real"])
	_planned.assign(state["plan"])
	_planned = _planned.filter(func(id: int) -> bool: return not real.is_allocated(id))
	_sync()


func _sync() -> void:
	shadow = PassiveAllocation.new(real.tree, real.start_node_id)
	shadow.requirement_check = real.requirement_check   # las constelaciones también frenan el plan
	var ids: Array = real.get_allocated_ids()
	ids.append_array(_planned)
	shadow.load_ids(ids)
	# Lo que ya no conecta (se quitó un nodo asignado del que colgaba) sale del plan.
	_planned = _planned.filter(func(id: int) -> bool: return shadow.is_allocated(id) and not real.is_allocated(id))


# --- Código de build ---

## «PO2:» + tamaño + base64 de un JSON comprimido con la clase, las CLAVES de los
## nodos y las maestrías por clave (T89b): sirve aunque se regenere el árbol mientras
## esos nodos sigan ahí. Los «PO1:» (árbol 1.0, por id) ya no se pueden cargar.
const OLD_CODE_PREFIX := "PO1:"


static func export_code(tree: PassiveTree, class_id: String, ids: Array, masteries: Dictionary) -> String:
	var keys: Array = []
	for id in ids:
		var n := tree.get_node_data(int(id))
		if n and n.key != "":
			keys.append(n.key)
	var mkeys := {}
	for id in masteries:
		var n := tree.get_node_data(int(id))
		if n and n.key != "":
			mkeys[n.key] = int(masteries[id])
	var data := JSON.stringify({"v": tree.version, "c": class_id, "n": keys, "m": mkeys})
	var raw := data.to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	return CODE_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(packed)


## {class, ids, masteries ({"id": opción}), dropped (claves que ya no existen)};
## {"error": "old"} si es un código del árbol viejo; {} si no es un código.
static func import_code(tree: PassiveTree, code: String) -> Dictionary:
	var c := code.strip_edges()
	if c.begins_with(OLD_CODE_PREFIX):
		return {"error": "old"}
	if not c.begins_with(CODE_PREFIX):
		return {}
	var parts := c.substr(CODE_PREFIX.length()).split(":", false, 1)
	if parts.size() != 2 or not parts[0].is_valid_int():
		return {}
	var size := int(parts[0])
	if size <= 0 or size > 200000:
		return {}
	var packed := Marshalls.base64_to_raw(parts[1])
	if packed.is_empty():
		return {}
	var raw := packed.decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
	if not (parsed is Dictionary) or not (parsed.get("n") is Array):
		return {}
	var ids: Array[int] = []
	var dropped := 0
	for k in parsed["n"]:
		var id := tree.id_for_key(String(k))
		if id == -1:
			dropped += 1
		else:
			ids.append(id)
	var masteries := {}
	var m: Variant = parsed.get("m", {})
	if m is Dictionary:
		for k in m:
			var id := tree.id_for_key(String(k))
			if id != -1:
				masteries[str(id)] = int(m[k])
	return {"class": String(parsed.get("c", "")), "ids": ids, "masteries": masteries, "dropped": dropped}


# --- Rutas sugeridas por clase / ascendencia (Bloque 3) ---

## 2 arquetipos sugeridos por clase, alineados con sus 2 ascendencias y temáticas del árbol.
const CLASS_ROUTES := {
	"guerrero": [
		{"name": "Ingeniero de Guardia (Sangrado y Vida)", "themes": ["hemorragia", "vida", "fisico", "robo"]},
		{"name": "Ciberseguridad (Armadura y Resistencias)", "themes": ["armadura", "vida", "resistencias"]},
	],
	"duelista": [
		{"name": "Revisor de Código (Críticos y Sangrado)", "themes": ["critico", "hemorragia", "fisico", "ataque"]},
		{"name": "Scrum Master (Velocidad y Movilidad)", "themes": ["ataque", "movilidad", "evasion", "robo"]},
	],
	"exploradora": [
		{"name": "Rendimiento (Proyectiles y Críticos)", "themes": ["proyectiles", "critico", "ataque", "evasion"]},
		{"name": "Arquitecta UI / CSS (Frío, Área y Esquiva)", "themes": ["frio", "criogenia", "movilidad", "tiempos", "evasion"]},
	],
	"hacker": [
		{"name": "Red Team (Críticos y Rayo)", "themes": ["critico", "rayo", "sobrecarga", "lanzamiento"]},
		{"name": "Analista de Malware (Caos y Veneno)", "themes": ["caos", "toxinas", "tiempos", "evasion"]},
	],
	"hechicero": [
		{"name": "Machine Learning (Velocidad y Maná)", "themes": ["lanzamiento", "mana", "escudo", "area"]},
		{"name": "Big Data (Elementos y Estados)", "themes": ["ignicion", "criogenia", "sobrecarga", "fuego", "frio", "rayo"]},
	],
	"templario": [
		{"name": "Robótica (Autómatas y Torretas)", "themes": ["automatizacion", "legion", "tiempos", "area"]},
		{"name": "SRE (Auras, Escudo y Fuego/Rayo)", "themes": ["legion", "mana", "armadura", "fuego", "resistencias"]},
	],
	"full_stack": [
		{"name": "Arquitecto de Soluciones (Atributos y Vida)", "themes": ["vida", "atributos", "versatilidad", "resistencias"]},
		{"name": "Líder Técnico (Tiempos, Área y Movilidad)", "themes": ["tiempos", "movilidad", "area", "mana", "robo"]},
	],
}


static func routes_for_class(class_id: String) -> Array:
	return CLASS_ROUTES.get(class_id, [{"name": "Notables cercanos", "themes": []}])
