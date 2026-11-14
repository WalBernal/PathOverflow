extends RefCounted
## «Es mejor» (T290): ¿mejora este objeto lo que llevas puesto? Usa las mismas cifras que la
## comparación del detalle del objeto (CharacterData.summary y preview_equip) y las resume en
## una nota: cada cifra cuenta por lo que cambia en proporción, con su peso.

## Peso de cada cifra del resumen y sobre qué se mide su cambio (como mínimo).
const WEIGHTS := {
	"DPS del ataque": [2.0, 1.0], "Vida": [1.5, 1.0], "Escudo de energía": [1.0, 40.0], "Maná": [0.3, 1.0],
	"Armadura": [0.5, 50.0], "Evasión": [0.5, 50.0], "Res. al fuego": [0.3, 75.0], "Res. al frío": [0.3, 75.0],
	"Res. al rayo": [0.3, 75.0], "Res. al caos": [0.3, 75.0], "Velocidad de movimiento": [0.5, 100.0],
}
## Nota mínima para decir «es mejor» (un 2 % de DPS son 0,04; un 3 % de vida, 0,045).
const BETTER := 0.03


## {better, slot, score, lines}: `slot` es dónde iría (el anillo que más gana), `lines` las dos
## cifras que más cambian («+12 Vida»). Sin objeto, sin poder llevarlo o si ya lo llevas: no es mejor.
static func evaluate(item: Item, character: CharacterData) -> Dictionary:
	var out := {"better": false, "slot": "", "score": 0.0, "lines": PackedStringArray()}
	if item == null or character == null or not item.is_equipment() or not character.can_equip(item) \
			or character.inventory.equipment.values().has(item):
		return out
	var before := character.summary()
	var best_score := -INF
	for slot in ItemTooltip.compare_slots(item, character):
		var after := character.preview_equip(item, slot)
		var score := 0.0
		var parts: Array = []
		for key in before:
			var delta: float = float(after[key]) - float(before[key])
			if absf(delta) < 0.05:
				continue
			var w: Array = WEIGHTS.get(key, [0.2, 50.0])
			var part := float(w[0]) * delta / maxf(absf(float(before[key])), float(w[1]))
			score += part
			parts.append([absf(part), "%s%d %s" % ["+" if delta > 0.0 else "-", maxi(1, roundi(absf(delta))), key]])
		if score > best_score:
			best_score = score
			parts.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) > float(b[0]))
			var lines := PackedStringArray()
			for p in parts.slice(0, 2):
				lines.append(String(p[1]))
			out = {"better": score > BETTER, "slot": slot, "score": score, "lines": lines}
	return out


## Lo equipa desde la bolsa en `slot`; lo que hubiera ahí pasa a su hueco. false si ya no está en la bolsa.
static func equip(item: Item, character: CharacterData, slot: String) -> bool:
	var inv := character.inventory
	var index := inv.bag.find(item)
	if index == -1 or not character.can_equip(item):
		return false
	inv.bag[index] = inv.equipment.get(slot)
	inv.set_equipped(slot, item)
	SoundMap.play_equip(item)
	return true
