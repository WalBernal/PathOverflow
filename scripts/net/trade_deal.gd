class_name TradeDeal
extends RefCounted
## Un intercambio entre dos jugadores (T270), tal como lo lleva el anfitrión: qué ofrece
## cada uno, quién ha aceptado y la cuenta atrás que se abre si algo cambia a última hora.
## Solo datos y reglas, sin red ni interfaz (NetTrade lo mueve; TradePanel lo enseña).
##
## Reglas: cada cambio en una oferta quita los dos «Aceptar»; si alguien ya había aceptado,
## nadie puede volver a aceptar hasta que pasen `LOCK` segundos (para que dé tiempo a ver
## qué cambió). Se cierra cuando los dos han aceptado la misma oferta.

const MAX_ITEMS := 8
## Lo que tarda en poder aceptarse después de un cambio a última hora.
const LOCK := 3.0
## Tras un cambio normal: lo justo para que un «Aceptar» no caiga sobre algo que acaba de moverse.
const SETTLE := 0.6
const MAX_ITEM_BYTES := 12_000

var id := 0
var a := 0
var b := 0
## {id de jugador: [diccionarios de objeto (Item.serialize)]}.
var offers := {}
var accepted := {}
var lock := 0.0
## La cuenta atrás es por un cambio a última hora (alguien ya había aceptado).
var late := false
## Cuántas veces ha cambiado: quien acepta dice qué versión vio.
var revision := 0


func _init(p_id := 0, p_a := 0, p_b := 0) -> void:
	id = p_id
	a = p_a
	b = p_b
	offers = {a: [], b: []}
	accepted = {a: false, b: false}


func has(who: int) -> bool:
	return who == a or who == b


func other(who: int) -> int:
	return b if who == a else a


## Cambia lo que ofrece `who`. Devuelve si cambió algo.
func set_offer(who: int, items: Array) -> bool:
	if not has(who):
		return false
	var clean := clean_items(items)
	if clean == offers[who]:
		return false
	late = bool(accepted[a]) or bool(accepted[b])
	offers[who] = clean
	accepted[a] = false
	accepted[b] = false
	lock = LOCK if late else SETTLE
	revision += 1
	return true


## `who` acepta (o lo retira) la oferta en su versión `seen`. Devuelve si valió.
func accept(who: int, on: bool, seen := -1) -> bool:
	if not has(who):
		return false
	if not on:
		if not bool(accepted[who]):
			return false
		accepted[who] = false
		return true
	if lock > 0.0 or (seen != -1 and seen != revision) or bool(accepted[who]):
		return false
	if (offers[a] as Array).is_empty() and (offers[b] as Array).is_empty():
		return false   # no hay nada que intercambiar
	accepted[who] = true
	return true


func tick(delta: float) -> void:
	if lock > 0.0:
		lock = maxf(0.0, lock - delta)
		if lock <= 0.0:
			late = false


func done() -> bool:
	return bool(accepted[a]) and bool(accepted[b]) and lock <= 0.0


## Lo que ve cada jugador (viaja por la red).
func view() -> Dictionary:
	return {"id": id, "a": a, "b": b, "offers": {a: offers[a], b: offers[b]}, "accepted": {a: accepted[a], b: accepted[b]},
		"lock": lock, "late": late, "rev": revision}


## Una lista de objetos que llegó por la red: pocos, diccionarios y de tamaño razonable.
## Con `db`, además cada uno tiene que ser un objeto de verdad que se pueda dar.
static func clean_items(raw: Variant, db: ItemDatabase = null) -> Array:
	var out: Array = []
	if not (raw is Array):
		return out
	for d in raw:
		if out.size() >= MAX_ITEMS:
			break
		if not (d is Dictionary) or var_to_bytes(d).size() > MAX_ITEM_BYTES:
			continue
		if db != null:
			var item := Item.from_dict(d, db)
			if item == null or refusal(item) != "":
				continue
		var copy: Dictionary = (d as Dictionary).duplicate(true)
		copy.erase("locked")   # las marcas son de quien lo tenía
		copy.erase("junk")
		out.append(copy)
	return out


## Lo que llega del anfitrión, con la forma esperada (o {} si no la tiene).
static func clean_view(raw: Variant) -> Dictionary:
	if not (raw is Dictionary) or not (raw.get("offers") is Dictionary) or not (raw.get("accepted") is Dictionary):
		return {}
	var pa := int(raw.get("a", 0))
	var pb := int(raw.get("b", 0))
	if pa <= 0 or pb <= 0 or pa == pb:
		return {}
	var out := {"id": int(raw.get("id", 0)), "a": pa, "b": pb, "offers": {}, "accepted": {},
		"lock": clampf(float(raw.get("lock", 0.0)) if (raw.get("lock") is float or raw.get("lock") is int) else 0.0, 0.0, LOCK),
		"late": bool(raw.get("late", false)), "rev": int(raw.get("rev", 0))}
	for who in [pa, pb]:
		out["offers"][who] = clean_items(raw["offers"].get(who, []))
		out["accepted"][who] = bool(raw["accepted"].get(who, false))
	return out


## "" si el objeto se puede dar a otro jugador; si no, por qué no.
static func refusal(item: Item) -> String:
	if item == null:
		return "Ahí no hay nada."
	if item is KeyItem:
		return "Los objetos clave son de tu historia: no se dan."
	if item.locked:
		return "Está bloqueado. Quítale el candado en la bolsa si de verdad quieres darlo."
	return ""


## ¿Puede `inv` hacer el cambio? Tiene que seguir teniendo en la bolsa todo lo que da
## (`give`: los propios objetos) y que le quepa lo que recibe. "" si puede; si no, el motivo.
static func swap_problem(inv: Inventory, give: Array, receive_count: int) -> String:
	if inv == null:
		return "No hay inventario."
	var seen := {}
	for it in give:
		if it == null or seen.has(it) or inv.bag.find(it) == -1:
			return "Uno de los objetos ofrecidos ya no está en la bolsa."
		if refusal(it) != "":
			return refusal(it)
		seen[it] = true
	var free := inv.bag.count(null) + give.size()
	if receive_count > free:
		return "No caben en la bolsa: llegan %d y hay hueco para %d." % [receive_count, free]
	return ""


## Hace el cambio en `inv`: salen los objetos de `give` y entran los de `receive`. Devuelve
## si se hizo (si no, no toca nada).
static func swap(inv: Inventory, give: Array, receive: Array) -> bool:
	if swap_problem(inv, give, receive.size()) != "":
		return false
	for it in give:
		inv.bag[inv.bag.find(it)] = null
	for it in receive:
		inv.bag[inv.bag.find(null)] = it
	inv.changed.emit()
	return true


## «Lain ha aceptado», «Cambió la oferta · 3», etc. `me` = mi id.
static func status_text(v: Dictionary, me: int, other_name: String) -> String:
	if v.is_empty():
		return ""
	var them := int(v["b"]) if int(v["a"]) == me else int(v["a"])
	var lock_left := float(v.get("lock", 0.0))
	if lock_left > 0.0 and bool(v.get("late", false)):
		return "La oferta ha cambiado. Mírala bien · %d" % ceili(lock_left)
	var mine_ok := bool(v["accepted"].get(me, false))
	var their_ok := bool(v["accepted"].get(them, false))
	if mine_ok and their_ok:
		return "Los dos habéis aceptado: cambiando…"
	if mine_ok:
		return "Has aceptado. Falta %s." % other_name
	if their_ok:
		return "%s ha aceptado. Faltas tú." % other_name
	if (v["offers"].get(me, []) as Array).is_empty() and (v["offers"].get(them, []) as Array).is_empty():
		return "Toca un objeto de tu bolsa para ofrecerlo."
	return "Cuando os guste a los dos, «Aceptar»."
