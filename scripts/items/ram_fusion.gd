class_name RamFusion
extends RefCounted
## Fusión de módulos RAM (Bloque 2): combina 3 RAM iguales de la bolsa en una
## del siguiente grado (Menor → Normal → Mayor). Las RAM bloqueadas no se tocan.

const REQUIRED := 3


## Id del siguiente grado para `ram_id` (o "" si ya es el máximo o no tiene cadena).
static func next_tier_id(ram_id: String, ram_defs: Dictionary) -> String:
	if ram_id.ends_with("_menor"):
		var base := ram_id.trim_suffix("_menor")
		return base if ram_defs.has(base) else ""
	if not ram_id.ends_with("_mayor"):
		var up := ram_id + "_mayor"
		return up if ram_defs.has(up) else ""
	return ""


## Grupos fusionables en la bolsa: [{from_id, to_id, indices, from_name, to_name, generation}].
static func candidates(inv: Inventory, ram_defs: Dictionary) -> Array[Dictionary]:
	var buckets := {}   # ram_id -> Array[int]
	for i in inv.bag.size():
		var it = inv.bag[i]
		if it is RamModule and not (it as Item).locked:
			var id := String((it as RamModule).def.get("id", ""))
			if not buckets.has(id):
				buckets[id] = []
			(buckets[id] as Array).append(i)
	var out: Array[Dictionary] = []
	for id in buckets:
		var indices: Array = buckets[id]
		if indices.size() < REQUIRED:
			continue
		var to_id := next_tier_id(String(id), ram_defs)
		if to_id == "":
			continue
		var from_def: Dictionary = ram_defs.get(id, {})
		var to_def: Dictionary = ram_defs.get(to_id, {})
		out.append({
			"from_id": String(id),
			"to_id": to_id,
			"indices": indices,
			"from_name": String(from_def.get("name", id)),
			"to_name": String(to_def.get("name", to_id)),
			"generation": String(to_def.get("generation", "DDR3")),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return String(a["from_name"]) < String(b["from_name"]))
	return out


## Fusiona 3 copias no bloqueadas de `from_id` en un módulo del grado siguiente.
## Devuelve el nuevo RamModule o null si no se pudo.
static func fuse(inv: Inventory, from_id: String, ram_defs: Dictionary) -> RamModule:
	var to_id := next_tier_id(from_id, ram_defs)
	if to_id == "" or not ram_defs.has(to_id):
		return null
	var slots: Array[int] = []
	for i in inv.bag.size():
		var it = inv.bag[i]
		if it is RamModule and not (it as Item).locked and String((it as RamModule).def.get("id", "")) == from_id:
			slots.append(i)
			if slots.size() == REQUIRED:
				break
	if slots.size() < REQUIRED:
		return null
	for idx in slots:
		inv.bag[idx] = null
	var upgraded := RamModule.new(ram_defs[to_id])
	inv.bag[slots[0]] = upgraded
	inv.changed.emit()
	return upgraded

