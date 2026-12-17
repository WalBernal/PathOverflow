class_name EffectInfo
## Cómo se enseña en el HUD un efecto temporal del personaje (CharacterData.timed_effects): nombre,
## descripción y con qué se dibuja: `skill` (definición), `flask` (icono) o `color` (marca de color).
## Antes, lo que no era poción ni habilidad salía con el icono «?» (T322).

## A partir de aquí no es un tiempo: es un efecto que se quita a mano (set_timed_effect).
const PERMANENT := 1.0e6
const UNKNOWN_COLOR := "8a94a6"


## {} si no va en la barra de estados: auras y gólems (en los recuadros de activos), acompañante
## (lo ves caminar a tu lado) e incidente (lo dice su entrada).
static func describe(id: String, items: ItemDatabase) -> Dictionary:
	var kind := id.get_slice(":", 0)
	var rest := id.trim_prefix(kind + ":")
	match kind:
		"aura", "golem", "companion", "incident":
			return {}
		"shrine":
			var shrine: Dictionary = ZoneEvents.SHRINES.get(rest, {})
			return {"name": shrine.get("name", "Santuario"), "color": shrine.get("color", UNKNOWN_COLOR), "desc": shrine.get("text", "")}
		"hot_cache":
			var tile: Dictionary = ZoneEvents.HOT_CACHE_BUFFS.get(rest, {})
			return {"name": tile.get("name", "Caché caliente"), "color": tile.get("color", UNKNOWN_COLOR), "desc": tile.get("text", "")}
		"racha":
			return {"name": "Racha", "color": "ffd84a", "desc": "Más velocidad de movimiento mientras no pares de eliminar enemigos."}
		"camp":
			return {"name": "Señal fuerte", "skill": items.skills.skills.get("hiperthreading", {}),
				"desc": "+15 % de daño y +5 % de velocidad de movimiento."}
		"asc":
			return {"name": "Sprint", "skill": items.skills.skills.get("hiperthreading", {}),
				"desc": "+30 % de velocidad de movimiento y de ataque."}
		"skill":
			var skill: Dictionary = items.skills.skills.get(rest, {})
			if not skill.is_empty():
				return {"name": skill.get("name", "Efecto"), "skill": skill, "desc": skill.get("description", "")}
		"flask":
			var flask: Dictionary = items.flasks.get(rest, {})
			if not flask.is_empty():
				return {"name": flask.get("name", rest), "flask": flask.get("icon", rest), "desc": flask.get("description", "")}
	return {"name": "Efecto", "color": UNKNOWN_COLOR, "desc": ""}


static func is_permanent(effect: Dictionary) -> bool:
	return float(effect.get("time_left", 0.0)) >= PERMANENT
