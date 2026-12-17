class_name ClassroomKit
## Equipo del «Reto de Aula» (T322): lo que promete su ventana. Todas las ranuras con equipo
## raro que el personaje puede llevar, y cada placa (barra y bolsa) con RAM que le sirve.

## De qué va cada clase: la ropa que se prueba primero.
const ARMOUR_BY_CLASS := {
	"guerrero": "str_armour", "duelista": "dex_armour", "exploradora": "dex_armour", "hacker": "dex_armour",
	"hechicero": "int_armour", "templario": "str_armour", "full_stack": "int_armour",
}
const TRIES := 12


## Rellena las ranuras vacías y las placas. El arma va aparte: es la inicial de la clase, en raro.
static func fill(c: CharacterData, items: ItemDatabase, level: int, gen: ItemGenerator) -> void:
	for slot in Inventory.EQUIP_SLOTS:
		if c.inventory.equipped(slot) == null:
			var item := _gear(c, items, level, gen, "ring" if slot.begins_with("ring") else slot)
			if item != null:
				c.inventory.set_equipped(slot, item)
				c.recalculate()   # sus atributos cuentan para lo siguiente
	for board in c.inventory.boards + c.inventory.bag:
		if board is Motherboard:
			_fill_ram(board, items, level)


## Una pieza rara para la ranura que el personaje pueda llevar; primero, las de su estilo.
static func _gear(c: CharacterData, items: ItemDatabase, level: int, gen: ItemGenerator, slot: String) -> Item:
	var style := String(ARMOUR_BY_CLASS.get(String(c.class_def.get("id", "")), "str_armour"))
	var bases: Array = items.bases.values().filter(func(b: Dictionary) -> bool:
		return b["slot"] == slot and int(b.get("level", 1)) <= level)
	bases.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var mine_a: bool = a["tags"].has(style)
		var mine_b: bool = b["tags"].has(style)
		return mine_a if mine_a != mine_b else int(a["level"]) > int(b["level"]))
	for base in bases:
		for k in TRIES:
			var item := gen.generate(level, Rarity.Item.RARE, String(base["id"]))
			if c.can_equip(item):
				return item
	return null


## RAM distinta en cada ranura libre: de su generación, de nivel alcanzable y que haga algo en esa habilidad.
## Primero las sencillas; las de activación nunca (la habilidad dejaría de responder a su tecla).
static func _fill_ram(board: Motherboard, items: ItemDatabase, level: int) -> void:
	var families := {}
	for r in board.rams:
		if r != null:
			families[(r as RamModule).family()] = true
	var defs: Array = items.skills.rams.values().filter(func(d: Dictionary) -> bool: return not d.get("special", {}).has("trigger"))
	defs = defs.filter(func(d: Dictionary) -> bool: return d.get("special", {}).is_empty()) + defs.filter(func(d: Dictionary) -> bool: return not d.get("special", {}).is_empty())
	for i in board.slots.size():
		if board.rams[i] != null:
			continue
		for def: Dictionary in defs:
			if String(def.get("generation", "")) != String(board.slots[i]) or int(def.get("min_level", 1)) > level:
				continue
			var ram := RamModule.new(def, level)
			if families.has(ram.family()) or not ram.supports(board.skill_def) or board.install(ram, i) != "":
				continue
			families[ram.family()] = true
			break
