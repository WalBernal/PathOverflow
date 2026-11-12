class_name NetTrade
extends Node
## Darse objetos entre jugadores de la sesión (T270). Cuelga de NetSession, con nombre fijo.
##
## **Intercambio** (en un campamento): uno lo pide, el otro acepta, y se abre un trato que
## lleva el anfitrión (`TradeDeal`): cada uno dice qué ofrece, los dos aceptan y el
## anfitrión lo cierra **una sola vez**. Antes de cerrarlo pregunta a los dos juegos si
## siguen teniendo lo ofrecido y les cabe lo que llega; solo entonces manda el cambio.
## Cada jugador solo habla con el anfitrión, también cuando el trato es entre dos invitados.
##
## **Regalo** (en cualquier zona, también en combate): «tirar un objeto para Lain». Sale de
## mi bolsa, pasa por el anfitrión y cae en el suelo de Lain, en mi sitio. Si Lain ya no
## está o no está en mi zona, el anfitrión me lo devuelve.
##
## Los inventarios son de cada juego (cada partida guardada vive en su dispositivo): el
## anfitrión comprueba que lo ofrecido es un objeto de verdad que se puede dar y que el
## cambio pasa una vez, pero que el otro lo tenía de verdad solo lo sabe su propio juego.

## Alguien quiere intercambiar conmigo.
signal requested(from_id: int)
## Se abrió mi trato, o cambió.
signal updated(view: Dictionary)
## Mi trato se cerró sin cambio. `reason`: "cancel", "declined", "busy", "far", "left", "check", "timeout".
signal closed(reason: String, detail: String)
## El cambio se hizo: lo que di y lo que recibí (objetos ya en mi bolsa).
signal completed(gave: Array, got: Array)
## Un compañero dejó un objeto para mí en `pos`.
signal gift_received(from_id: int, item: Dictionary, pos: Vector2)
## El objeto que quise dejar vuelve a mí (el otro ya no estaba).
signal gift_returned(item: Dictionary, reason: String)

const ASK_TTL := 30.0
const CHECK_TTL := 6.0
## Regalos por jugador: como mucho `GIFT_BURST` en `GIFT_WINDOW` segundos.
const GIFT_BURST := 12
const GIFT_WINDOW := 10.0
const MESSAGES := {
	"cancel": "Intercambio cancelado.",
	"declined": "%s no quiere intercambiar ahora.",
	"busy": "%s está en otro intercambio.",
	"far": "Para intercambiar tenéis que estar los dos en el mismo campamento.",
	"left": "%s ya no está.",
	"check": "El intercambio no se hizo: %s",
	"timeout": "El intercambio no se hizo: uno de los dos juegos no contestó.",
}

var session: NetSession
var db: ItemDatabase
## Mi inventario: func() -> Inventory (lo pone el mundo; sin él no hay intercambios).
var inventory := Callable()
## ¿Es `zone` un campamento? func(zone: String) -> bool. Sin ella, cualquier zona vale.
var camp_check := Callable()

# --- Mi lado ---
## Mi trato a la vista ({} = ninguno) y lo que ofrezco (los objetos de mi bolsa).
var deal: Dictionary = {}
var my_offer: Array = []
## A quién le he pedido intercambiar y espero respuesta (0 = a nadie).
var asked := 0

# --- Anfitrión ---
var _deals := {}      # id de trato → TradeDeal
var _in_deal := {}    # id de jugador → id de trato
var _asks := {}       # a quién → {from, left}
var _checks := {}     # id de trato → {left, ok: {jugador: bool}}
var _next_id := 1
var _gifts := {}      # id de jugador → horas de sus últimos regalos
var _clock := 0.0


func _ready() -> void:
	session = get_parent() as NetSession
	process_mode = Node.PROCESS_MODE_ALWAYS
	if session:
		session.roster_changed.connect(_on_roster_changed)
		session.ended.connect(func(_reason: String) -> void: _reset())


func _me() -> int:
	return session.my_id() if session != null else 0


func _zone_of(id: int) -> String:
	if session == null or session.presence == null:
		return ""
	if id == _me():
		return String(session.presence._local.get("zone", ""))
	return String((session.presence.peers.get(id, {}) as Dictionary).get("zone", ""))


func _is_camp(zone: String) -> bool:
	return zone != "" and (not camp_check.is_valid() or bool(camp_check.call(zone)))


## ¿Podemos intercambiar ahora `id` y yo? (Los dos en el mismo campamento.)
func can_trade_with(id: int) -> bool:
	return session != null and session.active() and id != _me() and session.roster.has(id) \
		and _zone_of(id) == _zone_of(_me()) and _is_camp(_zone_of(id))


## ¿Está `id` en mi zona? (Para dejarle un objeto.)
func here(id: int) -> bool:
	return session != null and session.active() and id != _me() and session.roster.has(id) and _zone_of(id) != "" and _zone_of(id) == _zone_of(_me())


func in_deal() -> bool:
	return not deal.is_empty()


func partner() -> int:
	if deal.is_empty():
		return 0
	return int(deal["b"]) if int(deal["a"]) == _me() else int(deal["a"])


# --- Mi lado: pedir, ofrecer, aceptar ---

func request(to: int) -> void:
	if session == null or not session.active() or in_deal():
		return
	asked = to
	_up(&"_ask", [to])


func answer(from: int, yes: bool) -> void:
	if session != null and session.active():
		_up(&"_answer", [from, yes])


## Pone o quita un objeto de mi bolsa en mi oferta. Devuelve "" o por qué no se puede.
func toggle(item: Item) -> String:
	if not in_deal() or item == null:
		return ""
	if my_offer.has(item):
		my_offer.erase(item)
	else:
		var problem := TradeDeal.refusal(item)
		if problem != "":
			return problem
		if my_offer.size() >= TradeDeal.MAX_ITEMS:
			return "Como mucho %d objetos por intercambio." % TradeDeal.MAX_ITEMS
		my_offer.append(item)
	_send_offer()
	return ""


func _send_offer() -> void:
	var list: Array = []
	for it in my_offer:
		list.append(Item.serialize(it))
	_up(&"_offer", [var_to_bytes(list)])


func accept(on: bool) -> void:
	if in_deal():
		_up(&"_accept", [on, int(deal.get("rev", -1))])


func cancel() -> void:
	if in_deal() or asked != 0:
		asked = 0
		_up(&"_cancel", [])


## Deja `item` (ya fuera de mi bolsa) para el compañero `to`, en `pos`.
func give(to: int, item: Item, pos: Vector2) -> void:
	if session != null and session.active() and item != null:
		_up(&"_give", [to, var_to_bytes(Item.serialize(item)), pos])


## Del jugador al anfitrión (yo mismo, si lo soy).
func _up(method: StringName, args: Array) -> void:
	if session.is_host():
		callv("_h" + String(method), [1] + args)
	else:
		callv(&"rpc_id", [1, method] + args)


## Del anfitrión a un jugador (yo mismo, si es para mí).
func _down(peer: int, method: StringName, args: Array) -> void:
	if peer == 1:
		callv("_c" + String(method), args)
	elif session.roster.has(peer):
		callv(&"rpc_id", [peer, method] + args)


# --- Llegan al anfitrión ---

@rpc("any_peer", "call_remote", "reliable")
func _ask(to: int) -> void:
	if multiplayer.is_server():
		_h_ask(multiplayer.get_remote_sender_id(), to)


@rpc("any_peer", "call_remote", "reliable")
func _answer(from: int, yes: bool) -> void:
	if multiplayer.is_server():
		_h_answer(multiplayer.get_remote_sender_id(), from, yes)


@rpc("any_peer", "call_remote", "reliable")
func _offer(packed: PackedByteArray) -> void:
	if multiplayer.is_server():
		_h_offer(multiplayer.get_remote_sender_id(), packed)


@rpc("any_peer", "call_remote", "reliable")
func _accept(on: bool, seen: int) -> void:
	if multiplayer.is_server():
		_h_accept(multiplayer.get_remote_sender_id(), on, seen)


@rpc("any_peer", "call_remote", "reliable")
func _cancel() -> void:
	if multiplayer.is_server():
		_h_cancel(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func _checked(deal_id: int, problem: String) -> void:
	if multiplayer.is_server():
		_h_checked(multiplayer.get_remote_sender_id(), deal_id, problem)


@rpc("any_peer", "call_remote", "reliable")
func _give(to: int, packed: PackedByteArray, pos: Vector2) -> void:
	if multiplayer.is_server():
		_h_give(multiplayer.get_remote_sender_id(), to, packed, pos)


func _same_camp(x: int, y: int) -> bool:
	return _zone_of(x) != "" and _zone_of(x) == _zone_of(y) and _is_camp(_zone_of(x))


func _h_ask(from: int, to: int) -> void:
	if not session.roster.has(from) or not session.roster.has(to) or from == to:
		return
	if _in_deal.has(from):
		return
	if _in_deal.has(to) or _asks.has(to):
		_down(from, &"_closed", ["busy", ""])
		return
	if not _same_camp(from, to):
		_down(from, &"_closed", ["far", ""])
		return
	# Si él ya me lo había pedido a mí, es un sí.
	if _asks.has(from) and int(_asks[from]["from"]) == to:
		_h_answer(from, to, true)
		return
	for target in _asks.keys():   # una petición a la vez por jugador
		if int(_asks[target]["from"]) == from:
			_asks.erase(target)
	_asks[to] = {"from": from, "left": ASK_TTL}
	_down(to, &"_asked", [from])


func _h_answer(who: int, from: int, yes: bool) -> void:
	if not _asks.has(who) or int(_asks[who]["from"]) != from:
		return
	_asks.erase(who)
	if not yes:
		_down(from, &"_closed", ["declined", ""])
		return
	if not session.roster.has(from) or _in_deal.has(from) or _in_deal.has(who):
		_down(who, &"_closed", ["busy", ""])
		return
	if not _same_camp(from, who):
		for p in [from, who]:
			_down(p, &"_closed", ["far", ""])
		return
	var d := TradeDeal.new(_next_id, from, who)
	_next_id += 1
	_deals[d.id] = d
	_in_deal[from] = d.id
	_in_deal[who] = d.id
	_tell(d)


func _deal_of(who: int) -> TradeDeal:
	return _deals.get(int(_in_deal.get(who, 0)))


func _tell(d: TradeDeal) -> void:
	for p in [d.a, d.b]:
		_down(p, &"_state", [d.view()])


func _h_offer(who: int, packed: PackedByteArray) -> void:
	var d := _deal_of(who)
	if d == null or _checks.has(d.id) or packed.size() > TradeDeal.MAX_ITEM_BYTES * TradeDeal.MAX_ITEMS:
		return
	var raw: Variant = bytes_to_var(packed)
	if d.set_offer(who, TradeDeal.clean_items(raw, db)):
		_tell(d)


func _h_accept(who: int, on: bool, seen: int) -> void:
	var d := _deal_of(who)
	if d == null or _checks.has(d.id):
		return
	if not d.accept(who, on, seen):
		_down(who, &"_state", [d.view()])   # que vea cómo está de verdad
		return
	_tell(d)
	if d.done():
		# Antes de cerrar: ¿los dos juegos siguen teniendo lo suyo y les cabe lo que llega?
		_checks[d.id] = {"left": CHECK_TTL, "ok": {}}
		for p in [d.a, d.b]:
			_down(p, &"_check", [d.id, (d.offers[d.other(p)] as Array).size()])


func _h_checked(who: int, deal_id: int, problem: String) -> void:
	var d: TradeDeal = _deals.get(deal_id)
	if d == null or not d.has(who) or not _checks.has(deal_id):
		return
	if problem != "":
		_end(d, "check", problem.left(160))
		return
	var ok: Dictionary = _checks[deal_id]["ok"]
	ok[who] = true
	if ok.has(d.a) and ok.has(d.b):
		# El cambio, una sola vez: el trato se borra antes de mandarlo.
		_forget(d)
		for p in [d.a, d.b]:
			_down(p, &"_done", [d.id, var_to_bytes(d.offers[d.other(p)])])


func _h_cancel(who: int) -> void:
	for target in _asks.keys():
		if int(_asks[target]["from"]) == who:
			_asks.erase(target)
			_down(target, &"_closed", ["cancel", ""])
	var d := _deal_of(who)
	if d != null and not _checks.has(d.id):   # (a medio cerrar ya no se cancela)
		_end(d, "cancel", "")


func _forget(d: TradeDeal) -> void:
	_deals.erase(d.id)
	_checks.erase(d.id)
	_in_deal.erase(d.a)
	_in_deal.erase(d.b)


func _end(d: TradeDeal, reason: String, detail: String) -> void:
	_forget(d)
	for p in [d.a, d.b]:
		_down(p, &"_closed", [reason, detail])


func _h_give(from: int, to: int, packed: PackedByteArray, pos: Vector2) -> void:
	if not session.roster.has(from) or packed.size() > TradeDeal.MAX_ITEM_BYTES:
		return
	var raw: Variant = bytes_to_var(packed)
	var list := TradeDeal.clean_items([raw], db)
	if list.is_empty():
		return   # no era un objeto que se pueda dar: se pierde (un juego normal no lo manda)
	var times: Array = _gifts.get_or_add(from, [])
	while not times.is_empty() and _clock - float(times[0]) > GIFT_WINDOW:
		times.pop_front()
	var reason := ""
	if from == to or not session.roster.has(to):
		reason = "left"
	elif _zone_of(from) == "" or _zone_of(from) != _zone_of(to):
		reason = "far"
	elif times.size() >= GIFT_BURST or not pos.is_finite():
		reason = "busy"
	if reason != "":
		_down(from, &"_gift_back", [var_to_bytes(list[0]), reason])
		return
	times.append(_clock)
	_down(to, &"_gift", [from, var_to_bytes(list[0]), pos])


func _process(delta: float) -> void:
	_clock += delta
	if session == null or not session.is_host():
		return
	for target in _asks.keys():
		_asks[target]["left"] = float(_asks[target]["left"]) - delta
		if float(_asks[target]["left"]) <= 0.0:
			var from := int(_asks[target]["from"])
			_asks.erase(target)
			_down(from, &"_closed", ["declined", ""])
	for id in _deals.keys():
		var d: TradeDeal = _deals[id]
		var was := d.lock
		d.tick(delta)
		if was > 0.0 and d.lock <= 0.0:
			_tell(d)   # ya se puede aceptar
		if _checks.has(id):
			_checks[id]["left"] = float(_checks[id]["left"]) - delta
			if float(_checks[id]["left"]) <= 0.0:
				_end(d, "timeout", "")
		elif not _same_camp(d.a, d.b):
			_end(d, "far", "")


func _on_roster_changed() -> void:
	if session == null:
		return
	if not session.active():
		_reset()
		return
	if session.is_host():
		for target in _asks.keys():
			if not session.roster.has(target) or not session.roster.has(int(_asks[target]["from"])):
				var from := int(_asks[target]["from"])
				_asks.erase(target)
				_down(from, &"_closed", ["left", ""])
		for id in _deals.keys():
			var d: TradeDeal = _deals[id]
			if not session.roster.has(d.a) or not session.roster.has(d.b):
				_end(d, "left", "")
	if asked != 0 and not session.roster.has(asked):
		asked = 0


func _reset() -> void:
	_deals = {}
	_in_deal = {}
	_asks = {}
	_checks = {}
	_gifts = {}
	asked = 0
	if in_deal():
		deal = {}
		my_offer = []
		closed.emit("left", "")


# --- Llegan del anfitrión ---

@rpc("authority", "call_remote", "reliable")
func _asked(from: int) -> void:
	_c_asked(from)


@rpc("authority", "call_remote", "reliable")
func _state(view: Dictionary) -> void:
	_c_state(view)


@rpc("authority", "call_remote", "reliable")
func _closed(reason: String, detail: String) -> void:
	_c_closed(reason, detail)


@rpc("authority", "call_remote", "reliable")
func _check(deal_id: int, incoming: int) -> void:
	_c_check(deal_id, incoming)


@rpc("authority", "call_remote", "reliable")
func _done(deal_id: int, packed: PackedByteArray) -> void:
	_c_done(deal_id, packed)


@rpc("authority", "call_remote", "reliable")
func _gift(from: int, packed: PackedByteArray, pos: Vector2) -> void:
	_c_gift(from, packed, pos)


@rpc("authority", "call_remote", "reliable")
func _gift_back(packed: PackedByteArray, reason: String) -> void:
	_c_gift_back(packed, reason)


func _c_asked(from: int) -> void:
	if session.roster.has(from) and not in_deal():
		requested.emit(from)
	else:
		answer(from, false)


func _c_state(raw: Dictionary) -> void:
	var view := TradeDeal.clean_view(raw)
	if view.is_empty() or (int(view["a"]) != _me() and int(view["b"]) != _me()):
		return
	if deal.is_empty() or int(deal.get("id", 0)) != int(view["id"]):
		my_offer = []
	asked = 0
	deal = view
	updated.emit(view)


func _c_closed(reason: String, detail: String) -> void:
	asked = 0
	deal = {}
	my_offer = []
	closed.emit(reason if MESSAGES.has(reason) else "cancel", detail.left(160))


func _inventory() -> Inventory:
	return inventory.call() as Inventory if inventory.is_valid() else null


func _c_check(deal_id: int, incoming: int) -> void:
	if deal.is_empty() or int(deal["id"]) != deal_id:
		_up(&"_checked", [deal_id, "ese intercambio ya no existe."])
		return
	_up(&"_checked", [deal_id, TradeDeal.swap_problem(_inventory(), my_offer, clampi(incoming, 0, TradeDeal.MAX_ITEMS))])


func _c_done(deal_id: int, packed: PackedByteArray) -> void:
	if deal.is_empty() or int(deal["id"]) != deal_id or packed.size() > TradeDeal.MAX_ITEM_BYTES * TradeDeal.MAX_ITEMS:
		return   # (un cambio que no es el mío, o repetido: mi trato ya se cerró con el primero)
	var got: Array = []
	for d in TradeDeal.clean_items(bytes_to_var(packed)):
		var item := Item.from_dict(d, db) if db != null else null
		if item != null:
			got.append(item)
	var gave := my_offer.duplicate()
	deal = {}
	my_offer = []
	if TradeDeal.swap(_inventory(), gave, got):
		completed.emit(gave, got)
	else:
		closed.emit("check", "tu bolsa cambió en el último momento.")


func _c_gift(from: int, packed: PackedByteArray, pos: Vector2) -> void:
	if packed.size() > TradeDeal.MAX_ITEM_BYTES or not pos.is_finite():
		return
	var list := TradeDeal.clean_items([bytes_to_var(packed)])
	if not list.is_empty():
		gift_received.emit(from, list[0], pos)


func _c_gift_back(packed: PackedByteArray, reason: String) -> void:
	if packed.size() > TradeDeal.MAX_ITEM_BYTES:
		return
	var list := TradeDeal.clean_items([bytes_to_var(packed)])
	if not list.is_empty():
		gift_returned.emit(list[0], reason.left(16))


## El texto de por qué se cerró un trato.
static func closed_text(reason: String, detail: String, other_name: String) -> String:
	var text := String(MESSAGES.get(reason, MESSAGES["cancel"]))
	if reason == "check":
		return text % (detail if detail != "" else "a uno de los dos le faltaba algo.")
	return text % other_name if text.contains("%s") else text
