class_name DeathDump
## Texto de la pantalla de muerte (T168 + T295 Post-Mortem real): volcado de error
## con la excepción, el golpe letal real, el historial reciente de impactos y un
## diagnóstico accionable (resistencias, DoT, poción sin usar o golpe masivo) sin
## perder el sarcasmo de ingeniería. BBCode para el RichTextLabel de GameUI.

const TYPE_NAMES := {
	"physical": "Físico",
	"fire": "Fuego",
	"cold": "Frío",
	"lightning": "Rayo",
	"chaos": "Caos",
}

const TYPE_COLORS := {
	"physical": "#e6edf3",
	"fire": "#ff8a4c",
	"cold": "#7fd4ff",
	"lightning": "#ffe066",
	"chaos": "#c586ff",
}


## Diagnóstico accionable a partir del historial de daño y estado del personaje (T295).
static func diagnose(context: Dictionary, level: int = 1) -> String:
	var log_arr: Array = context.get("log", [])
	if log_arr.is_empty():
		return "en tu_decision_de_ir_sin_resistencias()  (???)"
	var lethal: Dictionary = log_arr[log_arr.size() - 1]
	var dt := String(lethal.get("damage_type", "physical"))
	var res_map: Dictionary = context.get("res", {})
	var max_hp := maxf(1.0, float(context.get("max_life", 0.0)))
	var dmg := float(lethal.get("amount", 0.0))
	var unused_flask := bool(context.get("unused_life_flask", false))

	# 1. Daño elemental / caos con resistencia insuficiente (< 40 %).
	if dt in ["fire", "cold", "lightning", "chaos"] and res_map.has(dt):
		var rv := int(round(float(res_map[dt])))
		var target := 20 if dt == "chaos" else 40
		if rv < target:
			return "Tu resistencia a %s está en %d%% (recomendado ≥ %d%%). Busca anillos, armadura o pasivas." % [
				TYPE_NAMES.get(dt, dt), rv, target]
	# 2. Muerte por daño prolongado (sangrado, veneno, quemadura, charco).
	if bool(lethal.get("is_dot", false)):
		return "Te remató daño prolongado (%s). Sal de los charcos y lleva resistencias o regeneración." % TYPE_NAMES.get(dt, dt)
	# 3. Poción de vida con cargas disponibles sin beber.
	if unused_flask:
		return "Moriste con cargas de poción de vida sin usar. Como no guardar antes de un pantallazo azul."
	# 4. Golpe masivo / burst (>= 45 % de la vida máxima).
	if max_hp > 1.0 and dmg >= max_hp * 0.45:
		var pct := mini(100, int(round(dmg / max_hp * 100.0)))
		return "Golpe masivo (%d%% de tu vida). Esquiva los ataques pesados y suma Vida o Armadura." % pct
	# 5. Vida muy baja para el nivel actual.
	if max_hp > 1.0 and level >= 5 and max_hp < 80.0 + float(level) * 14.0:
		return "Vida máxima justa (%d) para nivel %d. Prioriza nodos de Vida en el árbol." % [int(round(max_hp)), level]
	return "Revisa tu posicionamiento, guarda una carga de esquiva y revisa tus resistencias."


static func text(zone_name: String, level: int, touch: bool, context: Dictionary = {}) -> String:
	var muted := UiStyle.MUTED_HEX
	var zone_str := zone_name if zone_name != "" else "zona desconocida"
	var log_arr: Array = context.get("log", [])
	var lines := PackedStringArray([
		"[color=#f85149][b]FATAL[/b] ProcesoTerminado: integridad = 0[/color]",
	])
	if log_arr.is_empty():
		lines.append("[color=#%s]  en Player.take_damage()  (player.gd)[/color]" % muted)
		lines.append("[color=#%s]  en Enemy.attack()  (%s)[/color]" % [muted, zone_str])
		lines.append("[color=#%s]  en tu_decision_de_ir_sin_resistencias()  (???)[/color]" % muted)
	else:
		var lethal: Dictionary = log_arr[log_arr.size() - 1]
		var src := String(lethal.get("source", "Enemigo"))
		var aff: Array = lethal.get("affixes", [])
		var aff_txt := (" [%s]" % ", ".join(PackedStringArray(aff.slice(0, 2)))) if not aff.is_empty() else ""
		var dt := String(lethal.get("damage_type", "physical"))
		var dt_name := String(TYPE_NAMES.get(dt, dt))
		var dt_col := String(TYPE_COLORS.get(dt, "#e6edf3"))
		var tags := ""
		if bool(lethal.get("is_crit", false)):
			tags += " · CRÍTICO"
		if bool(lethal.get("is_dot", false)):
			tags += " · DoT"
		lines.append("[color=#%s]  golpe letal: [b][color=#e6edf3]%s[/color][/b]%s  [color=%s]-%d %s%s[/color][/color]" % [
			muted, src, aff_txt, dt_col, maxi(1, int(round(float(lethal.get("amount", 0.0))))), dt_name, tags])
		lines.append("[color=#%s]  en Zone.%s  (nivel %d)[/color]" % [muted, zone_str, level])
		# Historial breve de hasta 3 impactos anteriores al letal.
		var prev_count := mini(3, log_arr.size() - 1)
		if prev_count > 0:
			var prev_parts := PackedStringArray()
			for idx in range(log_arr.size() - 1 - prev_count, log_arr.size() - 1):
				var e: Dictionary = log_arr[idx]
				var edt := String(TYPE_NAMES.get(String(e.get("damage_type", "physical")), "Físico"))
				prev_parts.append("%s (-%d %s)" % [String(e.get("source", "Enemigo")), maxi(1, int(round(float(e.get("amount", 0.0))))), edt])
			lines.append("[color=#%s]  previos: %s[/color]" % [muted, " → ".join(prev_parts)])
		lines.append("")
		lines.append("[color=#ffd84a][b]POST-MORTEM:[/b] %s[/color]" % diagnose(context, level))
	lines.append("")
	lines.append("[color=#%s]nivel %d · core dumped · las partidas siguen a salvo[/color]" % [muted, level])
	if not touch:
		lines.append("")
		lines.append("[color=#%s]> pulsa R para reaparecer en el campamento_[/color]" % UiStyle.ACCENT_HEX)
	return "\n".join(lines)
