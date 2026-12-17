class_name EnemyManager
extends Node2D
## Simula y dibuja a TODOS los enemigos desde un solo nodo: datos en arrays
## empaquetados (estilo orientado a datos) y un MultiMesh que los pinta en una
## sola llamada. Un nodo con física por enemigo no escala igual en GDScript
## cuando hay cientos en pantalla, que es lo normal en un ARPG tipo PoE.
##
## Los sprites salen de un atlas animado por un shader (enemy_sprite.gdshader):
## fotograma, volteo, contorno de rareza y destello de daño van por instancia.
##
## Si el benchmark se queda corto, este es el archivo a portar a C# o a
## GDExtension (C++): la interfaz pública no tendría que cambiar.

signal enemy_killed(rarity: Rarity.Enemy, experience: int, position: Vector2, type_id: String)
## Un golpe a un enemigo inmune (para el aviso "INMUNE").
signal immune_hit(position: Vector2)
## Un golpe tuyo (o de tus aliados) fue crítico: cargas de Overclock.
signal crit_dealt
## Un jefe cruza el umbral de una fase: (id, nombre de la fase, texto, color).
signal phase_started(id: int, phase_name: String, text: String, color: Color)

const TYPES_PATH := "res://data/enemies.json"
const ATLAS := preload("res://assets/sprites/enemies/enemies.png")
const SPRITE_SHADER := preload("res://assets/shaders/enemy_sprite.gdshader")
const ATLAS_FRAMES := 4
## Tamaño del sprite respecto al diámetro de colisión.
const SPRITE_SCALE := 2.24
## Lado mínimo del dibujo de un enemigo (T157): los más chicos (enjambres, procesos
## pequeños) no bajan de aquí aunque su radio de choque sea menor.
const MIN_DRAW_SIZE := 40.0
const BASE_LIFE := 40.0
const BASE_DAMAGE := 7.0
const BASE_EXPERIENCE := 6.0
const ATTACK_INTERVAL := 1.2
## Más lejos que esto del jugador, los enemigos se quedan quietos.
const AGGRO_RANGE := 850.0
const FLASH_TIME := 0.12
const GRID_CELL := 48.0
## Dibujo: margen fuera de cámara que aún se dibuja, y cuántos enemigos en
## pantalla puede haber antes de pasar a los efectos de estados simplificados.
const CULL_MARGIN := 120.0
## Probabilidad de que una élite con dos afijos salga con una combinación con nombre.
const COMBO_CHANCE := 0.25
## Animación de ataque: duración de la embestida y cuánto avanza (px).
const LUNGE_TIME := 0.16
const LUNGE_DISTANCE := 9.0
## Retroceso máximo (px/s) y lo rápido que se frena (por segundo).
const KNOCK_SPEED := 320.0
const KNOCK_DECAY := 12.0
## Golpe pesado de raros y únicos sin ataque propio: telegrafiado en el suelo.
const HEAVY_WINDUP := 0.8
const HEAVY_COOLDOWN := 5.5
const HEAVY_RADIUS := 105.0
const HEAVY_DAMAGE := 2.4
## Segundos que se ve la frase de un raro al verte.
const QUOTE_TIME := 3.5
## Roles dentro de las manadas (traits["role"]):
##   tank: protege a los de alrededor (reciben ROLE_TANK_REDUCTION menos de daño).
##   healer: se queda atrás y cura a los heridos cercanos cada pocos segundos.
##   sniper: se aleja y dispara un tiro avisado con una línea roja, muy fuerte.
##   swarm: rápidos y frágiles; te rodean por los lados.
const ROLES := ["tank", "healer", "sniper", "swarm"]
const ROLE_NAMES := {"tank": "Guardián", "healer": "Sanador", "sniper": "Francotirador", "swarm": "Enjambre"}
const ROLE_COLORS := {"tank": Color("7fb8e0"), "healer": Color("6fd36b"), "sniper": Color("ff6a50"), "swarm": Color("e8d070")}
const ROLE_TANK_RADIUS := 170.0
const ROLE_TANK_REDUCTION := 0.4
const ROLE_HEAL_RADIUS := 260.0
const ROLE_HEAL_INTERVAL := 3.0
const ROLE_HEAL_FRACTION := 0.12
const ROLE_SNIPE_WINDUP := 1.1
const ROLE_SNIPE_COOLDOWN := 4.0
const ROLE_SNIPE_RANGE := 760.0
const ROLE_SNIPE_DAMAGE := 2.6
const ROLE_KEEP := {"healer": 330.0, "sniper": 470.0}
## Posiciones de los guardianes en este fotograma (para la reducción de daño).
var _tank_spots := PackedVector2Array()
## Ataques a distancia: al soltarlos el enemigo retrocede en vez de embestir.
const RECOIL_ATTACKS := ["ranged", "lob_pool", "seeker", "summon"]
const FX_DETAIL_LIMIT := 60
## Superconductor (helado + rayo): % del golpe de cada arco, cuántos y su alcance.
const SUPERCONDUCTOR_DAMAGE := 0.4
const SUPERCONDUCTOR_TARGETS := 2
const SUPERCONDUCTOR_RANGE := 180.0
const RADIUS_BY_RARITY := {
	Rarity.Enemy.NORMAL: 11.0,
	Rarity.Enemy.SPECIAL: 14.0,
	Rarity.Enemy.ELITE: 18.0,
	Rarity.Enemy.UNIQUE: 30.0,
}
const SPEED_BY_RARITY := {
	Rarity.Enemy.NORMAL: 135.0,
	Rarity.Enemy.SPECIAL: 145.0,
	Rarity.Enemy.ELITE: 125.0,
	Rarity.Enemy.UNIQUE: 105.0,
}
## Nombres de los raros: un fallo (con su género) y un dueño o un epíteto
## ("Excepción no controlada de Juan", "Null Pointer el Breve").
const RARE_BUGS := [["Excepción no controlada", "f"], ["Null Pointer", "m"], ["Segfault", "m"], ["Fuga de memoria", "f"],
	["Race condition", "f"], ["Deadlock", "m"], ["Off-by-one", "m"], ["Proceso zombi", "m"], ["Hilo bloqueante", "m"],
	["Cron huérfano", "m"], ["Merge conflict", "m"], ["Warning ignorado", "m"], ["Consulta N+1", "f"], ["Variable global", "f"],
	["Excepción silenciada", "f"], ["Timeout", "m"]]
const RARE_OWNERS := ["de Juan", "de Marta", "del becario", "de la última release", "del viernes", "de las 3 AM",
	"de producción", "del código legacy", "del jefe", "de Stack Overflow", "del cliente", "de nadie"]
const RARE_EPITHETS := [["el Breve", "la Breve"], ["el Recursivo", "la Recursiva"], ["el Inmortal", "la Inmortal"],
	["el Indocumentado", "la Indocumentada"], ["el Intermitente", "la Intermitente"], ["el Deprecado", "la Deprecada"],
	["el Sin Tests", "la Sin Tests"], ["el Hardcodeado", "la Hardcodeada"], ["el Irreproducible", "la Irreproducible"],
	["el Heredado", "la Heredada"]]
## Lo que dicen los raros al verte por primera vez.
const RARE_QUOTES := ["¡Funciona en mi máquina!", "No soy un bug, soy una feature.", "¿Has probado a reiniciarme?",
	"Compilé sin warnings. Sin ninguno.", "Nadie lee los logs.", "¡Tus tests no me encontrarán!",
	"Me cerraron como «no se puede reproducir».", "Llevo aquí desde la versión 0.1.", "TODO: borrarte.",
	"git blame dirá que fuiste tú.", "Solo pasa en producción.", "Me arreglaron con un try vacío.",
	"¿Code review? Qué es eso.", "Un hotfix más y me voy. Mentira.", "Tu deploy es mío."]
const UNIQUE_NAMES := [
	"El Arquitecto del Monolito",
	"El Backlog Infinito",
	"El Product Owner Sin Rostro",
	"La Reunión Que Pudo Ser Un Email",
]

static var _types: Array = []
static var _affixes: Dictionary = {}
## Tipos de daño con resistencia, y el tipo de daño de cada estado (para su daño por segundo).
const RESIST_TYPES := ["physical", "fire", "cold", "lightning", "chaos"]
const AILMENT_ELEMENT := {"burn": "fire", "poison": "chaos", "bleed": "physical"}
const RESIST_CAP := 90.0

## El jugador de este equipo (el local): el de la cámara y, jugando solo, el único.
var player: Player:
	set(value):
		if player != null and player != value:
			players.erase(player)
		player = value
		if value != null and not players.has(value):
			players.push_front(value)
## Todos los jugadores de la partida (T255), el local primero. Jugando solo, uno: y entonces
## todo lo de abajo se comporta exactamente como cuando solo existía `player`.
var players: Array[Player] = []
## Quién está pegando ahora mismo (lo pone quien lanza el golpe; sin poner, el local): el
## enemigo recuerda a quien le pegó, y el daño reflejado y el empujón salen de él.
var attacker: Player
## Cada cuánto se replantea un enemigo a quién persigue (no cambia a cada fotograma).
const RETARGET_TIME := 0.8
## Para dejar a su objetivo, otro tiene que estar a menos de esta fracción de distancia.
const KEEP_WEIGHT := 0.7
## Quien le pegó hace poco «está más cerca» durante un rato.
const GRUDGE_TIME := 5.0
const GRUDGE_WEIGHT := 0.55
var _clock := 0.0
var _solo: Array[Player] = []


## Otro jugador entra en la partida (el local entra solo al asignar `player`).
func add_player(p: Player) -> void:
	if p != null and not players.has(p):
		players.append(p)


func remove_player(p: Player) -> void:
	if p != player:
		players.erase(p)


## Los jugadores a los que se puede hacer daño ahora (vivos).
func foes() -> Array[Player]:
	if players.size() <= 1:
		_solo.clear()
		if not players.is_empty() and is_instance_valid(players[0]) and players[0].is_alive():
			_solo.append(players[0])
		return _solo
	var out: Array[Player] = []
	for p in players:
		if is_instance_valid(p) and p.is_alive():
			out.append(p)
	return out


func _huntable(p: Player) -> bool:
	return p.is_alive() and not is_in_safe_zone(p.global_position)


func _player_by_id(instance_id: int) -> Player:
	if instance_id != 0:
		for p in players:
			if is_instance_valid(p) and p.get_instance_id() == instance_id:
				return p
	return null


## El jugador más cercano a `pos` de los que se pueden perseguir (si no hay, el local).
func nearest_player(pos: Vector2) -> Player:
	if players.size() <= 1:
		return player
	var best: Player = player
	var best_d := INF
	for p in players:
		if is_instance_valid(p) and _huntable(p):
			var d := pos.distance_squared_to(p.global_position)
			if d < best_d:
				best_d = d
				best = p
	return best


## A quién persigue el enemigo `i`. Con un jugador, él. Con varios: el más cercano, pero
## se queda con su objetivo un rato y hasta que otro esté claramente más cerca, y quien le
## acaba de pegar pesa más (memoria de agresor).
func target_of(i: int) -> Player:
	if players.size() <= 1:
		return player
	var tr: Dictionary = traits[i]
	var cur := _player_by_id(int(tr.get("foe", 0)))
	if cur != null and _clock < float(tr.get("foe_until", 0.0)) and _huntable(cur):
		return cur
	var grudge := int(tr.get("grudge", 0)) if _clock < float(tr.get("grudge_until", 0.0)) else 0
	var pos := positions[i]
	var best: Player = null
	var best_d := INF
	for p in players:
		if not is_instance_valid(p) or not _huntable(p):
			continue
		var d := pos.distance_to(p.global_position)
		if p.get_instance_id() == grudge:
			d *= GRUDGE_WEIGHT
		if p == cur:
			d *= KEEP_WEIGHT
		if d < best_d:
			best_d = d
			best = p
	if best == null:
		best = cur if cur != null else player   # nadie a tiro: se queda con el que tenía
	tr["foe"] = best.get_instance_id() if best != null else 0
	tr["foe_until"] = _clock + RETARGET_TIME + float(ids[i] % 5) * 0.06   # (escalonado: no todos a la vez)
	return best


## Aliados y campos de aura de cada controlador de habilidades (T256): con uno, los suyos
## tal cual; con varios, `allies` y `aura_fields` son la suma de los de todos.
var _ally_sets := {}
var _field_sets := {}


func set_allies(owner: Object, list: Array) -> void:
	var key := owner.get_instance_id()
	_ally_sets[key] = list
	if _ally_sets.size() == 1:
		allies = list
		return
	var all: Array = []
	for k in _ally_sets:
		all.append_array(_ally_sets[k])
	allies = all


func set_aura_fields(owner: Object, list: Array[Dictionary]) -> void:
	var key := owner.get_instance_id()
	_field_sets[key] = list
	if _field_sets.size() == 1:
		aura_fields = list
		return
	var all: Array[Dictionary] = []
	for k in _field_sets:
		all.append_array(_field_sets[k])
	aura_fields = all


## Un controlador se va (su jugador salió): sus aliados y sus campos dejan de contar.
func drop_owner(owner: Object) -> void:
	var key := owner.get_instance_id()
	if _ally_sets.erase(key):
		var all: Array = []
		for k in _ally_sets:
			all.append_array(_ally_sets[k])
		allies = all
	if _field_sets.erase(key):
		var fields: Array[Dictionary] = []
		for k in _field_sets:
			fields.append_array(_field_sets[k])
		aura_fields = fields


## Quién mató al último enemigo que murió (T256): quien pegaba en ese momento o, si murió
## de un daño en el tiempo, quien le pegó por última vez. Jugando solo, el jugador.
var last_killer: Player


func killer_of(i: int) -> Player:
	if attacker != null and is_instance_valid(attacker):
		return attacker
	if players.size() > 1:
		var who := _player_by_id(int((traits[i] as Dictionary).get("grudge", 0)))
		if who != null:
			return who
	return player


## Vida de más de los enemigos que nazcan, por jugar en grupo (T259: PartyMember.life_mult).
var party_life_mult := 1.0


## Cuántos enemigos persiguen a cada jugador ahora: {jugador: cuántos}.
func targets_count() -> Dictionary:
	var out := {}
	for p in players:
		out[p] = 0
	for i in positions.size():
		var t := target_of(i)
		if t != null:
			out[t] = int(out.get(t, 0)) + 1
	return out


## Nivel de zona: escala vida, daño y experiencia.
var area_level := 1
## Zona segura (campamento): los enemigos no entran ni persiguen dentro.
var safe_center := Vector2.ZERO
var safe_radius := 0.0
## Daño total del último golpe (para el robo de vida).
var last_damage_dealt := 0.0
## Daño total hecho a los enemigos (golpes y degenerativos) y segundos con daño
## reciente: la telemetría local los usa para el DPS de cada zona (Telemetry).
var damage_total := 0.0
var combat_time := 0.0
var _hurt_recently := 0.0
## Obstáculos de la zona (x, y, radio) y límites del mapa: los enemigos no los atraviesan.
var obstacles: Array[Vector3] = []
var bounds := Rect2(-1e6, -1e6, 2e6, 2e6)
## Opcional: (pos, radio) -> pos dentro de los bordes irregulares de la zona.
var walk_clamp: Callable
## Durante las escenas todo se congela (ni se mueven, ni atacan, ni disparan).
var frozen := false
## Distancia a la que despiertan (cada zona puede cambiarla: el tutorial la acorta).
var aggro_range := AGGRO_RANGE
## Caché Fría (piedra angular; la pone SkillController): el primer golpe a cada enemigo
## hace el doble y los siguientes menos. `_cache_hit` = ids ya golpeados.
var cold_cache := false
var _cache_hit := {}
## Golpes de este fotograma para los números de daño (T97): [pos, daño, crítico, id].
## Los consume DamageNumbers; sin él, se quedan en 200 y no crecen más.
var number_events: Array = []
## Avisos de combos elementales y de estados (Bloque 1: Rotura, Sobrecarga, Choque térmico, Superconductor).
## Cada entrada: [pos, text, color]; los lee y limpia DamageNumbers.
var callout_events: Array = []
var _last_callout_at := {}   # texto -> reloj, para no saturar con multitudes

var ids := PackedInt32Array()
var positions := PackedVector2Array()
var lives := PackedFloat32Array()
var max_lives := PackedFloat32Array()
var damages := PackedFloat32Array()
var speeds := PackedFloat32Array()
var radii := PackedFloat32Array()
var cooldowns := PackedFloat32Array()
var rarities := PackedInt32Array()
var types := PackedInt32Array()
var facings := PackedFloat32Array()   # 1 = mira a la izquierda
var phases := PackedFloat32Array()    # desfase de animación
var flashes := PackedFloat32Array()   # tiempo restante de destello
var names := PackedStringArray()
var stuns := PackedFloat32Array()     # aturdimiento restante
var windups := PackedFloat32Array()   # > 0: preparando su ataque (telegrafiado)
var attack_dirs := PackedVector2Array()
var dashes := PackedFloat32Array()    # > 0: embistiendo
var dash_hit := PackedByteArray()     # 1 si la embestida ya golpeó al jugador
var immune := PackedByteArray()       # 1 = no recibe daño (gemelos de la Carrera Crítica)
var dot_dps := PackedFloat32Array()   # daño degenerativo por segundo
var dot_time := PackedFloat32Array()  # segundos que le quedan
# Estados alterados (ver Ailments).
var burn_dps := PackedFloat32Array()
var burn_time := PackedFloat32Array()
var shock_time := PackedFloat32Array()
var shock_amp := PackedFloat32Array()   # daño extra recibido mientras dure (0.25 = +25 %)
var chill_time := PackedFloat32Array()
var freeze_time := PackedFloat32Array()
var poison_dps := PackedFloat32Array()
var poison_time := PackedFloat32Array()
var poison_stacks := PackedInt32Array()
var bleed_dps := PackedFloat32Array()
var bleed_time := PackedFloat32Array()
## Retroceso: empuje que reciben al ser golpeados y que se frena solo.
var knocks := PackedVector2Array()
## Partículas de impacto y muertes con estilo (solo visual).
var impact: ImpactFx
## Tipo de daño del golpe (o degenerativo) que está matando al enemigo: decide su muerte.
var _kill_type := ""
## Sonido al golpear según el material del tipo (enemies.json → "material").
const MATERIAL_SFX := {"flesh": "hit_flesh", "metal": "hit_metal", "crystal": "hit_crystal", "digital": "hit_digital"}

## Estados que puede aplicar el golpe en curso (lo prepara SkillController antes
## de llamar a hit_*): {chances: {burn: %, ...}, effect: mult. de daño, duration: mult.}.
var hit_ailments: Dictionary = {}
## Rasgos de cada enemigo: {res: {tipo: %}, immune: {estado: true}, affixes: [ids]} (o {} si no tiene).
var traits: Array = []
## Jefes con fases: id -> {list: [...], next: índice de la próxima fase}.
var boss_phases := {}
## Segundos de invulnerabilidad restantes tras cambiar de fase: id -> tiempo.
var phase_shield := {}
## ¿Tiran afijos los élite y especiales nuevos? (las pruebas lo apagan para ser deterministas)
var roll_affixes := true
var _affix_timers := {}
## Explosiones diferidas (Sobrecarga: electrocutado + daño de fuego) y último sonido de cada estado.
var _booms: Array[Dictionary] = []
## Superconductor pendientes: {from, damage} (arcos a enemigos cercanos).
var _arcs: Array[Dictionary] = []
## Potencia de las interacciones entre estados (1 = normal; las ascendencias la
## suben con "efecto de las interacciones"). La fija SkillController.
var interaction_power := 1.0
## Auras del jugador que debilitan: [{pos, radius, slow, damage_taken}] (las pone
## SkillController cada fotograma). No se acumulan entre sí: cuenta la más fuerte.
var aura_fields: Array[Dictionary] = []
## Embestidas de ataque en curso: id -> {t, dir}.
var _lunges := {}
## Sacudida al recibir un crítico (T73): id -> {t, dir}; se echa hacia atrás y se aplasta.
var _recoils := {}
const RECOIL_TIME := 0.22
## Anticipación (T73): al cargar el golpe se echa hacia atrás; justo antes, un destello blanco.
const WINDUP_LEAN := 0.07
const WINDUP_TELL := 0.12
## Cadáveres (T73): se quedan tumbados y se desvanecen. {pos, row, left, size, t}.
## Los quemados (ceniza) y los congelados (se rompen) no dejan cuerpo.
const CORPSE_TIME := 4.0
const CORPSE_FADE := 1.5
const MAX_CORPSES := 60
var corpses: Array[Dictionary] = []
var _corpse_mm: MultiMesh


## Cuánto se frena un proyectil enemigo en `pos` (0..1): el "projectile_slow" de los campos
## que lo alcanzan (Breakpoint, T209).
func projectile_slow_at(pos: Vector2) -> float:
	var best := 0.0
	for f in aura_fields:
		if f.has("projectile_slow") and pos.distance_to(f["pos"]) <= float(f["radius"]):
			best = maxf(best, float(f["projectile_slow"]))
	return best


## Efecto ("slow" o "damage_taken") de las auras que alcanzan al enemigo i.
func _aura_effect(i: int, key: String) -> float:
	var best := 0.0
	for f in aura_fields:
		if positions[i].distance_to(f["pos"]) <= float(f["radius"]) + radii[i]:
			best = maxf(best, float(f[key]))
	return best
var _sfx_last := {}
## Aliados que los enemigos pueden atacar (invocaciones persistentes):
## [{pos, life, max_life, radius, taunt}]. Los mantiene SkillController.
var allies: Array = []

## Proyectiles enemigos: {pos, vel, damage, radius, life, color}
var projectiles: Array[Dictionary] = []
## Ataques en el suelo con retardo (jefe): {pos, radius, time, delay, damage}
var hazards: Array[Dictionary] = []
## Charcos que hacen daño degenerativo mientras se pisan: {pos, radius, life, dps, color, kind}.
var pools: Array[Dictionary] = []
## Habilidades especiales por id de enemigo: [{def, timer}] y lanzamiento en curso.
var abilities := {}
var casting := {}                     # id -> {def, time, target, total}
var _flashes_fx: Array[Dictionary] = []  # destellos de impactos enemigos (solo visual)

## Coste del último tick de simulación (IA + separación), en milisegundos.
## Presupuesto orientativo: < 4 ms para dejar sitio al resto del juego.
var last_simulation_ms := 0.0
## Enemigos dibujados en el último fotograma (los que se ven en cámara).
var last_drawn_count := 0
## Tiempo de CPU del último _draw (ms), para la prueba de rendimiento.
var last_draw_ms := 0.0
## Solo para la prueba de rendimiento (PerfTest, T277): partes del dibujo apagadas
## («avisos», «barras», «cuerpos»), para medir qué cuesta cada una.
static var bench_off := {}

var _next_id := 1
var _multimesh: MultiMesh
var _grid: Dictionary = {}  # Vector2i -> Array de índices


static func affix_defs() -> Dictionary:
	if _affixes.is_empty():
		var data = DataLoader.load_json("res://data/enemy_affixes.json")
		for a in (data.get("affixes", []) if data is Dictionary else []):
			_affixes[a["id"]] = a
	return _affixes


static func enemy_types() -> Array:
	if _types.is_empty():
		var data = DataLoader.load_json(TYPES_PATH)
		_types = data.get("types", []) if data is Dictionary else []
	return _types


func _ready() -> void:
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_2D
	_multimesh.use_colors = true
	_multimesh.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	_multimesh.mesh = quad
	var sprite_material := ShaderMaterial.new()
	sprite_material.shader = SPRITE_SHADER
	sprite_material.set_shader_parameter("grid", Vector2(EnemySheet.grid(enemy_types().size())))
	sprite_material.set_shader_parameter("block", Vector2(EnemySheet.COLUMNS, EnemySheet.BLOCK_ROWS))
	# Los cadáveres, en su propia MultiMesh por debajo de los vivos (mismo atlas y shader).
	_corpse_mm = MultiMesh.new()
	_corpse_mm.transform_format = MultiMesh.TRANSFORM_2D
	_corpse_mm.use_colors = true
	_corpse_mm.use_custom_data = true
	_corpse_mm.mesh = quad
	var corpse_instance := MultiMeshInstance2D.new()
	corpse_instance.multimesh = _corpse_mm
	corpse_instance.texture = ATLAS
	corpse_instance.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	corpse_instance.material = sprite_material
	corpse_instance.show_behind_parent = true
	add_child(corpse_instance)
	var mm_instance := MultiMeshInstance2D.new()
	mm_instance.multimesh = _multimesh
	mm_instance.texture = ATLAS
	mm_instance.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mm_instance.material = sprite_material
	mm_instance.show_behind_parent = true  # barras de vida y nombres encima
	add_child(mm_instance)
	# Halos de estados (discos) y barras de vida y cuadritos de estado (rectángulos):
	# una instancia por elemento en dos MultiMesh, rellenas de un solo búfer cada fotograma.
	_disc_mm = _make_shape_mm(_disc_mesh())
	var quad_mesh := QuadMesh.new()
	quad_mesh.size = Vector2.ONE
	quad_mesh.center_offset = Vector3(0.5, 0.5, 0.0)   # de (0, 0) a (1, 1): escala = tamaño, origen = esquina
	_quad_mm = _make_shape_mm(quad_mesh)


func _init() -> void:
	impact = ImpactFx.new()
	add_child(impact)


## Material del enemigo i: "flesh", "metal", "crystal" o "digital" (procesos, hilos, fantasmas).
func material_of(i: int) -> String:
	var all_types := enemy_types()
	if types[i] >= all_types.size():
		return "digital"
	var t: Dictionary = all_types[types[i]]
	var m := String(t.get("material", "digital"))
	return m if MATERIAL_SFX.has(m) else "digital"


## Partículas y sonido de un golpe que no mata (el de muerte lo pone _kill).
func _hit_feedback(i: int, damage: float, crit: bool) -> void:
	var dtype := String(hit_ailments.get("type", "physical"))
	if impact:
		impact.hit(positions[i] - Vector2(0.0, radii[i] * 0.6), dtype, crit, damage / maxf(1.0, max_lives[i]))
	if crit:
		Sfx.play("crit_click", -6.0, Sim.fx.randf_range(0.95, 1.1))
	else:
		Sfx.play(MATERIAL_SFX[material_of(i)], -15.0, 1.15 - 0.08 * rarities[i])


func count() -> int:
	return positions.size()


## type_index -1: un tipo aleatorio (los únicos usan los tipos de jefe).
## custom_name y life_mult: para jefes con nombre propio.
## abilities: habilidades especiales (jefes), ver act1.json → boss.abilities.
func spawn(pos: Vector2, rarity: Rarity.Enemy, type_index := -1, custom_name := "", life_mult := 1.0,
		special_abilities: Array = [], affix_ids: Array = []) -> int:
	if type_index < 0:
		type_index = random_type(rarity == Rarity.Enemy.UNIQUE)
	var t: Dictionary = enemy_types()[type_index] if not enemy_types().is_empty() else {}
	var info: Dictionary = Rarity.ENEMY_INFO[rarity]
	var level_mult := 1.0 + 0.15 * (area_level - 1)
	var life: float = BASE_LIFE * info.life_mult * level_mult * t.get("life_mult", 1.0) * life_mult * party_life_mult
	ids.append(_next_id)
	_next_id += 1
	positions.append(pos)
	lives.append(life)
	max_lives.append(life)
	damages.append(BASE_DAMAGE * info.damage_mult * level_mult * t.get("damage_mult", 1.0))
	speeds.append(SPEED_BY_RARITY[rarity] * t.get("speed_mult", 1.0) * Sim.randf_range(0.9, 1.1))
	radii.append(RADIUS_BY_RARITY[rarity] * float(t.get("radius_mult", 1.0)))
	cooldowns.append(Sim.randf() * ATTACK_INTERVAL)
	rarities.append(rarity)
	types.append(type_index)
	facings.append(0.0)
	phases.append(Sim.fx.randf() * ATLAS_FRAMES)
	flashes.append(0.0)
	names.append(custom_name if custom_name != "" else _random_name(rarity))
	stuns.append(0.0)
	windups.append(0.0)
	attack_dirs.append(Vector2.RIGHT)
	dashes.append(0.0)
	dash_hit.append(0)
	immune.append(0)
	dot_dps.append(0.0)
	dot_time.append(0.0)
	burn_dps.append(0.0)
	burn_time.append(0.0)
	shock_time.append(0.0)
	shock_amp.append(0.0)
	chill_time.append(0.0)
	freeze_time.append(0.0)
	poison_dps.append(0.0)
	poison_time.append(0.0)
	poison_stacks.append(0)
	bleed_dps.append(0.0)
	bleed_time.append(0.0)
	knocks.append(Vector2.ZERO)
	traits.append(_make_traits(t, rarity, with_combos(affix_ids) if not affix_ids.is_empty() or not roll_affixes else _roll_affixes(rarity), special_abilities.is_empty()))
	var tr: Dictionary = traits[traits.size() - 1]
	if spawn_asleep and rarity != Rarity.Enemy.UNIQUE:
		tr["asleep"] = true   # (T284) no persigue hasta que te ve de cerca, lo hieren o lo avisa su manada
	if tr.has("affixes"):
		var i_new := traits.size() - 1
		for aid in tr["affixes"]:
			var shield_frac := float(affix_defs().get(aid, {}).get("shield", 0.0))
			if shield_frac > 0.0:
				tr["shield"] = lives[i_new] * shield_frac
		var affix_speed := 1.0
		var prefix := ""
		for aid in tr["affixes"]:
			var def: Dictionary = affix_defs().get(aid, {})
			affix_speed *= float(def.get("speed_mult", 1.0))
			if def.has("combo"):
				prefix = String(def.get("name", ""))   # la combinación da su nombre propio
			elif prefix == "":
				prefix = String(def.get("name", ""))
		speeds[i_new] *= affix_speed
		if rarity >= Rarity.Enemy.ELITE and prefix != "":
			names[i_new] = "%s %s" % [prefix, names[i_new]]
	var i_last := traits.size() - 1
	if rarity >= Rarity.Enemy.ELITE and String(t.get("attack", {}).get("kind", "melee")) == "melee" and speeds[i_last] > 0.0:
		tr["heavy"] = HEAVY_COOLDOWN * Sim.randf_range(0.3, 0.8)
	if rarity >= Rarity.Enemy.ELITE and custom_name == "":
		tr["quote"] = Sim.pick(RARE_QUOTES)
		tr["quote_t"] = -1.0   # aún no la ha dicho: al verte por primera vez
	if not special_abilities.is_empty():
		var list: Array = []
		for a in special_abilities:
			list.append({"def": a, "timer": float(a.get("first", a.get("cooldown", 6.0) * 0.5))})
		abilities[ids[ids.size() - 1]] = list
	return ids[ids.size() - 1]


## Instancias (T119): los enemigos vivos tal cual (posición, vida, rareza, tipo, nombre,
## afijos y rol en `traits`, habilidades y fases de jefe), sin los estados alterados ni lo
## que estuvieran haciendo. Los de `skip_ids` no se guardan.
func snapshot(skip_ids: Array = []) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in positions.size():
		var id := ids[i]
		if skip_ids.has(id) or lives[i] <= 0.0:
			continue
		var e := {"pos": positions[i], "life": lives[i], "max_life": max_lives[i], "damage": damages[i], "speed": speeds[i],
			"radius": radii[i], "rarity": rarities[i], "type": types[i], "name": names[i], "immune": immune[i],
			"traits": (traits[i] as Dictionary).duplicate(true)}
		if abilities.has(id):
			e["abilities"] = (abilities[id] as Array).duplicate(true)
		if boss_phases.has(id):
			e["phases"] = (boss_phases[id] as Dictionary).duplicate(true)
		if phase_shield.has(id):
			e["shield"] = phase_shield[id]
		out.append(e)
	return out


## Vuelve a poner los enemigos de snapshot() (con ids nuevos).
func restore(list: Array) -> void:
	for e in list:
		var id := _next_id
		_next_id += 1
		ids.append(id)
		positions.append(e["pos"])
		lives.append(float(e["life"]))
		max_lives.append(float(e["max_life"]))
		damages.append(float(e["damage"]))
		speeds.append(float(e["speed"]))
		radii.append(float(e["radius"]))
		cooldowns.append(Sim.randf() * ATTACK_INTERVAL)
		rarities.append(int(e["rarity"]))
		types.append(int(e["type"]))
		facings.append(0.0)
		phases.append(Sim.fx.randf() * ATLAS_FRAMES)
		flashes.append(0.0)
		names.append(String(e["name"]))
		stuns.append(0.0)
		windups.append(0.0)
		attack_dirs.append(Vector2.RIGHT)
		dashes.append(0.0)
		dash_hit.append(0)
		immune.append(int(e["immune"]))
		dot_dps.append(0.0)
		dot_time.append(0.0)
		burn_dps.append(0.0)
		burn_time.append(0.0)
		shock_time.append(0.0)
		shock_amp.append(0.0)
		chill_time.append(0.0)
		freeze_time.append(0.0)
		poison_dps.append(0.0)
		poison_time.append(0.0)
		poison_stacks.append(0)
		bleed_dps.append(0.0)
		bleed_time.append(0.0)
		knocks.append(Vector2.ZERO)
		traits.append((e["traits"] as Dictionary).duplicate(true))
		if e.has("abilities"):
			abilities[id] = (e["abilities"] as Array).duplicate(true)
		if e.has("phases"):
			boss_phases[id] = (e["phases"] as Dictionary).duplicate(true)
		if e.has("shield"):
			phase_shield[id] = e["shield"]


## Da un rol al enemigo `id` y ajusta su vida, velocidad y tamaño (ver ROLES).
func set_role(id: int, role: String) -> void:
	var i := index_of(id)
	if i == -1 or not ROLES.has(role):
		return
	var mult := {"tank": [2.2, 0.8, 1.25], "healer": [1.2, 1.0, 1.0], "sniper": [0.9, 1.05, 1.0], "swarm": [0.45, 1.55, 0.75]}[role] as Array
	lives[i] *= mult[0]
	max_lives[i] *= mult[0]
	speeds[i] *= mult[1]
	radii[i] *= mult[2]
	traits[i]["role"] = role
	traits[i]["role_t"] = Sim.randf() * 2.0   # que no actúen todos a la vez
	if rarities[i] >= Rarity.Enemy.ELITE and not names[i].ends_with(")"):
		names[i] = "%s (%s)" % [names[i], ROLE_NAMES[role]]


func role_of(i: int) -> String:
	return String((traits[i] as Dictionary).get("role", ""))


## Afijos al azar según la rareza y el nivel de la zona: élite 1 (2 desde el nivel 8),
## especiales 1 de cada 4 desde el nivel 3. Los únicos no tiran (los jefes tienen fases).
func _roll_affixes(rarity: int) -> Array:
	var count := 0
	if rarity == Rarity.Enemy.ELITE:
		count = (2 if area_level >= 8 else 1) + int(Difficulty.EXTRA_AFFIXES[clampi(difficulty, 0, 2)])
	elif rarity == Rarity.Enemy.SPECIAL and area_level >= 3 and Sim.randf() < 0.25 * (1 + difficulty):
		count = 1
	if count == 0:
		return []
	var pool: Array = []
	var combos: Array = []
	for aid in affix_defs():
		var def: Dictionary = affix_defs()[aid]
		if def.get("innate_only", false):
			continue   # rasgo propio de un tipo de enemigo (enemies.json → innate_affixes)
		if def.has("combo"):
			if _combo_available(def):
				combos.append(aid)
		elif int(def.get("min_level", 1)) <= area_level:
			pool.append(aid)
	var picked: Array = []
	# A veces, una élite con dos afijos sale directamente con una combinación.
	if count >= 2 and not combos.is_empty() and Sim.randf() < COMBO_CHANCE:
		picked.append_array(affix_defs()[combos[Sim.randi() % combos.size()]]["combo"])
	else:
		Sim.shuffle(pool)
		for aid in pool:
			if picked.size() >= count:
				break
			if _excluded(aid, picked):
				continue
			picked.append(aid)
	return with_combos(picked)


## Añade a la lista los afijos de combinación cuyos componentes estén todos.
static func with_combos(affix_ids: Array) -> Array:
	var out := affix_ids.duplicate()
	for aid in affix_defs():
		var parts: Array = affix_defs()[aid].get("combo", [])
		if parts.is_empty() or out.has(aid):
			continue
		if parts.all(func(x: String) -> bool: return affix_ids.has(x)):
			out.append(aid)
	return out


func _combo_available(def: Dictionary) -> bool:
	for part in def["combo"]:
		if int(affix_defs().get(part, {}).get("min_level", 99)) > area_level:
			return false
	return true


## ¿Choca `aid` con alguno de los ya elegidos (excludes en cualquiera de los dos)?
static func _excluded(aid: String, picked: Array) -> bool:
	for other in picked:
		if affix_defs().get(aid, {}).get("excludes", []).has(other) or affix_defs().get(other, {}).get("excludes", []).has(aid):
			return true
	return false


## Resistencias, inmunidades y afijos de un enemigo (tipo + afijos).
func _make_traits(t: Dictionary, _rarity: int, affix_ids: Array, _normal_spawn: bool) -> Dictionary:
	var res: Dictionary = {}
	var immune_set: Dictionary = {}
	for k in t.get("resist", {}):
		res[k] = float(t["resist"][k])
	if difficulty > 0:
		for k in ["physical", "fire", "cold", "lightning", "chaos"]:
			res[k] = float(res.get(k, 0.0)) + float(Difficulty.RESIST[difficulty])
	for k in t.get("immune", []):
		immune_set[k] = true
	var applied: Array = []
	# Afijos innatos del tipo (los del Acto IV) y los que impone la zona (incidentes):
	# siempre, sea cual sea su rareza.
	var all_affixes: Array = t.get("innate_affixes", []).duplicate()
	for aid in forced_affixes:
		if not all_affixes.has(aid):
			all_affixes.append(aid)
	for aid in affix_ids:
		if not all_affixes.has(aid):
			all_affixes.append(aid)
	for aid in all_affixes:
		var def: Dictionary = affix_defs().get(aid, {})
		if def.is_empty():
			continue
		applied.append(aid)
		for k in def.get("resist", {}):
			res[k] = maxf(float(res.get(k, 0.0)), float(def["resist"][k]))
		for k in def.get("immune", []):
			immune_set[k] = true
	if res.is_empty() and immune_set.is_empty() and applied.is_empty():
		return {}
	var out := {}
	if not res.is_empty():
		out["res"] = res
	if not immune_set.is_empty():
		out["immune"] = immune_set
	if not applied.is_empty():
		out["affixes"] = applied
	return out


## Resistencia (%) del enemigo i a un tipo de daño.
func resist_of(i: int, damage_type: String) -> float:
	return minf(RESIST_CAP, float(traits[i].get("res", {}).get(damage_type, 0.0)))


func is_immune_to(i: int, ailment: String) -> bool:
	return traits[i].get("immune", {}).has(ailment)


func affixes_of(i: int) -> Array:
	return traits[i].get("affixes", [])


## Fases de un jefe (act*.json → boss.phases). Al cruzar cada umbral de vida:
## aviso, más velocidad y daño, un instante de invulnerabilidad y una onda.
func set_phases(id: int, list: Array) -> void:
	if not list.is_empty():
		boss_phases[id] = {"list": list, "next": 0}


## (T268) Cambió el número de jugadores: los jefes que aún no han recibido un golpe pasan a
## tener la vida que toca (los demás se quedan como están: no se les regala ni se les quita).
func rescale_fresh_bosses(ratio: float) -> void:
	if ratio <= 0.0 or is_equal_approx(ratio, 1.0):
		return
	for i in rarities.size():
		if rarities[i] == Rarity.Enemy.UNIQUE and lives[i] >= max_lives[i] - 0.5:
			max_lives[i] *= ratio
			lives[i] = max_lives[i]


## ¿Hay algún jefe que ya haya recibido un golpe? (La pelea ha empezado.)
func boss_engaged() -> bool:
	for i in rarities.size():
		if rarities[i] == Rarity.Enemy.UNIQUE and lives[i] < max_lives[i] - 0.5:
			return true
	return false


## Info para la barra de jefe: {id, index (fase actual 0..n), thresholds, frac, shield}.
func boss_info() -> Dictionary:
	for id in boss_phases:
		var i := index_of(id)
		if i == -1:
			continue
		var bp: Dictionary = boss_phases[id]
		var thresholds: Array = []
		var names_list: Array = []
		for ph in bp["list"]:
			thresholds.append(float(ph["at"]))
			names_list.append(String(ph.get("name", "")))
		return {"id": id, "index": int(bp["next"]), "thresholds": thresholds, "phase_names": names_list,
			"frac": lives[i] / max_lives[i], "shield": float(phase_shield.get(id, 0.0)), "name": names[i], "pos": positions[i], "rarity": rarities[i],
			"sprite": sprite_region(i)}
	return {}


## Primer fotograma del sprite del enemigo `i` dentro de ATLAS (para el minimapa).
func sprite_region(i: int) -> Rect2:
	var all_types := enemy_types()
	var t: Dictionary = all_types[types[i]] if types[i] < all_types.size() else {}
	return EnemySheet.region(int(t.get("sprite_row", 0)), EnemySheet.Dir.DOWN, EnemySheet.WALK)


func _update_phases(delta: float) -> void:
	for id in phase_shield.keys():
		phase_shield[id] -= delta
		if phase_shield[id] <= 0.0:
			phase_shield.erase(id)
	for id in boss_phases.keys():
		var i := index_of(id)
		if i == -1:
			boss_phases.erase(id)
			continue
		var bp: Dictionary = boss_phases[id]
		var list: Array = bp["list"]
		var frac := lives[i] / max_lives[i]
		while bp["next"] < list.size() and frac <= float(list[bp["next"]]["at"]):
			_start_phase(i, list[bp["next"]])
			bp["next"] += 1


func _start_phase(i: int, ph: Dictionary) -> void:
	var color := Color(ph.get("nova", {}).get("color", "ff8c2a"))
	speeds[i] *= float(ph.get("speed_mult", 1.0))
	damages[i] *= float(ph.get("damage_mult", 1.0))
	phase_shield[ids[i]] = float(ph.get("invulnerable", 1.0))
	stuns[i] = 0.0
	windups[i] = 0.0
	dashes[i] = 0.0
	casting.erase(ids[i])
	flashes[i] = FLASH_TIME * 4.0
	# Las habilidades de la fase nueva llegan pronto.
	var list: Array = abilities.get(ids[i], [])
	for k in list.size():
		list[k]["timer"] = minf(float(list[k]["timer"]), 2.5 + 1.0 * k)
	if ph.has("resist") or ph.has("immune"):
		# La fase cambia lo que resiste y a qué estados es inmune.
		var tr: Dictionary = traits[i]
		tr["res"] = ph.get("resist", tr.get("res", {})).duplicate()
		var imm := {}
		for k in ph.get("immune", []):
			imm[k] = true
		tr["immune"] = imm
		traits[i] = tr
		for k in Ailments.ALL:
			if imm.has(k):
				match k:
					"burn": burn_time[i] = 0.0
					"shock": shock_time[i] = 0.0
					"chill": chill_time[i] = 0.0
					"freeze": freeze_time[i] = 0.0
					"poison": poison_time[i] = 0.0
					"bleed": bleed_time[i] = 0.0
	if player:
		player.camera_shake(9.0, 0.7)
	var nova: Dictionary = ph.get("nova", {})
	if not nova.is_empty():
		var radius := float(nova.get("radius", 220.0))
		_flashes_fx.append({"type": "circle", "pos": positions[i], "radius": radius, "time": 0.0, "color": color})
		for victim in foes():
			if positions[i].distance_to(victim.global_position) <= radius + Player.RADIUS:
				victim.take_damage(damages[i] * 0.6, _hit_meta(i, "fire"))
		_damage_allies_near(positions[i], radius, damages[i] * 0.6)
	projectiles.clear()
	phase_started.emit(ids[i], String(ph.get("name", "")), String(ph.get("text", "")), color)


## Superconductor: cada arco golpea a los SUPERCONDUCTOR_TARGETS enemigos más
## cercanos al helado (sin encadenar más interacciones).
func _update_arcs() -> void:
	if _arcs.is_empty():
		return
	var list := _arcs
	_arcs = []
	var saved := hit_ailments
	hit_ailments = {}
	for a in list:
		var src := index_of(a["id"])
		if src == -1:
			continue
		var from := positions[src]
		var skip := {a["id"]: true}   # por id: un golpe puede matar y mover los índices
		for k in SUPERCONDUCTOR_TARGETS:
			var t := nearest_index(from, SUPERCONDUCTOR_RANGE, skip)
			if t == -1:
				break
			skip[ids[t]] = true
			_flashes_fx.append({"type": "beam", "pos": from, "end": positions[t], "radius": 3.0, "time": 0.0, "color": Color("aee8ff")})
			_damage(t, a["damage"], a["damage"], 0.0, 100.0)
		_state_sfx("arc")
	hit_ailments = saved


func _update_booms() -> void:
	_update_arcs()
	if _booms.is_empty():
		return
	var list := _booms
	_booms = []
	var saved := hit_ailments
	hit_ailments = {}   # no encadena más interacciones
	for b in list:
		_flashes_fx.append({"type": "circle", "pos": b["pos"], "radius": b["radius"], "time": 0.0, "color": Color("ffd84a")})
		hit_in_radius(b["pos"], b["radius"], b["damage"], b["damage"], 0.0, 100.0)
	hit_ailments = saved
	Sfx.play("explosion", -12.0, 1.4)


## Afijos con efecto por tick: regeneración, curación a otros, teletransporte e invocación.
func _update_affixes(delta: float) -> void:
	for i in range(positions.size() - 1, -1, -1):
		var aff: Array = traits[i].get("affixes", [])
		if aff.is_empty():
			continue
		var foe := target_of(i)
		for aid in aff:
			var def: Dictionary = affix_defs().get(aid, {})
			if def.has("healer"):
				var heal_def: Dictionary = def["healer"]
				for j in positions.size():
					if j != i and lives[j] < max_lives[j] and positions[j].distance_to(positions[i]) <= float(heal_def.get("radius", 220.0)):
						lives[j] = minf(max_lives[j], lives[j] + max_lives[j] * float(heal_def.get("pct", 3.0)) / 100.0 * delta)
			if def.has("teleporter") and stuns[i] <= 0.0 and foe != null and foe.is_alive() and positions[i].distance_to(foe.global_position) < aggro_range and not (traits[i] as Dictionary).has("asleep"):
				var tp: Dictionary = def["teleporter"]
				var tkey := "%d:%s" % [ids[i], aid]
				_affix_timers[tkey] = float(_affix_timers.get(tkey, float(tp.get("cooldown", 6.0)))) - delta
				if _affix_timers[tkey] <= 0.0 and positions[i].distance_to(foe.global_position) > 170.0:
					_affix_timers[tkey] = float(tp.get("cooldown", 6.0))
					var dest := foe.global_position + Vector2.from_angle(Sim.randf() * TAU) * float(tp.get("range", 230.0))
					if walk_clamp.is_valid():
						dest = walk_clamp.call(dest, radii[i])
					_flashes_fx.append({"type": "circle", "pos": positions[i], "radius": radii[i] + 12.0, "time": 0.0, "color": Color(def.get("color", "c08aff"))})
					positions[i] = dest
					_flashes_fx.append({"type": "circle", "pos": dest, "radius": radii[i] + 16.0, "time": 0.0, "color": Color(def.get("color", "c08aff"))})
			if def.has("regen") and lives[i] < max_lives[i]:
				lives[i] = minf(max_lives[i], lives[i] + max_lives[i] * float(def["regen"]) / 100.0 * delta)
			if def.has("summoner") and stuns[i] <= 0.0 and foe != null and positions[i].distance_to(foe.global_position) < aggro_range and not (traits[i] as Dictionary).has("asleep"):
				var sm: Dictionary = def["summoner"]
				var key := "%d:%s" % [ids[i], aid]
				_affix_timers[key] = float(_affix_timers.get(key, float(sm.get("cooldown", 9.0)) * 0.5)) - delta
				if _affix_timers[key] <= 0.0:
					_affix_timers[key] = float(sm.get("cooldown", 9.0))
					if count_type(String(sm.get("type", "bug"))) < int(sm.get("max_alive", 6)):
						var type_i := type_index_of(String(sm.get("type", "bug")))
						for k in int(sm.get("count", 2)):
							var sp := positions[i] + Vector2.from_angle(TAU * k / maxf(1.0, float(sm.get("count", 2))) + Sim.randf()) * (radii[i] + 30.0)
							if walk_clamp.is_valid():
								sp = walk_clamp.call(sp, 12.0)
							var saved := roll_affixes
							roll_affixes = false
							spawn(sp, Rarity.Enemy.NORMAL, type_i)
							roll_affixes = saved
						_flashes_fx.append({"type": "circle", "pos": positions[i], "radius": radii[i] + 28.0, "time": 0.0, "color": Color(def.get("color", "c08aff"))})


## Afijo Comandante (enemy_affixes.json → commander {radius, damage, speed}): los
## enemigos cercanos (no él) pegan y se mueven más. [{id, pos, radius, damage, speed}]
var _commanders: Array[Dictionary] = []


func _update_commanders() -> void:
	_commanders.clear()
	_healers.clear()
	for i in positions.size():
		if String(traits[i].get("role", "")) == "healer":
			_healers.append({"id": ids[i], "pos": positions[i]})
		for aid in traits[i].get("affixes", []):
			var cmd: Dictionary = affix_defs().get(aid, {}).get("commander", {})
			if not cmd.is_empty():
				_commanders.append({"id": ids[i], "pos": positions[i], "radius": float(cmd.get("radius", 300.0)),
					"damage": float(cmd.get("damage", 0.2)), "speed": float(cmd.get("speed", 0.1))})


## Reacciones a su estado (traits["react"]: "panic" | "healer" | "rally"), salvo
## jefes y únicos. Devuelve el movimiento o null para seguir con lo normal:
## - quemado: la mitad de las veces entra en pánico y huye un momento;
## - con poca vida: va hacia el sanador más cercano;
## - sin estar peleando: se arrima al aro de un comandante.
const PANIC_CHANCE := 0.5
const PANIC_TIME := 1.6
const SEEK_HEALER_LIFE := 0.35
const SEEK_HEALER_RANGE := 650.0
const RALLY_RANGE := 600.0
const RALLY_ENGAGED := 300.0
var _healers: Array[Dictionary] = []


func _react(i: int, tr_i: Dictionary, delta: float, to_target: Vector2, dist: float) -> Variant:
	tr_i.erase("react")
	if rarities[i] >= Rarity.Enemy.UNIQUE or speeds[i] <= 0.0:
		return null
	var pos := positions[i]
	var dir := to_target / maxf(dist, 0.001)
	if burn_time[i] > 0.0:
		if not tr_i.has("burn_seen"):
			tr_i["burn_seen"] = true
			if Sim.randf() < PANIC_CHANCE:
				tr_i["panic"] = PANIC_TIME
	else:
		tr_i.erase("burn_seen")
	if float(tr_i.get("panic", 0.0)) > 0.0:
		tr_i["panic"] = float(tr_i["panic"]) - delta
		tr_i["react"] = "panic"
		return (-dir + dir.orthogonal() * sin(float(tr_i["panic"]) * 9.0) * 0.6).normalized() * speeds[i] * 1.25
	if lives[i] < max_lives[i] * SEEK_HEALER_LIFE and String(tr_i.get("role", "")) != "healer":
		var best := Vector2.INF
		for h in _healers:
			if h["id"] != ids[i] and pos.distance_to(h["pos"]) < SEEK_HEALER_RANGE and pos.distance_to(h["pos"]) < pos.distance_to(best):
				best = h["pos"]
		if best != Vector2.INF and pos.distance_to(best) > 110.0:
			tr_i["react"] = "healer"
			return (best - pos).normalized() * speeds[i]
	if dist > RALLY_ENGAGED:
		for c in _commanders:
			var d := pos.distance_to(c["pos"])
			if c["id"] != ids[i] and d < RALLY_RANGE and d > float(c["radius"]) * 0.6:
				tr_i["react"] = "rally"
				return (Vector2(c["pos"]) - pos).normalized() * speeds[i]
	return null


## Bono de comandante que recibe el enemigo i: {damage, speed} (el mayor, no se suman).
func command_bonus(i: int) -> Dictionary:
	var best := {"damage": 0.0, "speed": 0.0}
	for c in _commanders:
		if c["id"] != ids[i] and positions[i].distance_to(c["pos"]) <= c["radius"]:
			best["damage"] = maxf(best["damage"], c["damage"])
			best["speed"] = maxf(best["speed"], c["speed"])
	return best


## Afijos que llevan todos los enemigos de la zona (incidentes, Incidents).
var forced_affixes: Array = []
## Dificultad (Difficulty): resistencias y afijos extra.
var difficulty := 0


## Último enemigo que golpeó al jugador (para el némesis):
## {id, time (ms), type, rarity, name, affixes, nemesis}.
var last_hitter: Dictionary = {}
signal nemesis_killed(pos: Vector2)


## Lo que ocupa un nombre centrado en `at` (línea base), entero: con un ancho fijo, los largos
## («Excepción no controlada de Stack Overflow (Francotirador)») salían cortados (T322).
static func label_box(font: Font, text: String, font_size: int, at: Vector2) -> Rect2:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return Rect2(at.x - w / 2.0, at.y - font_size, w, font_size + 3.0)


## Nombre para enseñar: el suyo (élites y únicos) o, en los normales, el de su tipo (T322).
func shown_name(i: int) -> String:
	if names[i] != "":
		return names[i]
	var all_types := enemy_types()
	return String(all_types[types[i]].get("name", "Enemigo")) if types[i] < all_types.size() else "Enemigo"


func _note_hitter(i: int, victim: Player = null) -> void:
	var all_types := enemy_types()
	var hit := {"id": ids[i], "time": Time.get_ticks_msec(), "rarity": rarities[i], "name": shown_name(i),
		"type": String(all_types[types[i]].get("id", "")) if types[i] < all_types.size() else "",
		"affixes": (traits[i] as Dictionary).get("affixes", []).duplicate(), "nemesis": (traits[i] as Dictionary).get("nemesis", false)}
	if victim == null or victim == player:
		last_hitter = hit
	if victim != null:
		last_hitter_by[victim.get_instance_id()] = hit


## Quién le pegó por última vez a cada jugador (T260: «la muerte más tonta» del grupo):
## {id de instancia del jugador: lo mismo que `last_hitter`}.
var last_hitter_by := {}


## Metadatos del golpe enemigo para el historial de daño y Post-Mortem (T294).
func _hit_meta(i: int, dmg_type := "", fallback_name := "Enemigo") -> Dictionary:
	var dt := dmg_type
	if dt == "" and i >= 0 and i < types.size():
		dt = _status_to_dmg_type(_status_of(i))
	if dt == "":
		dt = "physical"
	if i < 0 or i >= names.size():
		return {"source": fallback_name, "affixes": [], "damage_type": dt}
	return {
		"source": shown_name(i),
		"affixes": (traits[i] as Dictionary).get("affixes", []).duplicate(),
		"damage_type": dt,
	}


static func _status_to_dmg_type(st: Variant) -> String:
	var id := String(st.get("id", "")) if st is Dictionary else String(st)
	match id:
		"burn": return "fire"
		"chill", "freeze": return "cold"
		"shock": return "lightning"
		"poison": return "chaos"
	return "physical"


## Golpe al jugador con los efectos de los afijos (veneno, quemadura).
func _hit_player(i: int, amount: float, victim: Player = null) -> void:
	if victim == null:
		victim = target_of(i)
	_note_hitter(i, victim)   # (el «qué me mató»: `last_hitter` es del local, `last_hitter_by` de cada uno)
	if not _commanders.is_empty():
		amount *= 1.0 + float(command_bonus(i)["damage"])
	if tally_on:
		var kind_t := String((enemy_types()[types[i]] as Dictionary).get("attack", {}).get("kind", "melee")) if types[i] < enemy_types().size() else "melee"
		if (traits[i] as Dictionary).get("heavy_on", false) or windups[i] > 0.0:
			kind_t += " (con aviso)"
		_tally(kind_t + (" de élite" if rarities[i] >= Rarity.Enemy.ELITE else ""), amount)
	victim.take_damage(amount, _hit_meta(i))
	for aid in traits[i].get("affixes", []):
		var dot: Dictionary = affix_defs().get(aid, {}).get("on_hit", {}).get("dot", {})
		if not dot.is_empty():
			victim.apply_dot("afijo_" + String(aid), damages[i] * float(dot.get("dps_mult", 0.3)), float(dot.get("duration", 3.0)), String(dot.get("kind", "chaos")), shown_name(i))
	apply_status_to_player(_status_of(i), victim)


## Sonido corto de un estado (con pausa para que muchos golpes no lo saturen).
func _state_sfx(id: String, on_player := false) -> void:
	var now := Time.get_ticks_msec()
	if now - int(_sfx_last.get(id, -1000)) < 220:
		return
	_sfx_last[id] = now
	var table := {"burn": ["fire", -15.0, 1.5], "shock": ["lightning", -15.0, 1.4], "chill": ["cold", -14.0, 1.3],
		"freeze": ["freeze", -9.0, 1.0], "poison": ["poison", -12.0, 1.0], "bleed": ["bleed", -12.0, 1.0],
		"shatter": ["shatter", -8.0, 1.0], "arc": ["arc", -10.0, 1.0]}
	if table.has(id):
		var t: Array = table[id]
		Sfx.play(t[0], float(t[1]) + (6.0 if on_player else 0.0), float(t[2]))


## Estado (shock, chill, freeze) que aplican los golpes del enemigo i: el del tipo
## (enemies.json → on_hit_status) o el de un afijo. {} si ninguno.
func _status_of(i: int) -> Dictionary:
	var all_types := enemy_types()
	var st: Dictionary = all_types[types[i]].get("on_hit_status", {}) if types[i] < all_types.size() else {}
	if not st.is_empty():
		return st
	for aid in traits[i].get("affixes", []):
		st = affix_defs().get(aid, {}).get("on_hit", {}).get("status", {})
		if not st.is_empty():
			return st
	return {}


func apply_status_to_player(st: Dictionary, victim: Player = null) -> void:
	if victim == null:
		victim = player
	if st.is_empty() or victim == null:
		return
	if Sim.randf() * 100.0 < float(st.get("chance", 30.0)):
		if victim.apply_status(String(st["id"]), float(st.get("duration", 2.0))) and victim == player:
			_state_sfx(String(st["id"]), true)


func set_immune(id: int, value: bool) -> void:
	var i := index_of(id)
	if i != -1:
		immune[i] = 1 if value else 0


## ¿Sigue vivo el enemigo con ese id?
func is_alive_id(id: int) -> bool:
	return index_of(id) != -1


func count_type(type_id: String) -> int:
	var t := type_index_of(type_id)
	var n := 0
	for k in types:
		if k == t:
			n += 1
	return n


func type_index_of(type_id: String) -> int:
	for i in enemy_types().size():
		if enemy_types()[i]["id"] == type_id:
			return i
	return -1


func count_rarity(rarity: int) -> int:
	var n := 0
	for r in rarities:
		if r == rarity:
			n += 1
	return n


func random_type(boss := false) -> int:
	var options: Array = []
	for i in enemy_types().size():
		if bool(enemy_types()[i].get("summon_only", false)):
			continue   # solo aparecen invocados
		if bool(enemy_types()[i].get("boss_only", false)) == boss:
			options.append(i)
	return Sim.pick(options) if not options.is_empty() else 0


func clear_all() -> void:
	_resize_all(0)
	projectiles.clear()
	hazards.clear()
	pools.clear()
	abilities.clear()
	_cache_hit.clear()
	_last_pos.clear()
	casting.clear()
	_flashes_fx.clear()
	boss_phases.clear()
	phase_shield.clear()
	_channels.clear()
	_affix_timers.clear()
	_booms.clear()
	corpses.clear()
	_recoils.clear()
	if impact:
		impact.clear()


## Ataque del tipo (enemies.json → attack); {} = cuerpo a cuerpo por contacto.
func attack_of(i: int) -> Dictionary:
	var all_types := enemy_types()
	return all_types[types[i]].get("attack", {}) if types[i] < all_types.size() else {}


## Quita (sin contar como muertos) los enemigos más lejos que `distance`.
func despawn_beyond(center: Vector2, distance: float) -> void:
	for i in range(positions.size() - 1, -1, -1):
		if positions[i].distance_to(center) > distance:
			_remove(i)


## Golpea a todos los enemigos dentro del radio. Devuelve cuántos golpeó y deja
## el daño total en last_damage_dealt.
func hit_in_radius(center: Vector2, radius: float, min_damage: float, max_damage: float,
		crit_chance: float, crit_multiplier: float) -> int:
	var hits := 0
	last_damage_dealt = 0.0
	# Hacia atrás: _kill() mueve el último al hueco, que ya está procesado.
	for i in range(positions.size() - 1, -1, -1):
		if positions[i].distance_to(center) > radius + radii[i]:
			continue
		hits += 1
		_damage(i, min_damage, max_damage, crit_chance, crit_multiplier)
	return hits


## Golpea al primer enemigo dentro del radio que no esté en `ignore_ids`
## (para proyectiles que atraviesan). Devuelve su id, o -1 si no hay nadie.
func hit_one(center: Vector2, radius: float, ignore_ids: Dictionary, min_damage: float, max_damage: float,
		crit_chance: float, crit_multiplier: float) -> int:
	last_damage_dealt = 0.0
	for i in positions.size():
		if ignore_ids.has(ids[i]) or positions[i].distance_to(center) > radius + radii[i]:
			continue
		var id := ids[i]
		_damage(i, min_damage, max_damage, crit_chance, crit_multiplier)
		return id
	return -1


## Golpea a los enemigos que cumplan `test(i)` (forma del golpe) y no estén en
## `ignore_ids`. Devuelve los ids golpeados; el daño total queda en last_damage_dealt.
func hit_where(test: Callable, min_damage: float, max_damage: float, crit_chance: float, crit_multiplier: float,
		ignore_ids: Dictionary = {}, stun := 0.0) -> Array[int]:
	last_damage_dealt = 0.0
	var targets: Array[int] = []
	for i in positions.size():
		if not ignore_ids.has(ids[i]) and test.call(i):
			targets.append(ids[i])
	var dealt := 0.0
	for id in targets:
		var i := index_of(id)
		if i == -1:
			continue
		if stun > 0.0:
			stun_index(i, stun)
		_damage(i, min_damage, max_damage, crit_chance, crit_multiplier)
		dealt += last_damage_dealt
		last_damage_dealt = 0.0
	last_damage_dealt = dealt
	return targets


func hit_in_cone(origin: Vector2, dir: Vector2, radius: float, half_angle: float, min_damage: float, max_damage: float,
		crit_chance: float, crit_multiplier: float) -> int:
	return hit_where(func(i: int) -> bool:
		var to := positions[i] - origin
		var d := to.length()
		return d <= radius + radii[i] and (d < radii[i] or absf(dir.angle_to(to)) <= half_angle + asin(minf(1.0, radii[i] / maxf(d, 1.0)))),
		min_damage, max_damage, crit_chance, crit_multiplier).size()


## Segmento de `a` a `b` con medio ancho `half_width` (embestidas, rayos, bumeranes).
func hit_in_segment(a: Vector2, b: Vector2, half_width: float, min_damage: float, max_damage: float,
		crit_chance: float, crit_multiplier: float, ignore_ids: Dictionary = {}) -> Array[int]:
	return hit_where(func(i: int) -> bool:
		return Geometry2D.get_closest_point_to_segment(positions[i], a, b).distance_to(positions[i]) <= half_width + radii[i],
		min_damage, max_damage, crit_chance, crit_multiplier, ignore_ids)


## Daño degenerativo: el más fuerte manda y renueva la duración (no se apilan).
func apply_dot(i: int, dps: float, duration: float) -> void:
	if immune[i] == 1:
		immune_hit.emit(positions[i])
		return
	if dps >= dot_dps[i] or dot_time[i] <= 0.0:
		dot_dps[i] = dps
	dot_time[i] = maxf(dot_time[i], duration)


func dot_in_radius(center: Vector2, radius: float, dps: float, duration: float) -> int:
	var n := 0
	for i in positions.size():
		if positions[i].distance_to(center) <= radius + radii[i]:
			apply_dot(i, dps, duration)
			n += 1
	return n


## Aplica el degenerativo al primer enemigo tocado (proyectiles). Devuelve su id o -1.
func dot_one(center: Vector2, radius: float, ignore_ids: Dictionary, dps: float, duration: float) -> int:
	for i in positions.size():
		if not ignore_ids.has(ids[i]) and positions[i].distance_to(center) <= radius + radii[i]:
			apply_dot(i, dps, duration)
			return ids[i]
	return -1


## Daños degenerativos (corrupción, quemadura, veneno, sangrado) y duración de
## los demás estados. Electrocutado también amplifica estos daños.
func _update_dots(delta: float) -> void:
	for i in range(positions.size() - 1, -1, -1):
		var dps := 0.0
		if dot_time[i] > 0.0:
			dot_time[i] -= delta
			dps += dot_dps[i]
		if burn_time[i] > 0.0:
			burn_time[i] -= delta
			dps += burn_dps[i]
		if poison_time[i] > 0.0:
			poison_time[i] -= delta
			dps += poison_dps[i]
			if bleed_time[i] > 0.0:
				dps += poison_dps[i] * 0.5 * interaction_power   # Infección: envenenado y sangrando a la vez
		if bleed_time[i] > 0.0:
			bleed_time[i] -= delta
			dps += bleed_dps[i] * (Ailments.BLEED_MOVING_MULT if _is_moving(i) else 1.0)
		if shock_time[i] > 0.0:
			shock_time[i] -= delta
			dps *= 1.0 + shock_amp[i]
		chill_time[i] = maxf(0.0, chill_time[i] - delta)
		freeze_time[i] = maxf(0.0, freeze_time[i] - delta)
		if dps <= 0.0:
			continue
		var dmg := dps * delta
		last_damage_dealt += minf(dmg, lives[i])
		_count_damage(minf(dmg, lives[i]))
		lives[i] -= dmg
		if lives[i] <= 0.0:
			# Muere del degenerativo más fuerte: quemado (ceniza), envenenado o corrompido (se disuelve).
			_kill_type = "fire" if burn_dps[i] > 0.0 and burn_time[i] > 0.0 and burn_dps[i] >= poison_dps[i] \
				else ("chaos" if poison_time[i] > 0.0 or dot_time[i] > 0.0 else "physical")
			_kill(i)


## Aproximado: no está bloqueado, puede moverse y aún no ha llegado al jugador.
func _is_moving(i: int) -> bool:
	var foe := target_of(i)
	return speeds[i] > 0.0 and stuns[i] <= 0.0 and windups[i] <= 0.0 and foe != null \
		and positions[i].distance_to(foe.global_position) > radii[i] + Player.RADIUS + 8.0


func stun_in_radius(center: Vector2, radius: float, time: float) -> void:
	for i in positions.size():
		if positions[i].distance_to(center) <= radius + radii[i]:
			stun_index(i, time)


## Los únicos se aturden la mitad (los jefes no se quedan bloqueados medio combate).
func stun_index(i: int, time: float) -> void:
	var t := time * (0.5 if rarities[i] == Rarity.Enemy.UNIQUE else 1.0)
	stuns[i] = maxf(stuns[i], t)
	windups[i] = 0.0
	dashes[i] = 0.0
	casting.erase(ids[i])
	(traits[i] as Dictionary).erase("heavy_on")
	(traits[i] as Dictionary).erase("snipe_on")


## Índice del enemigo más cercano a `pos` (dentro de max_dist), ignorando ids; -1 si no hay.
func nearest_index(pos: Vector2, max_dist: float, ignore_ids: Dictionary = {}) -> int:
	var best := -1
	var best_d := max_dist
	for i in positions.size():
		if ignore_ids.has(ids[i]):
			continue
		var d := positions[i].distance_to(pos) - radii[i]
		if d <= best_d:
			best_d = d
			best = i
	return best


func index_of(id: int) -> int:
	for i in ids.size():
		if ids[i] == id:
			return i
	return -1


## Golpea a un enemigo concreto (cadenas). Devuelve su id.
func hit_index(i: int, min_damage: float, max_damage: float, crit_chance: float, crit_multiplier: float) -> int:
	last_damage_dealt = 0.0
	var id := ids[i]
	_damage(i, min_damage, max_damage, crit_chance, crit_multiplier)
	return id


## Para la telemetría: el daño suma al total y mantiene «en combate» 2 s más.
func _emit_callout(pos: Vector2, text: String, color: Color) -> void:
	if callout_events.size() >= 24:
		return
	var last := float(_last_callout_at.get(text, -9.0))
	if _clock - last < 0.28:
		return
	_last_callout_at[text] = _clock
	callout_events.append([pos, text, color])
	SoundMap.play_combo(text)
	Haptics.pulse("combo")


func _count_damage(amount: float) -> void:
	damage_total += amount
	_hurt_recently = 2.0
	if players.size() > 1:   # T257: en grupo, además, de quién es cada golpe
		var who: Player = attacker if attacker != null and is_instance_valid(attacker) else player
		if who != null:
			damage_by[who.get_instance_id()] = float(damage_by.get(who.get_instance_id(), 0.0)) + amount


## Daño hecho por cada jugador mientras hay más de uno: {id de instancia del jugador: total}.
var damage_by := {}


func damage_of(who: Player) -> float:
	return float(damage_by.get(who.get_instance_id(), 0.0)) if who != null else 0.0


## Segundos en combate (con daño en los últimos 2 s): los cuenta _physics_process.
func tick_combat_time(delta: float) -> void:
	if _hurt_recently > 0.0:
		_hurt_recently -= delta
		combat_time += delta


func _damage(i: int, min_damage: float, max_damage: float, crit_chance: float, crit_multiplier: float) -> void:
	if mirror:
		flashes[i] = FLASH_TIME * 0.5   # el daño de verdad lo decide el anfitrión; aquí, solo el parpadeo
		if attacker == null or attacker == player:
			_mirror_mine[ids[i]] = _clock   # le acabo de pegar yo: la vida que pierda ahora es cosa mía
		return
	if immune[i] == 1:
		flashes[i] = FLASH_TIME * 0.5
		immune_hit.emit(positions[i])
		return
	if not phase_shield.is_empty() and phase_shield.has(ids[i]):
		flashes[i] = FLASH_TIME * 0.5   # entre fases, el jefe es invulnerable
		return
	var damage := Sim.randf_range(min_damage, max_damage)
	var crit := false
	if Sim.randf() * 100.0 < crit_chance:
		damage *= crit_multiplier / 100.0
		crit = true
		crit_dealt.emit()
	if not hit_ailments.is_empty():
		var dtype := String(hit_ailments.get("type", ""))
		if dtype != "" and dtype != "none":
			damage *= 1.0 - resist_of(i, dtype) / 100.0
		var ailing := float(hit_ailments.get("ailing", 1.0))
		if ailing != 1.0 and not ailments_of(i).is_empty():
			damage *= ailing
		var stunned := float(hit_ailments.get("stunned", 1.0))   # nodos "contra aturdidos"
		if stunned != 1.0 and (stuns[i] > 0.0 or freeze_time[i] > 0.0):
			damage *= stunned
	if shock_time[i] > 0.0:
		damage *= 1.0 + shock_amp[i]
	if cold_cache:
		damage *= KeystoneRules.cold_cache_mult(not _cache_hit.has(ids[i]))
		_cache_hit[ids[i]] = true
	if not aura_fields.is_empty():
		damage *= 1.0 + _aura_effect(i, "damage_taken")
	if _tank_protected(i):
		damage *= 1.0 - ROLE_TANK_REDUCTION
	var dmg_type := String(hit_ailments.get("type", ""))
	var power := interaction_power
	if freeze_time[i] > 0.0 and dmg_type == "physical":
		# Rotura: un golpe físico a un enemigo congelado lo hace pedazos (+50 % y se acaba el hielo).
		damage *= 1.0 + 0.5 * power
		freeze_time[i] = 0.0
		_flashes_fx.append({"type": "circle", "pos": positions[i], "radius": radii[i] * 2.0, "time": 0.0, "color": Color("bfe8ff")})
		_state_sfx("shatter")
		_emit_callout(positions[i], "¡ROTURA!", Color("bfe8ff"))
	elif burn_time[i] > 0.0 and dmg_type == "cold":
		# Choque térmico: el frío sobre un enemigo en llamas hace un 40 % más y apaga la quemadura.
		damage *= 1.0 + 0.4 * power
		burn_time[i] = 0.0
		_flashes_fx.append({"type": "circle", "pos": positions[i], "radius": radii[i] * 1.8, "time": 0.0, "color": Color("c8e8ff")})
		_state_sfx("chill")
		_emit_callout(positions[i], "¡CHOQUE TÉRMICO!", Color("ff9e64"))
	elif shock_time[i] > 0.0 and dmg_type == "fire":
		# Sobrecarga: el fuego sobre un enemigo electrocutado hace saltar una explosión y gasta la descarga.
		_booms.append({"pos": positions[i], "damage": damage * 0.5 * power, "radius": 85.0})
		shock_time[i] = 0.0
		_emit_callout(positions[i], "¡SOBRECARGA!", Color("ffd84a"))
	elif chill_time[i] > 0.0 and dmg_type == "lightning":
		# Superconductor: el rayo sobre un enemigo helado salta en arcos a 2 enemigos
		# cercanos (40 % del golpe) y gasta el frío.
		_arcs.append({"from": i, "id": ids[i], "damage": damage * SUPERCONDUCTOR_DAMAGE * power})
		chill_time[i] = 0.0
		_emit_callout(positions[i], "¡SUPERCONDUCTOR!", Color("7fe8ff"))
	var traits_i: Dictionary = traits[i]
	if traits_i.has("shield") and float(traits_i["shield"]) > 0.0:
		var absorbed := minf(float(traits_i["shield"]), damage)
		traits_i["shield"] = float(traits_i["shield"]) - absorbed
		damage -= absorbed
		flashes[i] = FLASH_TIME
		if damage <= 0.0:
			return
	var hitter: Player = attacker if attacker != null and is_instance_valid(attacker) else player
	if players.size() > 1 and hitter != null:
		traits_i["grudge"] = hitter.get_instance_id()   # se acuerda de quién le pegó
		traits_i["grudge_until"] = _clock + GRUDGE_TIME
	if traits_i.has("affixes") and hitter != null and not hit_ailments.is_empty():
		for aid in traits_i["affixes"]:
			var reflect := float(affix_defs().get(aid, {}).get("reflect", 0.0))
			if reflect > 0.0 and hitter.is_alive():
				hitter.take_damage(minf(damage * reflect, hitter.max_life() * 0.1), {
					"source": "%s (Reflejo)" % shown_name(i),
					"affixes": (traits_i.get("affixes", []) as Array).duplicate(),
					"damage_type": dmg_type,
				})
	last_damage_dealt += minf(damage, lives[i])
	_count_damage(minf(damage, lives[i]))
	if number_events.size() < 200:
		# Números de daño (T97); el tipo, para el muñeco (T212); y si el golpe es de un compañero (T259b: se pinta discreto).
		number_events.append([positions[i], damage, crit, ids[i], dmg_type, players.size() > 1 and hitter != null and hitter != player])
	lives[i] -= damage
	flashes[i] = FLASH_TIME
	if lives[i] <= 0.0:
		_kill_type = String(hit_ailments.get("type", "physical"))
		if crit:
			Sfx.play("crit_click", -6.0)
		_kill(i)
		return
	_hit_feedback(i, damage, crit)
	_knock(i, damage, crit)
	if not hit_ailments.is_empty() and damage > 0.0:
		_roll_ailments(i, damage)


## Retroceso: el golpe empuja al enemigo lejos del jugador, más cuanto más vida
## le quita. Las élites lo notan un tercio; los únicos y los estáticos, nada.
func _knock(i: int, damage: float, crit := false) -> void:
	var from: Player = attacker if attacker != null and is_instance_valid(attacker) else player
	if from == null:
		return
	var away := positions[i] - from.global_position
	if away == Vector2.ZERO:
		return
	if crit:
		_recoils[ids[i]] = {"t": RECOIL_TIME, "dir": away.normalized()}   # el respingo se ve hasta en los jefes
	if speeds[i] <= 0.0 or rarities[i] == Rarity.Enemy.UNIQUE:
		return
	var push := clampf(damage / maxf(1.0, max_lives[i]) * 3.0, 0.15, 1.0) * KNOCK_SPEED
	if crit:
		push = maxf(push * 1.6, KNOCK_SPEED * 0.6)   # un crítico empuja más
	if rarities[i] == Rarity.Enemy.ELITE:
		push *= 0.35
	knocks[i] = (knocks[i] + away.normalized() * push).limit_length(KNOCK_SPEED)


## Empuje en área (Force Push): aleja de `center` a los enemigos del radio con
## `strength` veces el retroceso máximo. Las élites un tercio; los únicos y los estáticos, nada.
func push_in_radius(center: Vector2, radius: float, strength: float) -> void:
	for i in positions.size():
		if speeds[i] <= 0.0 or rarities[i] == Rarity.Enemy.UNIQUE or positions[i].distance_to(center) > radius + radii[i]:
			continue
		var away := positions[i] - center
		if away == Vector2.ZERO:
			away = Vector2.RIGHT
		var push := KNOCK_SPEED * strength * (0.35 if rarities[i] == Rarity.Enemy.ELITE else 1.0)
		knocks[i] = (knocks[i] + away.normalized() * push).limit_length(KNOCK_SPEED * maxf(1.0, strength))


## Tira los dados de cada estado alterado del golpe en curso (hit_ailments).
func _roll_ailments(i: int, damage: float) -> void:
	var chances: Dictionary = hit_ailments.get("chances", {})
	var effect := float(hit_ailments.get("effect", 1.0))
	var dur := float(hit_ailments.get("duration", 1.0))
	for id in chances:
		if Sim.randf() * 100.0 >= float(chances[id]):
			continue
		apply_ailment(i, id, damage, effect, dur)


## Aplica un estado a un enemigo. `damage`: golpe que lo causa (base de los
## degenerativos). Los únicos lo sufren la mitad de tiempo.
func apply_ailment(i: int, id: String, damage: float, effect := 1.0, duration_mult := 1.0) -> void:
	if immune[i] == 1 or is_immune_to(i, id):
		return
	_state_sfx(id)
	var t: float = Ailments.DURATION.get(id, 2.0) * duration_mult * (0.5 if rarities[i] == Rarity.Enemy.UNIQUE else 1.0)
	var dps: float = damage * float(Ailments.DOT_FRACTION.get(id, 0.0)) * effect
	if AILMENT_ELEMENT.has(id):
		dps *= 1.0 - resist_of(i, AILMENT_ELEMENT[id]) / 100.0
	match id:
		Ailments.BURN:
			# La quemadura más fuerte manda; renueva la duración.
			burn_dps[i] = maxf(burn_dps[i] if burn_time[i] > 0.0 else 0.0, dps)
			burn_time[i] = maxf(burn_time[i], t)
		Ailments.SHOCK:
			shock_amp[i] = maxf(shock_amp[i] if shock_time[i] > 0.0 else 0.0, Ailments.SHOCK_AMP * effect)
			shock_time[i] = maxf(shock_time[i], t)
		Ailments.CHILL:
			chill_time[i] = maxf(chill_time[i], t)
		Ailments.FREEZE:
			freeze_time[i] = maxf(freeze_time[i], t)
			stun_index(i, t * (2.0 if rarities[i] == Rarity.Enemy.UNIQUE else 1.0))   # stun_index ya lo reduce a la mitad
		Ailments.POISON:
			# El veneno se acumula: cada aplicación suma (hasta POISON_MAX_STACKS).
			if poison_time[i] <= 0.0:
				poison_dps[i] = 0.0
				poison_stacks[i] = 0
			if poison_stacks[i] < Ailments.POISON_MAX_STACKS:
				poison_stacks[i] += 1
				poison_dps[i] += dps
			else:
				poison_dps[i] = maxf(poison_dps[i], dps * Ailments.POISON_MAX_STACKS)
			poison_time[i] = maxf(poison_time[i], t)
		Ailments.BLEED:
			bleed_dps[i] = maxf(bleed_dps[i] if bleed_time[i] > 0.0 else 0.0, dps)
			bleed_time[i] = maxf(bleed_time[i], t)


## Estados activos del enemigo i: [{id, time, stacks}] (para el HUD y su dibujo).
func ailments_of(i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if freeze_time[i] > 0.0:
		out.append({"id": Ailments.FREEZE, "time": freeze_time[i]})
	elif stuns[i] > 0.0:
		out.append({"id": "stun", "time": stuns[i]})
	if burn_time[i] > 0.0:
		out.append({"id": Ailments.BURN, "time": burn_time[i]})
	if shock_time[i] > 0.0:
		out.append({"id": Ailments.SHOCK, "time": shock_time[i]})
	if chill_time[i] > 0.0:
		out.append({"id": Ailments.CHILL, "time": chill_time[i]})
	if poison_time[i] > 0.0:
		out.append({"id": Ailments.POISON, "time": poison_time[i], "stacks": poison_stacks[i]})
	if bleed_time[i] > 0.0:
		out.append({"id": Ailments.BLEED, "time": bleed_time[i]})
	if dot_time[i] > 0.0:
		out.append({"id": "corrupt", "time": dot_time[i]})
	return out


## Enemigo bajo el cursor (o el más cercano a `pos` a menos de `slack` de su borde); -1 si no hay.
func hover_index(pos: Vector2, slack := 14.0) -> int:
	var best := -1
	var best_d := INF
	for i in positions.size():
		var d := positions[i].distance_to(pos) - visual_radius(radii[i])
		if d <= slack and d < best_d:
			best_d = d
			best = i
	return best


func is_in_safe_zone(pos: Vector2) -> bool:
	return safe_radius > 0.0 and pos.distance_to(safe_center) < safe_radius


# --- Espejo (T258): los enemigos del anfitrión, en la pantalla del invitado ---

## Este gestor no simula: enseña lo que le llega del anfitrión (NetCombat). Ni IA, ni
## daño, ni muertes propias; los golpes locales solo hacen parpadear al enemigo.
var mirror := false
## El id del último enemigo que murió por `_kill` (0 fuera de ese momento): NetCombat lo
## usa para decirles a los invitados cuál fue.
var last_killed_id := 0
var last_kill_kind := ""
## Murió en el anfitrión un enemigo que yo enseñaba (para el sonido y lo que haga el mundo).
signal mirror_died(id: int, pos: Vector2, rarity: int, type_id: String)
## Hacia dónde va cada enemigo espejo: {id: posición del anfitrión}.
var _mirror_goal := {}
## Cuándo le pegué yo por última vez a cada enemigo espejo, y cuánto dura esa autoría.
var _mirror_mine := {}
const MIRROR_MINE_TIME := 0.7
const MIRROR_SMOOTH := 14.0
## Más lejos que esto de donde dice el anfitrión, salta en vez de deslizarse.
const MIRROR_SNAP := 260.0
const MIRROR_FLAG_LEFT := 1
const MIRROR_FLAG_STUN := 2
const MIRROR_FLAG_FROZEN := 4
const MIRROR_FLAG_WINDUP := 8
const MIRROR_FLAG_DASH := 16
const MIRROR_FLAG_IMMUNE := 32


## Lo que un invitado necesita saber de un enemigo para dibujarlo (una vez por enemigo).
func mirror_info(i: int) -> Dictionary:
	var all_types := enemy_types()
	var tr: Dictionary = traits[i]
	return {"id": ids[i], "pos": positions[i], "life": lives[i], "max_life": max_lives[i], "radius": radii[i], "rarity": rarities[i],
		"type": String(all_types[types[i]].get("id", "")) if types[i] < all_types.size() else "", "name": names[i],
		"affixes": tr.get("affixes", []).duplicate(), "role": String(tr.get("role", ""))}


## El estado de un enemigo en una instantánea: banderas de MIRROR_FLAG_*.
func mirror_flags(i: int) -> int:
	return (MIRROR_FLAG_LEFT if facings[i] > 0.5 else 0) | (MIRROR_FLAG_STUN if stuns[i] > 0.0 else 0) \
		| (MIRROR_FLAG_FROZEN if freeze_time[i] > 0.0 else 0) | (MIRROR_FLAG_WINDUP if windups[i] > 0.0 else 0) \
		| (MIRROR_FLAG_DASH if dashes[i] > 0.0 else 0) | (MIRROR_FLAG_IMMUNE if immune[i] == 1 or phase_shield.has(ids[i]) else 0)


## Pone un enemigo del anfitrión (lo que llega de `mirror_info`, de otro equipo: se sanea).
func mirror_add(info: Variant) -> bool:
	if not (info is Dictionary) or not (info.get("pos") is Vector2) or not (info["pos"] as Vector2).is_finite():
		return false
	var id := int(info.get("id", 0)) if (info.get("id") is int or info.get("id") is float) else 0
	if id <= 0 or index_of(id) != -1:
		return false
	var type_index := type_index_of(String(info.get("type", ""))) if info.get("type") is String else -1
	if type_index < 0:
		return false
	var number := func(key: String, fallback: float, low: float, high: float) -> float:
		var v: Variant = info.get(key)
		return clampf(float(v), low, high) if (v is float or v is int) and is_finite(float(v)) else fallback
	var tr := {}
	var affixes: Array = []
	if info.get("affixes") is Array:
		for aid in info["affixes"]:
			if aid is String and affix_defs().has(aid) and affixes.size() < 8:
				affixes.append(aid)
	if not affixes.is_empty():
		tr["affixes"] = affixes
	if info.get("role") is String and ROLES.has(info["role"]):
		tr["role"] = info["role"]
	var max_life: float = number.call("max_life", 1.0, 1.0, 1.0e12)
	restore([{"pos": info["pos"], "life": number.call("life", max_life, 0.0, max_life), "max_life": max_life, "damage": 0.0, "speed": 0.0,
		"radius": number.call("radius", 14.0, 4.0, 400.0), "rarity": int(number.call("rarity", 0.0, 0.0, 3.0)), "type": type_index,
		"name": String(info.get("name", "")).left(80) if info.get("name") is String else "", "immune": 0, "traits": tr}])
	ids[ids.size() - 1] = id
	_mirror_goal[id] = info["pos"]
	return true


## Lo que dice la última instantánea de un enemigo que ya enseño.
func mirror_state(id: int, pos: Vector2, life_fraction: float, flags: int, dir: Vector2) -> void:
	var i := index_of(id)
	if i == -1 or not pos.is_finite():
		return
	_mirror_goal[id] = pos
	var life := clampf(life_fraction, 0.0, 1.0) * max_lives[i]
	if life < lives[i] - 0.5:
		flashes[i] = FLASH_TIME
		if number_events.size() < 200:
			# (En el espejo no se sabe de quién es cada golpe: es mío si acabo de pegarle yo.)
			number_events.append([positions[i], lives[i] - life, false, id, "", _clock - float(_mirror_mine.get(id, -9.0)) > MIRROR_MINE_TIME])
	lives[i] = life
	facings[i] = 1.0 if flags & MIRROR_FLAG_LEFT else 0.0
	stuns[i] = 0.3 if flags & MIRROR_FLAG_STUN else 0.0
	freeze_time[i] = 0.3 if flags & MIRROR_FLAG_FROZEN else 0.0
	windups[i] = 0.3 if flags & MIRROR_FLAG_WINDUP else 0.0
	dashes[i] = 0.3 if flags & MIRROR_FLAG_DASH else 0.0
	immune[i] = 1 if flags & MIRROR_FLAG_IMMUNE else 0
	if dir.is_finite() and dir != Vector2.ZERO:
		attack_dirs[i] = dir.normalized()


## Se fue sin morir (cambio de zona, limpieza): desaparece sin más.
func mirror_remove(id: int) -> void:
	var i := index_of(id)
	_mirror_goal.erase(id)
	_mirror_mine.erase(id)
	if i != -1:
		_remove(i)


## Murió en el anfitrión: aquí cae con su muerte de siempre (efecto, cadáver y sonido).
func mirror_kill(id: int, kind: String) -> void:
	var i := index_of(id)
	_mirror_goal.erase(id)
	if i == -1:
		return
	var all_types := enemy_types()
	var type_id := String(all_types[types[i]].get("id", "")) if types[i] < all_types.size() else ""
	var pos := positions[i]
	var rarity := rarities[i]
	_kill_type = kind if kind in RESIST_TYPES else "physical"
	_death_feedback(i)
	_remove(i)
	mirror_died.emit(id, pos, rarity, type_id)


func _mirror_step(delta: float) -> void:
	var k := 1.0 - exp(-MIRROR_SMOOTH * delta)
	for i in positions.size():
		var goal: Vector2 = _mirror_goal.get(ids[i], positions[i])
		positions[i] = goal if positions[i].distance_squared_to(goal) > MIRROR_SNAP * MIRROR_SNAP else positions[i].lerp(goal, k)
		flashes[i] = maxf(0.0, flashes[i] - delta)
	# Lo que vuela y lo que avisa sigue su curso entre dos instantáneas (sin hacer daño).
	for pr in projectiles:
		pr["pos"] += pr["vel"] * delta
		pr["life"] -= delta
	projectiles.assign(projectiles.filter(func(pr: Dictionary) -> bool: return pr["life"] > 0.0))
	for h in hazards:
		h["time"] += delta
	for pool in pools:
		pool["life"] -= delta
	pools.assign(pools.filter(func(pool: Dictionary) -> bool: return pool["life"] > 0.0))
	for fx in _flashes_fx:
		fx["time"] += delta
	_flashes_fx.assign(_flashes_fx.filter(func(fx: Dictionary) -> bool: return fx["time"] < 0.25))


func _physics_process__body(delta: float) -> void:
	if frozen:
		return
	_clock += delta
	if mirror:
		_mirror_step(delta)
		return
	tick_combat_time(delta)
	var prof_pre := Time.get_ticks_usec()
	var n := positions.size()
	_update_projectiles(delta)
	_update_hazards(delta)
	_update_pools(delta)
	_update_dots(delta)
	_update_phases(delta)
	_update_channels(delta)
	_update_affixes(delta)
	_update_commanders()
	_update_booms()
	n = positions.size()
	if n == 0 or player == null:
		last_simulation_ms = 0.0
		return
	Prof.add(&"enemy_manager.física · proyectiles y estados", prof_pre)
	var started := Time.get_ticks_usec()
	dormant_last = 0
	_rebuild_grid()
	if not _alerts.is_empty():
		_spread_alerts(delta)
	_tank_spots.clear()
	for k in positions.size():
		if (traits[k] as Dictionary).get("role", "") == "tank":
			_tank_spots.append(positions[k])
	# Con varios jugadores cada enemigo tiene el suyo (T255); con uno, es siempre él.
	var multi := players.size() > 1
	var foe := player
	var player_pos := player.global_position
	# En el campamento el jugador es intocable: los enemigos ni le persiguen.
	var hunting := player.is_alive() and not is_in_safe_zone(player_pos)
	var all_types := enemy_types()
	var i := 0
	while i < positions.size():
		var pos := positions[i]
		var r := radii[i]
		if multi:
			foe = target_of(i)
			player_pos = foe.global_position
			hunting = _huntable(foe)
		var to_player := player_pos - pos
		var dist := to_player.length()
		# (T279) Lejos de su objetivo y sin nada pendiente, solo corre su reloj: no se separa de
		# los vecinos ni mira obstáculos. Uno de cada DORMANT_EVERY pasos lo hace entero (por si
		# una invocación se le acerca o quedó encima de otro al aparecer).
		if dist > aggro_range * DORMANT_RANGE and (i + Engine.get_physics_frames()) % DORMANT_EVERY != 0 and stuns[i] <= 0.0 \
				and dashes[i] <= 0.0 and windups[i] <= 0.0 and knocks[i] == Vector2.ZERO and (casting.is_empty() or not casting.has(ids[i])):
			cooldowns[i] -= delta
			flashes[i] = maxf(0.0, flashes[i] - delta)
			dormant_last += 1
			i += 1
			continue
		var reach := r + Player.RADIUS + 2.0
		# Objetivo: el jugador, salvo que un aliado (invocación) esté más a mano o provoque.
		var ally := _pick_ally(pos, dist, _hunts_allies(i)) if hunting and not allies.is_empty() else -1
		var target_pos := player_pos if ally == -1 else (allies[ally]["pos"] as Vector2)
		var to_target := target_pos - pos
		var tdist := to_target.length()
		var treach := reach if ally == -1 else r + float(allies[ally].get("radius", 12.0)) + 2.0
		var atk: Dictionary = all_types[types[i]].get("attack", {}) if types[i] < all_types.size() else {}
		var kind: String = atk.get("kind", "melee")
		var move := Vector2.ZERO
		# Helado: todo va más lento (movimiento, recarga y preparación de ataques).
		var tempo := (1.0 - Ailments.CHILL_SLOW) if chill_time[i] > 0.0 else 1.0
		if not aura_fields.is_empty():
			tempo *= 1.0 - _aura_effect(i, "slow")
		cooldowns[i] -= delta * tempo
		flashes[i] = maxf(0.0, flashes[i] - delta)
		var tr_i: Dictionary = traits[i]
		if tr_i.has("heavy"):
			tr_i["heavy"] = float(tr_i["heavy"]) - delta * tempo
		if tr_i.has("quote_t") and float(tr_i["quote_t"]) > 0.0:
			tr_i["quote_t"] = float(tr_i["quote_t"]) - delta

		if stuns[i] > 0.0:
			stuns[i] -= delta
		elif dashes[i] > 0.0:
			# Embestida: en línea recta, golpea una vez a lo que toque.
			dashes[i] -= delta
			move = attack_dirs[i] * float(atk.get("dash_speed", 600.0)) * tempo
			var half_w := float(atk.get("width", 30.0)) * 0.5
			if dash_hit[i] == 0 and hunting and dist <= reach + half_w:
				dash_hit[i] = 1
				_hit_player(i, damages[i] * float(atk.get("damage_mult", 1.0)))
			elif dash_hit[i] == 0 and _damage_allies_near(pos, r + half_w, damages[i] * float(atk.get("damage_mult", 1.0)), true):
				dash_hit[i] = 1
		elif windups[i] > 0.0:
			windups[i] -= delta * tempo
			if windups[i] <= 0.0 and tr_i.get("heavy_on", false):
				tr_i.erase("heavy_on")
				if hunting:
					_lunge_to(i, target_pos, 1.6)
					_resolve_heavy(i)
			elif windups[i] <= 0.0 and tr_i.get("snipe_on", false):
				tr_i.erase("snipe_on")
				if hunting:
					_lunge_to(i, target_pos, -0.8)
					_resolve_snipe(i)
			elif windups[i] <= 0.0 and hunting:
				# Los que disparan retroceden (culatazo); el resto embiste hacia el objetivo.
				_lunge_to(i, target_pos, -0.6 if String(atk.get("kind", "")) in RECOIL_ATTACKS else 1.0)
				_resolve_attack(i, atk, target_pos)
				pos = positions[i]   # el teletransporte mueve al enemigo
		elif casting.has(ids[i]):
			var cast: Dictionary = casting[ids[i]]
			cast["time"] -= delta * tempo
			if cast["time"] <= 0.0:
				casting.erase(ids[i])
				if hunting:
					_resolve_ability(i, cast["def"], cast["target"], float(cast.get("offset", Sim.randf() * TAU)))
		elif hunting and tdist < aggro_range and (not tr_i.has("asleep") or _wakes(i, tr_i, tdist)):
			facings[i] = 1.0 if to_target.x < 0.0 else 0.0
			if tr_i.has("quote_t") and float(tr_i["quote_t"]) < 0.0 and dist < aggro_range * 0.7:
				tr_i["quote_t"] = QUOTE_TIME   # te ha visto: suelta su frase
			var react: Variant = _react(i, tr_i, delta, to_target, tdist)
			var started_ability := false
			if react is Vector2:
				move = (react as Vector2) * tempo   # reacciona a su estado: no ataca ni sigue su rol
				started_ability = true
			else:
				started_ability = _try_ability(i, delta, dist, player_pos)
			var role := String(tr_i.get("role", ""))
			if role != "" and not started_ability:
				var role_move: Variant = _role_step(i, tr_i, role, delta, to_target, tdist, treach, ally == -1)
				if role_move is Vector2:
					move = (role_move as Vector2) * tempo
					started_ability = true   # el rol ya decidió el movimiento
			if not started_ability and tr_i.has("heavy") and float(tr_i["heavy"]) <= 0.0 and ally == -1 \
					and dist <= _heavy_radius(i) * 0.75:
				# Golpe pesado: se para, avisa en el suelo y golpea fuerte (esquivable).
				tr_i["heavy"] = HEAVY_COOLDOWN
				tr_i["heavy_on"] = true
				windups[i] = HEAVY_WINDUP
				attack_dirs[i] = to_player / maxf(dist, 0.001)
			elif not started_ability:
				move = _decide(i, atk, kind, to_target, tdist, treach, target_pos) * tempo

		# Separación entre enemigos (rejilla espacial: solo celdas vecinas).
		var push := Vector2.ZERO
		var cell := _cell_of(pos)
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var bucket = _grid.get(cell + Vector2i(dx, dy))
				if bucket == null:
					continue
				for j: int in bucket:
					if j == i or j >= positions.size():
						continue
					var diff := pos - positions[j]
					var min_dist := r + radii[j]
					var d2 := diff.length_squared()
					if d2 < min_dist * min_dist and d2 > 0.0001:
						var d := sqrt(d2)
						push += diff / d * (min_dist - d)
		# Estáticos (candados...): no se mueven ni se dejan empujar; es el jugador quien choca con ellos.
		if speeds[i] <= 0.0:
			if multi:
				for other in players:
					var off := other.global_position - pos
					if off.length() < reach and off.length() > 0.001:
						other.global_position = pos + off.normalized() * reach
			elif dist < reach and dist > 0.001:
				player.global_position = pos + to_player / dist * reach
			i += 1
			continue
		# No se meten dentro del jugador.
		if dist < reach and dist > 0.001:
			push -= to_player / dist * (reach - dist)
		var new_pos := pos + move * delta + push * 0.5
		if knocks[i] != Vector2.ZERO:
			new_pos += knocks[i] * delta
			knocks[i] *= exp(-KNOCK_DECAY * delta)
			if knocks[i].length_squared() < 4.0:
				knocks[i] = Vector2.ZERO
		# Ni dentro del campamento.
		if safe_radius > 0.0:
			var from_safe := new_pos - safe_center
			if from_safe.length() < safe_radius + r:
				new_pos = safe_center + from_safe.normalized() * (safe_radius + r)
		for o: Vector3 in _obstacles_near(new_pos, r):
			var away := new_pos - Vector2(o.x, o.y)
			var min_d := o.z + r
			if away.length_squared() < min_d * min_d:
				new_pos = Vector2(o.x, o.y) + away.normalized() * min_d
				dashes[i] = 0.0  # una embestida se para al chocar
		new_pos = new_pos.clamp(bounds.position + Vector2(r, r), bounds.end - Vector2(r, r))
		positions[i] = walk_clamp.call(new_pos, r) if walk_clamp.is_valid() else new_pos

		# Cuerpo a cuerpo por contacto (los que no tienen ataque especial).
		if kind == "melee" and stuns[i] <= 0.0 and windups[i] <= 0.0 and hunting and cooldowns[i] <= 0.0 \
				and not String(tr_i.get("role", "")) in ["healer", "sniper"]:
			if ally != -1 and tdist <= treach + 6.0:
				cooldowns[i] = ATTACK_INTERVAL
				_lunge_to(i, target_pos)
				_damage_ally(ally, damages[i])
			elif dist <= reach + 6.0:
				# (T284) Con multitud, pegan por turnos: como mucho MELEE_SLOTS golpes por intervalo a cada jugador.
				if not crowd_rules or rarities[i] >= Rarity.Enemy.ELITE or _turn(foe, MELEE_SLOTS, ATTACK_INTERVAL):
					cooldowns[i] = ATTACK_INTERVAL
					_lunge_to(i, player_pos)
					_hit_player(i, damages[i])
					melee_hits_total += 1
				else:
					cooldowns[i] = Sim.randf_range(0.15, 0.45)   # espera su hueco
		i += 1
	last_simulation_ms = (Time.get_ticks_usec() - started) / 1000.0


## Aliado al que irá el enemigo en `pos` (o -1 = el jugador): el que provoca
## (golem) dentro de su radio, o uno claramente más cerca que el jugador. Los
## cazadores (`hunter`) van a por la invocación más cercana aunque estés tú más cerca.
func _pick_ally(pos: Vector2, player_dist: float, hunter := false) -> int:
	var best := -1
	var best_d := INF
	for k in allies.size():
		var a: Dictionary = allies[k]
		if float(a.get("life", 0.0)) <= 0.0:
			continue
		if a.get("device", false) and not hunter:
			continue   # a las torretas solo van los cazadores de invocaciones
		var d := pos.distance_to(a["pos"])
		var taunting := d <= float(a.get("taunt", 0.0))
		if (taunting or d < player_dist * 0.7 or (hunter and d < aggro_range)) and d < best_d:
			best_d = d
			best = k
			if taunting:
				best_d = -1.0   # la provocación gana a cualquier otro
	return best


## Animación de ataque: una embestida corta hacia el objetivo (la dibuja _process).
## `amount`: 1 = embestida hacia el objetivo; negativo = retroceso al disparar.
func _lunge_to(i: int, target: Vector2, amount := 1.0) -> void:
	var dir := (target - positions[i]).normalized()
	_lunges[ids[i]] = {"t": LUNGE_TIME, "dir": (dir if dir != Vector2.ZERO else Vector2.RIGHT) * amount}


## ¿Prioriza a las invocaciones? Tipos con hunts_allies (gusanos, IRQ) y los que
## llevan una carga explosiva (Explosivo, Termonuclear), que buscan torretas y robots.
func _hunts_allies(i: int) -> bool:
	var all_types := enemy_types()
	if types[i] < all_types.size() and bool(all_types[types[i]].get("hunts_allies", false)):
		return true
	for aid in traits[i].get("affixes", []):
		if affix_defs().get(aid, {}).has("death_explosion"):
			return true
	return false


func _damage_ally(k: int, amount: float) -> void:
	var a: Dictionary = allies[k]
	a["life"] = float(a["life"]) - amount * (1.0 - float(a.get("reduction", 0.0)))
	a["hurt"] = 0.15


## Daña a los aliados a menos de `radius` de `center`. `only_one`: al primero.
func _damage_allies_near(center: Vector2, radius: float, amount: float, only_one := false) -> bool:
	var any := false
	for k in allies.size():
		var a: Dictionary = allies[k]
		if float(a.get("life", 0.0)) > 0.0 and center.distance_to(a["pos"]) <= radius + float(a.get("radius", 12.0)):
			_damage_ally(k, amount)
			any = true
			if only_one:
				return true
	return any


## Movimiento y, si toca, inicio del ataque telegrafiado según el tipo.
## `to_player`/`dist`/`reach`: respecto al objetivo actual (jugador o aliado en `target_pos`).
func _decide(i: int, atk: Dictionary, kind: String, to_player: Vector2, dist: float, reach: float, target_pos: Vector2) -> Vector2:
	var dir := to_player / maxf(dist, 0.001)
	var speed := speeds[i]
	if not _commanders.is_empty():
		speed *= 1.0 + float(command_bonus(i)["speed"])
	match kind:
		"ranged":
			var keep := float(atk.get("keep_distance", 280.0))
			if dist <= float(atk.get("range", 420.0)) and cooldowns[i] <= 0.0 \
					and (not crowd_rules or rarities[i] >= Rarity.Enemy.ELITE or _turn(&"ranged", RANGED_SLOTS, RANGED_WINDOW)):
				_start_windup(i, atk, dir)
				return Vector2.ZERO
			if dist > keep + 40.0:
				return dir * speed
			if dist < keep - 70.0:
				return -dir * speed * 0.8   # se aleja (kiting)
			return dir.orthogonal() * speed * 0.4 * (1.0 if ids[i] % 2 == 0 else -1.0)  # se mueve de lado
		"summon", "seeker", "lob_pool":
			# A distancia, como los de "ranged"; el invocador no supera su tope de esbirros.
			var keep_d := float(atk.get("keep_distance", 300.0))
			var ready := cooldowns[i] <= 0.0 and dist <= float(atk.get("range", 450.0))
			if ready and kind == "summon" and count_type(String(atk.get("type", "proceso_fantasma"))) >= int(atk.get("max_alive", 8)):
				ready = false
			if ready:
				_start_windup(i, atk, dir)
				if kind == "lob_pool":
					attack_dirs[i] = target_pos   # el charco cae donde estabas
				return Vector2.ZERO
			if dist > keep_d + 40.0:
				return dir * speed
			if dist < keep_d - 70.0:
				return -dir * speed * 0.8
			return dir.orthogonal() * speed * 0.4 * (1.0 if ids[i] % 2 == 0 else -1.0)
		"none":
			return Vector2.ZERO   # candados, torres... no se mueven ni atacan
		"blink":
			# Se teletransporta cerca del jugador cada poco (telegrafiado en el destino).
			if cooldowns[i] <= 0.0 and dist < float(atk.get("range", 600.0)):
				var dest := positions[i] + Vector2.from_angle(Sim.randf() * TAU) * Sim.randf_range(150.0, float(atk.get("jump", 380.0)))
				if walk_clamp.is_valid():
					dest = walk_clamp.call(dest, radii[i])
				attack_dirs[i] = dest
				windups[i] = float(atk.get("windup", 0.5))
				cooldowns[i] = float(atk.get("cooldown", 2.5)) + windups[i]
				return Vector2.ZERO
			return dir * speed if dist > reach else Vector2.ZERO
		"charge", "slam", "cone":
			var trigger := float(atk.get("range", 120.0))
			if dist <= trigger and cooldowns[i] <= 0.0 \
					and (not crowd_rules or rarities[i] >= Rarity.Enemy.ELITE or _turn(&"special", SPECIAL_SLOTS, SPECIAL_WINDOW)):
				_start_windup(i, atk, dir)
				return Vector2.ZERO
			if dist > reach:
				return dir * speed
			return Vector2.ZERO
	# Cuerpo a cuerpo normal: persigue hasta tocar.
	return dir * speed if dist > reach else Vector2.ZERO


## Comportamiento del rol: devuelve el movimiento (Vector2) o null para el normal
## de su tipo. `vs_player`: su objetivo es el jugador (no una invocación).
func _role_step(i: int, tr_i: Dictionary, role: String, delta: float, to_target: Vector2, dist: float, reach: float, vs_player: bool) -> Variant:
	tr_i["role_t"] = float(tr_i.get("role_t", 0.0)) - delta
	var dir := to_target / maxf(dist, 0.001)
	match role:
		"healer":
			if float(tr_i["role_t"]) <= 0.0:
				tr_i["role_t"] = ROLE_HEAL_INTERVAL
				_heal_around(i)
			return _keep_distance(i, dir, dist, ROLE_KEEP["healer"])
		"sniper":
			if vs_player and cooldowns[i] <= 0.0 and dist <= ROLE_SNIPE_RANGE:
				cooldowns[i] = ROLE_SNIPE_COOLDOWN + ROLE_SNIPE_WINDUP
				windups[i] = ROLE_SNIPE_WINDUP
				attack_dirs[i] = dir
				tr_i["snipe_on"] = true
				return Vector2.ZERO
			return _keep_distance(i, dir, dist, ROLE_KEEP["sniper"])
		"swarm":
			# Rodean: cada uno entra por su lado (según su id) y cierra al final.
			if dist <= reach:
				return Vector2.ZERO
			var side := 1.0 if ids[i] % 2 == 0 else -1.0
			var flank := clampf((dist - reach) / 220.0, 0.0, 1.0) * 0.9
			return (dir + dir.orthogonal() * side * flank).normalized() * speeds[i]
	return null


func _keep_distance(i: int, dir: Vector2, dist: float, keep: float) -> Vector2:
	if dist > keep + 50.0:
		return dir * speeds[i]
	if dist < keep - 60.0:
		return -dir * speeds[i] * 0.85
	return dir.orthogonal() * speeds[i] * 0.35 * (1.0 if ids[i] % 2 == 0 else -1.0)


## Sanador: cura a los heridos de alrededor (y a sí mismo un poco), con un rayo verde.
func _heal_around(i: int) -> void:
	var healed := 0
	for k in positions.size():
		if k == i or lives[k] >= max_lives[k] or positions[k].distance_to(positions[i]) > ROLE_HEAL_RADIUS:
			continue
		lives[k] = minf(max_lives[k], lives[k] + max_lives[k] * ROLE_HEAL_FRACTION)
		_flashes_fx.append({"type": "beam", "pos": positions[i], "end": positions[k], "radius": 3.0, "time": 0.0, "color": ROLE_COLORS["healer"]})
		healed += 1
		if healed >= 5:
			break
	lives[i] = minf(max_lives[i], lives[i] + max_lives[i] * ROLE_HEAL_FRACTION * 0.5)
	if healed > 0:
		_flashes_fx.append({"type": "circle", "pos": positions[i], "radius": ROLE_HEAL_RADIUS * 0.4, "time": 0.0, "color": ROLE_COLORS["healer"]})
		Sfx.play("heal", -14.0, 1.2)


## Tiro del francotirador: un proyectil muy rápido en la dirección avisada.
func _resolve_snipe(i: int) -> void:
	projectiles.append({"pos": positions[i] + attack_dirs[i] * (radii[i] + 6.0), "vel": attack_dirs[i] * 1100.0,
		"damage": damages[i] * ROLE_SNIPE_DAMAGE, "radius": 6.0, "life": ROLE_SNIPE_RANGE / 1100.0 + 0.2,
		"color": ROLE_COLORS["sniper"], "src": ids[i]})
	Sfx.play("projectile", -8.0, 0.7)


## ¿Lo protege un guardián cercano? (los guardianes no se protegen entre sí).
func _tank_protected(i: int) -> bool:
	if _tank_spots.is_empty() or role_of(i) == "tank":
		return false
	for p in _tank_spots:
		if p.distance_to(positions[i]) <= ROLE_TANK_RADIUS:
			return true
	return false


## Radio del golpe pesado (crece con el tamaño del enemigo).
func _heavy_radius(i: int) -> float:
	return HEAVY_RADIUS + radii[i] * 1.5


## Golpe pesado de un raro o único: todo lo que esté en el círculo avisado recibe
## HEAVY_DAMAGE veces su daño (la esquiva lo evita entero).
func _resolve_heavy(i: int) -> void:
	var pos := positions[i]
	var radius := _heavy_radius(i)
	var damage := damages[i] * HEAVY_DAMAGE
	_flashes_fx.append({"type": "circle", "pos": pos, "radius": radius, "time": 0.0, "color": TELEGRAPH})
	for victim in foes():
		if pos.distance_to(victim.global_position) <= radius + Player.RADIUS:
			_hit_player(i, damage, victim)
	_damage_allies_near(pos, radius, damage)
	if player and pos.distance_to(player.global_position) < 700.0:
		player.camera_shake(5.0, 0.22)
	Sfx.play("explosion", -10.0, 0.7)


func _start_windup(i: int, atk: Dictionary, dir: Vector2) -> void:
	windups[i] = float(atk.get("windup", 0.5))
	attack_dirs[i] = dir
	cooldowns[i] = float(atk.get("cooldown", 2.5)) + windups[i]


## Fin del telegrafiado: se comprueba la forma del golpe contra el jugador.
func _resolve_attack(i: int, atk: Dictionary, player_pos: Vector2) -> void:
	var pos := positions[i]
	var damage := damages[i] * float(atk.get("damage_mult", 1.0))
	var dir := attack_dirs[i]
	match String(atk.get("kind", "melee")):
		"blink":
			_flashes_fx.append({"type": "circle", "pos": pos, "radius": radii[i] + 10.0, "time": 0.0, "color": Color(atk.get("color", "c08aff"))})
			positions[i] = attack_dirs[i]
			_flashes_fx.append({"type": "circle", "pos": positions[i], "radius": radii[i] + 14.0, "time": 0.0, "color": Color(atk.get("color", "c08aff"))})
		"ranged":
			var count := int(atk.get("projectiles", 1))
			var spread := deg_to_rad(float(atk.get("spread", 0.0)))
			# Apunta a donde está ahora el jugador (el telegrafiado avisa, no persigue).
			var aim := (player_pos - pos).normalized()
			for k in count:
				var angle := 0.0 if count == 1 else lerpf(-spread / 2.0, spread / 2.0, float(k) / (count - 1))
				var shot := {"pos": pos, "vel": aim.rotated(angle) * float(atk.get("projectile_speed", 360.0)),
					"damage": damage, "radius": float(atk.get("projectile_radius", 7.0)), "life": 2.5,
					"color": Color(atk.get("color", "e0c040")), "src": ids[i]}
				for aid in traits[i].get("affixes", []):
					var adot: Dictionary = affix_defs().get(aid, {}).get("on_hit", {}).get("dot", {})
					if not adot.is_empty() and not atk.has("dot"):
						shot["dot_dps"] = damages[i] * float(adot.get("dps_mult", 0.3))
						shot["dot_time"] = float(adot.get("duration", 3.0))
						shot["dot_kind"] = String(adot.get("kind", "chaos"))
				var shot_status := _status_of(i)
				if not shot_status.is_empty():
					shot["status"] = shot_status
				if atk.has("dot"):   # proyectil que quema/corrompe: sigue haciendo daño después
					var dot: Dictionary = atk["dot"]
					shot["dot_dps"] = damages[i] * float(dot.get("dps_mult", 0.4))
					shot["dot_time"] = float(dot.get("duration", 4.0))
					shot["dot_kind"] = String(dot.get("kind", "fire"))
				projectiles.append(shot)
		"summon":
			var t_index := type_index_of(String(atk.get("type", "proceso_fantasma")))
			for k in int(atk.get("count", 2)):
				var sp := pos + Vector2.from_angle(TAU * k / maxf(1.0, float(atk.get("count", 2))) + Sim.randf()) * (radii[i] + 40.0)
				if walk_clamp.is_valid():
					sp = walk_clamp.call(sp, 12.0)
				spawn(sp, Rarity.Enemy.NORMAL, t_index)
			_flashes_fx.append({"type": "circle", "pos": pos, "radius": radii[i] + 34.0, "time": 0.0, "color": Color(atk.get("color", "7a4ad9"))})
		"seeker":
			var aim_s := (player_pos - pos).normalized()
			var n := int(atk.get("projectiles", 1))
			for k in n:
				var a := 0.0 if n == 1 else lerpf(-0.6, 0.6, float(k) / (n - 1))
				projectiles.append(_seeker_orb(pos, aim_s.rotated(a), damage, atk))
				projectiles[projectiles.size() - 1]["src"] = ids[i]
				var orb_status := _status_of(i)
				if not orb_status.is_empty():
					projectiles[projectiles.size() - 1]["status"] = orb_status
		"lob_pool":
			pools.append({"pos": attack_dirs[i], "radius": float(atk.get("radius", 70.0)), "life": float(atk.get("pool_time", 5.0)),
				"total": float(atk.get("pool_time", 5.0)), "dps": damages[i] * float(atk.get("dps_mult", 0.6)),
				"kind": String(atk.get("dot_kind", "chaos")), "color": Color(atk.get("color", "6fd36b"))})
			_flashes_fx.append({"type": "circle", "pos": attack_dirs[i], "radius": float(atk.get("radius", 70.0)), "time": 0.0, "color": Color(atk.get("color", "6fd36b"))})
		"charge":
			dashes[i] = float(atk.get("dash_time", 0.5))
			dash_hit[i] = 0
		"slam":
			var radius := float(atk.get("radius", 100.0))
			_flashes_fx.append({"type": "circle", "pos": pos, "radius": radius, "time": 0.0, "color": Color(atk.get("color", "c86030"))})
			for victim in foes():
				if pos.distance_to(victim.global_position) <= radius + Player.RADIUS:
					_hit_player(i, damage, victim)
			_damage_allies_near(pos, radius, damage)
			if atk.has("pool"):   # el golpe deja un charco (condensador que revienta)
				var pd: Dictionary = atk["pool"]
				pools.append({"pos": pos, "radius": radius * 0.8, "life": float(pd.get("time", 4.0)), "total": float(pd.get("time", 4.0)),
					"dps": damages[i] * float(pd.get("dps_mult", 0.4)), "kind": String(pd.get("kind", "chaos")), "color": Color(atk.get("color", "d0b040"))})
		"cone":
			var radius := float(atk.get("range", 160.0)) + 20.0
			var half := deg_to_rad(float(atk.get("angle", 60.0))) / 2.0
			_flashes_fx.append({"type": "cone", "pos": pos, "dir": dir, "radius": radius, "half": half, "time": 0.0,
				"color": Color(atk.get("color", "e0652f"))})
			for victim in foes():
				var to := victim.global_position - pos
				if to.length() <= radius + Player.RADIUS and absf(dir.angle_to(to)) <= half + 0.15:
					_hit_player(i, damage, victim)
			for k in allies.size():
				var to_ally: Vector2 = allies[k]["pos"] - pos
				if to_ally.length() <= radius + 12.0 and absf(dir.angle_to(to_ally)) <= half + 0.15:
					_damage_ally(k, damage)


# --- Habilidades especiales (jefes) ---

func _try_ability(i: int, delta: float, dist: float, player_pos: Vector2) -> bool:
	var list: Array = abilities.get(ids[i], [])
	if list.is_empty():
		return false
	# Furia: por debajo de la mitad de vida, todo se recarga más rápido.
	var rate := 1.4 if lives[i] < max_lives[i] * 0.5 else 1.0
	for a in list:
		a["timer"] -= delta * rate
	var life_fraction := lives[i] / max_lives[i]
	for a in list:
		var d: Dictionary = a["def"]
		if life_fraction > float(d.get("max_life", 1.01)) or life_fraction <= float(d.get("min_life", -1.0)):
			continue   # habilidad de otra fase
		if a["timer"] <= 0.0 and dist < float(d.get("range", 700.0)):
			a["timer"] = float(a["def"].get("cooldown", 6.0))
			var windup := float(a["def"].get("windup", 0.8))
			casting[ids[i]] = {"def": a["def"], "time": windup, "total": windup, "target": player_pos, "offset": Sim.randf() * TAU}
			return true
	return false


## `offset`: ángulo del primer proyectil de la nova (el mismo que se avisó al cargarla).
func _resolve_ability(i: int, def: Dictionary, target: Vector2, offset := 0.0) -> void:
	var pos := positions[i]
	var damage := damages[i] * float(def.get("damage_mult", 1.0))
	match String(def.get("kind", "")):
		"projectile_nova":
			var count := int(def.get("count", 12))
			for k in count:
				var dir := Vector2.from_angle(offset + TAU * k / count)
				projectiles.append({"pos": pos + dir * radii[i], "vel": dir * float(def.get("speed", 300.0)),
					"damage": damage, "radius": float(def.get("projectile_radius", 9.0)), "life": 3.5,
					"color": Color(def.get("color", "ff5050"))})
		"ground_marks":
			var count := int(def.get("count", 4))
			var spread := float(def.get("spread", 150.0))
			for k in count:
				var p := target if k == 0 else target + Vector2.from_angle(Sim.randf() * TAU) * Sim.randf_range(spread * 0.4, spread)
				hazards.append({"pos": p, "radius": float(def.get("radius", 90.0)), "time": 0.0,
					"delay": float(def.get("delay", 1.0)) + k * 0.12, "damage": damage, "color": Color(def.get("color", "ff8c2a"))})
		"summon":
			var type_index := type_index_of(def.get("type", "bug"))
			var count := int(def.get("count", 3))
			for k in count:
				var p := pos + Vector2.from_angle(TAU * k / maxf(1.0, count) + Sim.randf()) * (radii[i] + 60.0)
				if walk_clamp.is_valid():
					p = walk_clamp.call(p, 12.0)
				spawn(p, Rarity.Enemy.NORMAL, type_index, def.get("summon_name", ""), float(def.get("summon_life", 1.0)))
		"seeker_nova":
			# Orbes lentos en todas direcciones que luego persiguen al jugador.
			var n := int(def.get("count", 6))
			var off := Sim.randf() * TAU
			for k in n:
				projectiles.append(_seeker_orb(pos, Vector2.from_angle(off + TAU * k / n), damage, def))
		"pool_marks":
			# Marcas en el suelo que, al caer, dejan charcos de daño degenerativo.
			var n := int(def.get("count", 4))
			var spread := float(def.get("spread", 180.0))
			for k in n:
				var mp := target if k == 0 else target + Vector2.from_angle(Sim.randf() * TAU) * Sim.randf_range(spread * 0.3, spread)
				hazards.append({"pos": mp, "radius": float(def.get("radius", 80.0)), "time": 0.0,
					"delay": float(def.get("delay", 0.9)) + k * 0.15, "damage": damage, "color": Color(def.get("color", "6fd36b")),
					"pool": {"dps": damages[i] * float(def.get("dps_mult", 0.5)), "time": float(def.get("pool_time", 5.0)),
						"kind": String(def.get("dot_kind", "chaos"))}})
		"floor_break":
			# Mecánica de arena: losas que se agrietan (aviso) y se rompen; quien esté
			# encima recibe el golpe y queda un agujero que hace daño al pisarlo.
			var n := int(def.get("count", 5))
			var spread := float(def.get("spread", 260.0))
			for k in n:
				var bp := target if k == 0 else target + Vector2.from_angle(Sim.randf() * TAU) * Sim.randf_range(spread * 0.35, spread)
				if walk_clamp.is_valid():
					bp = walk_clamp.call(bp, 20.0)
				hazards.append({"kind": "break", "pos": bp, "radius": float(def.get("radius", 85.0)), "time": 0.0,
					"delay": float(def.get("delay", 1.6)) + k * 0.12, "damage": damage, "color": Color(def.get("color", "c8a070")),
					"hole_time": float(def.get("hole_time", 6.0)), "hole_dps": damages[i] * float(def.get("hole_dps_mult", 0.6)), "seed": Sim.fx.randi() % 997})
		"safe_zones":
			# Mecánica de arena: toda la arena se marca salvo unos círculos seguros que
			# giran alrededor del centro; al acabar el aviso, daña a quien siga fuera.
			var center := pos
			if def.has("center"):
				center = Vector2(def["center"][0], def["center"][1])
			var safe: Array = []
			var n := int(def.get("safe_count", 2))
			var start := Sim.randf() * TAU
			for k in n:
				safe.append({"angle": start + TAU * k / n, "dist": float(def.get("safe_distance", 260.0)), "radius": float(def.get("safe_radius", 110.0))})
			hazards.append({"kind": "safe_zones", "pos": center, "radius": float(def.get("radius", 900.0)), "time": 0.0,
				"delay": float(def.get("delay", 3.2)), "damage": damage, "color": Color(def.get("color", "ff4040")),
				"safe": safe, "spin": float(def.get("spin", 0.6)) * (1.0 if Sim.randf() < 0.5 else -1.0)})
		"channel_adds":
			# Mecánica de arena: adds que canalizan hacia el jefe; si no se matan a
			# tiempo, el jefe se cura, gana un escudo o suelta una nova (y vuelven a empezar).
			var type_index := type_index_of(def.get("type", "bug"))
			var n := int(def.get("count", 2))
			var start := Sim.randf() * TAU
			for k in n:
				var ap := pos + Vector2.from_angle(start + TAU * k / maxf(1.0, n)) * float(def.get("distance", 320.0))
				if walk_clamp.is_valid():
					ap = walk_clamp.call(ap, 16.0)
				var add_id := spawn(ap, Rarity.Enemy.SPECIAL, type_index, def.get("summon_name", ""), float(def.get("summon_life", 1.5)))
				var total := float(def.get("channel_time", 8.0))
				_channels[add_id] = {"time": total, "total": total, "effect": String(def.get("effect", "heal")), "boss_id": ids[i],
					"amount": float(def.get("amount", 0.08)), "damage": damage, "radius": float(def.get("nova_radius", 520.0)),
					"color": Color(def.get("color", "7a4ad9"))}
		"oom_beam":
			# OOM Killer: un rayo desde un núcleo de la CPU a través del jugador.
			# Si al disparar atraviesa al propio jefe, se lo come él.
			var cores: Array = def.get("cores", [])
			for k in int(def.get("count", 1)):
				var core: Vector2 = Vector2(cores[k % cores.size()][0], cores[k % cores.size()][1]) if not cores.is_empty() else pos
				var dir := (target - core).normalized()
				if dir == Vector2.ZERO:
					dir = Vector2.RIGHT
				hazards.append({"kind": "beam", "pos": core, "dir": dir, "length": float(def.get("length", 2600.0)),
					"radius": float(def.get("width", 60.0)) * 0.5, "time": 0.0, "delay": float(def.get("delay", 1.4)) + k * 0.35,
					"damage": damage, "color": Color(def.get("color", "e0e040")), "boss_id": ids[i],
					"self_damage": float(def.get("self_damage", 0.08))})


func _update_projectiles(delta: float) -> void:
	if projectiles.is_empty():
		return
	var still: Array[Dictionary] = []
	for pr in projectiles:
		var prey: Player = nearest_player(pr["pos"]) if pr.has("homing") else null
		if prey != null:
			# Orbe perseguidor: gira poco a poco hacia el jugador (se le puede esquivar tras una cobertura).
			var want: Vector2 = (prey.global_position - pr["pos"]).normalized()
			var vel: Vector2 = pr["vel"]
			var turn := clampf(vel.angle_to(want), -float(pr["homing"]) * delta, float(pr["homing"]) * delta)
			pr["vel"] = vel.rotated(turn)
		# Dentro de un Breakpoint (T209) el proyectil casi se para (y su vida también).
		var tempo := 1.0 - projectile_slow_at(pr["pos"])
		pr["pos"] += pr["vel"] * delta * tempo
		pr["life"] -= delta * tempo
		var p: Vector2 = pr["pos"]
		var gone: bool = pr["life"] <= 0.0
		if not gone:
			for victim in foes():
				if p.distance_to(victim.global_position) > pr["radius"] + Player.RADIUS:
					continue
				var src := index_of(int(pr.get("src", -1)))
				if src != -1:
					_note_hitter(src, victim)
				if tally_on:
					_tally("proyectil", float(pr["damage"]))
				var pr_dt := String(pr.get("dot_kind", ""))
				if pr_dt == "" and pr.has("status"):
					pr_dt = _status_to_dmg_type(pr["status"])
				victim.take_damage(pr["damage"], _hit_meta(src, pr_dt, "Proyectil enemigo"))
				if pr.has("status"):
					apply_status_to_player(pr["status"], victim)
				if pr.has("dot_dps"):
					var dot_src := String(names[src]) if src != -1 else "Proyectil enemigo"
					victim.apply_dot("golpe_%d" % (Sim.randi() % 3), pr["dot_dps"], pr["dot_time"], pr.get("dot_kind", "fire"), dot_src)
				_flashes_fx.append({"type": "circle", "pos": p, "radius": 16.0, "time": 0.0, "color": pr["color"]})
				gone = true
				break
		if not gone and not allies.is_empty() and _damage_allies_near(p, pr["radius"], pr["damage"], true):
			_flashes_fx.append({"type": "circle", "pos": p, "radius": 16.0, "time": 0.0, "color": pr["color"]})
			gone = true
		if not gone:
			for o in obstacles:
				if p.distance_squared_to(Vector2(o.x, o.y)) < o.z * o.z:
					gone = true
					break
		if not gone and walk_clamp.is_valid() and walk_clamp.call(p, 0.0) != p:
			gone = true
		if not gone:
			still.append(pr)
	projectiles = still


## Charcos: mientras el jugador esté dentro, se renueva un daño degenerativo corto.
func _update_pools(delta: float) -> void:
	if pools.is_empty():
		return
	var still: Array[Dictionary] = []
	for pool in pools:
		pool["life"] -= delta
		if pool["life"] <= 0.0:
			continue
		for victim in foes():
			if (pool["pos"] as Vector2).distance_to(victim.global_position) <= pool["radius"] + Player.RADIUS * 0.5:
				victim.apply_dot("charco", pool["dps"], 0.6, pool["kind"])
		still.append(pool)
	pools = still


## Orbe lento y persistente que persigue al jugador (centinelas y jefe del acto III).
func _seeker_orb(pos: Vector2, dir: Vector2, damage: float, def: Dictionary) -> Dictionary:
	return {"pos": pos + dir * 20.0, "vel": dir * float(def.get("projectile_speed", def.get("speed", 130.0))),
		"damage": damage, "radius": float(def.get("projectile_radius", 11.0)), "life": float(def.get("projectile_life", 7.0)),
		"color": Color(def.get("color", "5cd0ff")), "homing": float(def.get("turn_rate", 2.0)), "orb": true}


func _update_hazards(delta: float) -> void:
	for fx in _flashes_fx:
		fx["time"] += delta
	_flashes_fx.assign(_flashes_fx.filter(func(fx: Dictionary) -> bool: return fx["time"] < 0.25))
	if hazards.is_empty():
		return
	var still: Array[Dictionary] = []
	for h in hazards:
		h["time"] += delta
		if h.get("kind", "") == "safe_zones":
			for s in h["safe"]:
				s["angle"] += float(h["spin"]) * delta
		if h["time"] < h["delay"]:
			still.append(h)
			continue
		match String(h.get("kind", "")):
			"beam":
				_resolve_beam(h)
				continue
			"safe_zones":
				_resolve_safe_zones(h)
				continue
			"break":
				_flashes_fx.append({"type": "circle", "pos": h["pos"], "radius": h["radius"], "time": 0.0, "color": h["color"]})
				for victim in foes():
					if h["pos"].distance_to(victim.global_position) <= h["radius"] + Player.RADIUS:
						victim.take_damage(h["damage"], {"source": "Grieta de arena", "damage_type": "chaos"})
				_damage_allies_near(h["pos"], h["radius"], h["damage"])
				pools.append({"pos": h["pos"], "radius": h["radius"], "life": h["hole_time"], "total": h["hole_time"], "dps": h["hole_dps"],
					"kind": "chaos", "color": Color("0a0810"), "pit": true, "seed": h["seed"]})
				continue
		_flashes_fx.append({"type": "circle", "pos": h["pos"], "radius": h["radius"], "time": 0.0, "color": h["color"]})
		var h_dt := String(h.get("pool", {}).get("kind", "fire"))
		for victim in foes():
			if h["pos"].distance_to(victim.global_position) <= h["radius"] + Player.RADIUS:
				victim.take_damage(h["damage"], {"source": String(h.get("source", "Ataque de área")), "damage_type": h_dt})
		_damage_allies_near(h["pos"], h["radius"], h["damage"])
		if h.has("pool"):
			var pool: Dictionary = h["pool"]
			pools.append({"pos": h["pos"], "radius": h["radius"], "life": pool["time"], "total": pool["time"], "dps": pool["dps"],
				"kind": pool["kind"], "color": h["color"]})
	hazards = still


## ¿Está `p` dentro de alguno de los círculos seguros de una mecánica de zonas seguras?
static func in_safe_zone(h: Dictionary, p: Vector2) -> bool:
	for s in h["safe"]:
		var sc: Vector2 = h["pos"] + Vector2.from_angle(s["angle"]) * float(s["dist"])
		if p.distance_to(sc) <= float(s["radius"]):
			return true
	return false


func _resolve_safe_zones(h: Dictionary) -> void:
	_flashes_fx.append({"type": "circle", "pos": h["pos"], "radius": h["radius"], "time": 0.0, "color": h["color"]})
	for victim in foes():
		if h["pos"].distance_to(victim.global_position) <= h["radius"] and not in_safe_zone(h, victim.global_position):
			victim.take_damage(h["damage"], {"source": "Descarga de jefe (fuera de zona segura)", "damage_type": "lightning"})
			if victim == player:
				player.camera_shake(6.0, 0.4)
	for k in range(allies.size() - 1, -1, -1):
		var ap: Vector2 = allies[k]["pos"]
		if ap.distance_to(h["pos"]) <= h["radius"] and not in_safe_zone(h, ap):
			_damage_ally(k, h["damage"])


## Adds que canalizan (mecánica de arena "channel_adds"): id del add -> {time, total,
## effect (heal | shield | nova), boss_id, amount, damage, radius, color}.
var _channels := {}


func _update_channels(delta: float) -> void:
	if _channels.is_empty():
		return
	for add_id in _channels.keys():
		var ai := index_of(add_id)
		var ch: Dictionary = _channels[add_id]
		var bi := index_of(ch["boss_id"])
		if ai == -1 or bi == -1:
			_channels.erase(add_id)   # muerto (o el jefe ya no está): canalización interrumpida
			continue
		if stuns[ai] > 0.0 or freeze_time[ai] > 0.0:
			continue   # aturdido o congelado: no avanza
		ch["time"] -= delta
		if ch["time"] > 0.0:
			continue
		ch["time"] = ch["total"]
		var c: Color = ch["color"]
		match String(ch["effect"]):
			"heal":
				lives[bi] = minf(max_lives[bi], lives[bi] + max_lives[bi] * float(ch["amount"]))
			"shield":
				phase_shield[ch["boss_id"]] = maxf(float(phase_shield.get(ch["boss_id"], 0.0)), float(ch["amount"]))
			"nova":
				for victim in foes():
					if positions[bi].distance_to(victim.global_position) <= float(ch["radius"]) + Player.RADIUS:
						victim.take_damage(ch["damage"], _hit_meta(bi, "fire"))
				_damage_allies_near(positions[bi], float(ch["radius"]), ch["damage"])
		_flashes_fx.append({"type": "circle", "pos": positions[bi], "radius": radii[bi] * 2.5 if ch["effect"] != "nova" else float(ch["radius"]), "time": 0.0, "color": c})
		Sfx.play("wave", -6.0)


## Lo que queda de canalización de un add (0..1, 1 = acaba de empezar); -1 si no canaliza.
func channel_fraction(add_id: int) -> float:
	if not _channels.has(add_id):
		return -1.0
	return float(_channels[add_id]["time"]) / maxf(0.01, float(_channels[add_id]["total"]))


func _resolve_beam(h: Dictionary) -> void:
	var a: Vector2 = h["pos"]
	var b: Vector2 = a + h["dir"] * h["length"]
	_flashes_fx.append({"type": "beam", "pos": a, "end": b, "radius": h["radius"], "time": 0.0, "color": h["color"]})
	var bi := index_of(h["boss_id"])
	var beam_src := String(names[bi]) + " (Rayo)" if bi != -1 else "Rayo de jefe"
	for victim in foes():
		var p := Geometry2D.get_closest_point_to_segment(victim.global_position, a, b)
		if p.distance_to(victim.global_position) <= h["radius"] + Player.RADIUS:
			victim.take_damage(h["damage"], {"source": beam_src, "damage_type": "lightning"})
	if bi != -1:
		var q := Geometry2D.get_closest_point_to_segment(positions[bi], a, b)
		if q.distance_to(positions[bi]) <= h["radius"] + radii[bi]:
			# El OOM Killer elige al proceso que más pesa... el propio jefe.
			lives[bi] -= max_lives[bi] * float(h["self_damage"])
			flashes[bi] = FLASH_TIME * 3.0
			if lives[bi] <= 0.0:
				_kill(bi)

## Lado del dibujo de un enemigo de radio de choque `radius` (T157: nunca menos de MIN_DRAW_SIZE).
static func draw_size(radius: float, type_scale := 1.0) -> float:
	return maxf(radius * 2.0 * SPRITE_SCALE * type_scale, MIN_DRAW_SIZE)


## Medio lado del dibujo sin la escala del tipo: dónde van la barra, los avisos y
## hasta dónde se le puede tocar o apuntar (crece con el dibujo de los chicos).
static func visual_radius(radius: float) -> float:
	return maxf(radius * SPRITE_SCALE, MIN_DRAW_SIZE * 0.5)


func _process__body(delta: float) -> void:
	var n := positions.size()
	if n > _multimesh.instance_count:
		_multimesh.instance_count = maxi(n, _multimesh.instance_count * 2)
	_multimesh.visible_instance_count = 0 if bench_off.has("cuerpos") else n
	var all_types := enemy_types()
	var now := Time.get_ticks_msec() / 1000.0
	# Embestidas: van y vuelven (seno) y caducan.
	for id in _lunges.keys():
		_lunges[id]["t"] -= delta
		if _lunges[id]["t"] <= 0.0:
			_lunges.erase(id)
	for i in n:
		var t: Dictionary = all_types[types[i]] if types[i] < all_types.size() else {}
		var size := draw_size(radii[i], float(t.get("scale", 1.0)))
		var sprite_scale := Vector2(size, size)
		var offset := Vector2.ZERO
		if dashes[i] > 0.0:
			# Embistiendo: se estira en la dirección de la carga.
			sprite_scale *= Vector2(1.0 + 0.18 * absf(attack_dirs[i].x), 1.0 - 0.1 * absf(attack_dirs[i].x) + 0.12 * absf(attack_dirs[i].y))
		elif windups[i] > 0.0:
			# Cargando el golpe: se encoge y se ensancha, temblando un poco, y se echa hacia atrás.
			var squash := 0.08 + 0.03 * sin(Time.get_ticks_msec() / 40.0 + ids[i])
			sprite_scale *= Vector2(1.0 + squash, 1.0 - squash)
			offset = -attack_dirs[i] * size * WINDUP_LEAN
		var rotation := 0.0
		# Fase 2: movimiento orgánico continuo en enemigos (rebote de paso, balanceo y respiración).
		var sheet := sprite_frame(i, int(t.get("sprite_row", 0)), now)
		if dashes[i] <= 0.0 and windups[i] <= 0.0:
			var gait := now * 8.5 + phases[i]
			if sheet.y < EnemySheet.ATTACK:
				var hop := absf(sin(gait))
				offset.y -= hop * size * 0.055
				rotation = cos(gait) * 0.065
				sprite_scale *= Vector2(1.0 + 0.035 * (1.0 - hop), 1.0 - 0.035 * (1.0 - hop))
		if not _lunges.is_empty() and _lunges.has(ids[i]):
			var l: Dictionary = _lunges[ids[i]]
			var lk := sin(PI * (1.0 - float(l["t"]) / LUNGE_TIME))
			offset = l["dir"] * lk * LUNGE_DISTANCE * (size / 40.0)
			sprite_scale *= Vector2(1.0 + 0.14 * lk, 1.0 - 0.10 * lk)
		if not _recoils.is_empty() and _recoils.has(ids[i]):
			# Crítico: da un respingo hacia atrás, se aplasta y se ladea.
			var r: Dictionary = _recoils[ids[i]]
			var k := sin(PI * float(r["t"]) / RECOIL_TIME)
			offset += r["dir"] * k * size * 0.12
			sprite_scale *= Vector2(1.0 - 0.12 * k, 1.0 + 0.1 * k)
			rotation = (r["dir"] as Vector2).x * 0.22 * k
		_multimesh.set_instance_transform_2d(i,
			Transform2D(rotation, sprite_scale, 0.0, positions[i] + offset - Vector2(0.0, size * 0.22)))
		var outline := Rarity.enemy_color(rarities[i])
		outline.a = 0.0 if rarities[i] == Rarity.Enemy.NORMAL else 1.0
		_multimesh.set_instance_color(i, outline)
		var flash := flashes[i] / FLASH_TIME
		if windups[i] > 0.0 and windups[i] < WINDUP_TELL:
			flash = maxf(flash, 0.55)   # el aviso: ¡ahora viene!
		_multimesh.set_instance_custom_data(i, Color(sheet.x, sheet.y, facings[i], Accessibility.flash(flash)))
	for id in _recoils.keys():
		_recoils[id]["t"] -= delta
		if _recoils[id]["t"] <= 0.0:
			_recoils.erase(id)
	_update_corpses(delta)
	queue_redraw()


## Último sitio de cada enemigo (por id) para saber si anda y hacia dónde (T101).
var _last_pos: Dictionary = {}


## Fila y columna de la hoja (EnemySheet) del enemigo `i` según su estado: embiste o
## prepara el golpe (atacar), acaba de recibir uno (golpe), anda o está quieto; la
## dirección, hacia el jugador si lo persigue o hacia donde se mueve.
func sprite_frame(i: int, type_row: int, now: float) -> Vector2:
	var id := ids[i]
	var moved: Vector2 = positions[i] - (_last_pos.get(id, positions[i]) as Vector2)
	_last_pos[id] = positions[i]
	var look := moved
	if windups[i] > 0.0 or dashes[i] > 0.0:
		look = attack_dirs[i]
	elif player != null and positions[i].distance_squared_to(target_of(i).global_position) < aggro_range * aggro_range:
		look = target_of(i).global_position - positions[i]
	var dir := EnemySheet.dir_for(look)
	var column: int
	if dashes[i] > 0.0 or (not _lunges.is_empty() and _lunges.has(id)):
		column = EnemySheet.ATTACK + 2 + (1 if _lunges.has(id) and float(_lunges[id]["t"]) < LUNGE_TIME * 0.5 else 0)
	elif windups[i] > 0.0:
		column = EnemySheet.ATTACK + posmod(int(now * 6.0), 2)   # preparando: se echa atrás y se encoge
	elif flashes[i] > 0.0:
		column = EnemySheet.column_for("hurt", flashes[i] / FLASH_TIME)
	elif moved.length_squared() > 0.04:
		column = EnemySheet.column_for("walk", now, phases[i])
	else:
		column = EnemySheet.column_for("idle", now, phases[i])
	return Vector2(EnemySheet.row(type_row, dir), column)


## Envejece los cadáveres y los pasa a su MultiMesh (tumbados, oscuros, desvaneciéndose).
func _update_corpses(delta: float) -> void:
	for c in corpses:
		c["t"] = float(c["t"]) - delta
	corpses = corpses.filter(func(c: Dictionary) -> bool: return float(c["t"]) > 0.0)
	if _corpse_mm == null:
		return
	if corpses.size() > _corpse_mm.instance_count:
		_corpse_mm.instance_count = maxi(corpses.size(), maxi(8, _corpse_mm.instance_count * 2))
	_corpse_mm.visible_instance_count = corpses.size()
	for k in corpses.size():
		var c: Dictionary = corpses[k]
		var size: float = c["size"]
		# T101: el cadáver hace la animación de morir y se queda en su último cuadro.
		var died := CORPSE_TIME - float(c["t"])
		_corpse_mm.set_instance_transform_2d(k, Transform2D(0.0, Vector2(size, size), 0.0, c["pos"] - Vector2(0.0, size * 0.22)))
		_corpse_mm.set_instance_color(k, Color(0, 0, 0, 0))
		_corpse_mm.set_instance_custom_data(k, Color(c["row"], EnemySheet.column_for("die", died), 1.0 if bool(c["left"]) else 0.0, -corpse_alpha(float(c["t"]))))


## Opacidad de un cadáver al que le quedan `t` segundos: entero y, al final, se desvanece.
static func corpse_alpha(t: float) -> float:
	return clampf(t / CORPSE_FADE, 0.0, 1.0) * 0.9 + 0.001


## ¿Deja cuerpo? No si se quemó (ceniza) o se congeló y rompió, ni los de cristal (se hacen añicos).
static func leaves_corpse(kill_type: String, material: String) -> bool:
	return not (kill_type in ["fire", "cold"]) and material != "crystal"


## Telegrafiados, proyectiles enemigos, barras de vida (solo heridos o no
## normales), nombres de élites y únicos, aturdimientos y lanzamientos.
func _draw__body() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_all()
	last_draw_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _draw_all() -> void:
	var font := ThemeDB.fallback_font
	# Solo lo que se ve en cámara (con margen); con muchos enemigos en pantalla, los
	# efectos de estados y afijos pasan a una versión simple (un halo por estado).
	var view := (get_canvas_transform().affine_inverse() * get_viewport_rect()).grow(CULL_MARGIN)
	var pt := Time.get_ticks_usec()
	if not bench_off.has("avisos"):
		_draw_attacks(font, view)
	Prof.add(&"enemy_manager._draw · avisos", pt)
	pt = Time.get_ticks_usec()
	if bench_off.has("barras"):
		_flush_batch()
		_flush_shapes()
		return
	var tt := Time.get_ticks_msec() / 1000.0
	var labels: Array[int] = []   # élites y únicos: nombre (y frase) encima de las barras
	var on_screen: Array[int] = []
	for i in positions.size():
		if view.has_point(positions[i]):
			on_screen.append(i)
	var simple := on_screen.size() > FX_DETAIL_LIMIT or GraphicsQuality.lean()
	last_drawn_count = on_screen.size()
	for c in _commanders:   # el radio de sus órdenes, en dorado
		if view.has_point(c["pos"]):
			_batch_ring(c["pos"], c["radius"], 2.0, Color(1.0, 0.82, 0.29, 0.16 + 0.08 * sin(tt * 4.0)), 48)
	for i in on_screen:
		var role := role_of(i)
		if role != "":
			_draw_role(i, role, tt)
		var react := String((traits[i] as Dictionary).get("react", ""))
		if react != "":
			# Lo que le pasa por la cabeza: «!» de pánico, «+» busca sanador, «»» va con el comandante.
			var mark: Array = {"panic": ["!", Color("ff8a3a")], "healer": ["+", Color("6fd36b")], "rally": ["»", Color("ffd24a")]}[react]
			draw_string(font, positions[i] + Vector2(visual_radius(radii[i]) * 0.6, -visual_radius(radii[i]) * 1.1), mark[0],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 16, mark[1])
		if stuns[i] > 0.0 and freeze_time[i] <= 0.0:
			_draw_stun(positions[i] + Vector2(0, -visual_radius(radii[i]) * 1.1 - 18.0))
		if simple:
			_draw_ailment_fx_simple(i)
		else:
			_draw_ailment_fx(i, tt)
			_draw_affix_fx(i, tt)
		if phase_shield.has(ids[i]):
			var shield_pulse := 0.5 + 0.5 * sin(tt * 14.0)
			draw_arc(positions[i], radii[i] * 2.0, 0.0, TAU, 32, Color(0.6, 0.85, 1.0, 0.5 + 0.4 * shield_pulse), 4.0, true)
		if immune[i] == 1:
			var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 120.0)
			draw_arc(positions[i], radii[i] * 1.7, 0.0, TAU, 32, Color(0.6, 0.8, 1.0, 0.4 + 0.4 * pulse), 3.0, true)
		var rarity := rarities[i]
		var r := radii[i]
		var w := maxf(r * 2.0, 30.0)
		var top := positions[i] + Vector2(-w / 2.0, -visual_radius(r) * 1.1 - 8.0)
		var has_bar := not (rarity == Rarity.Enemy.NORMAL and lives[i] >= max_lives[i])
		# Iconos de estados encima de la barra (o donde iría).
		var states := _state_ids(i)
		if not states.is_empty():
			var side := 11.0 if not simple else 5.0
			var x0 := positions[i].x - (states.size() * (side + 2.0) - 2.0) / 2.0
			for k in states.size():
				var sr := Rect2(x0 + k * (side + 2.0), top.y - side - 3.0, side, side)
				if simple:
					_shape_rect(sr.grow(1.0), Color(0, 0, 0, 0.8))   # con muchos enemigos: un cuadrito del color del estado
					_shape_rect(sr, Ailments.color(states[k]))
				else:
					StatusIcon.draw(self, sr, states[k], true)
		if not has_bar:
			continue
		_shape_rect(Rect2(top - Vector2(1, 1), Vector2(w + 2.0, 6.0)), Color(0, 0, 0, 0.75))
		var frac := lives[i] / max_lives[i]
		var bar_color := BAR_LIFE
		if poison_time[i] > 0.0:
			bar_color = BAR_POISON
		elif freeze_time[i] > 0.0 or chill_time[i] > 0.0:
			bar_color = BAR_COLD
		_shape_rect(Rect2(top, Vector2(w * frac, 4.0)), bar_color)
		_shape_rect(Rect2(top, Vector2(w * frac, 1.0)), Color(1, 1, 1, 0.25))
		if rarity >= Rarity.Enemy.ELITE:
			labels.append(i)
	Prof.add(&"enemy_manager._draw · por enemigo", pt)
	pt = Time.get_ticks_usec()
	# Barras, cuadritos y halos de todos los enemigos: una sola llamada de dibujo
	# (y las barras, los cuadritos y los halos simples, en sus MultiMesh).
	_flush_batch()
	_flush_shapes()
	_draw_role_marks()
	Prof.add(&"enemy_manager._draw · volcar lotes", pt)
	pt = Time.get_ticks_usec()
	# (T285) Nombres de élites y únicos: primero los más cercanos al jugador, como mucho
	# MAX_LABELS; el que pisaría a otro sube un renglón, y solo habla uno a la vez (el más cercano).
	var focus := player.global_position if player != null else view.get_center()
	labels.sort_custom(func(a: int, b: int) -> bool: return positions[a].distance_squared_to(focus) < positions[b].distance_squared_to(focus))
	var placed: Array[Rect2] = []
	var name_size := Accessibility.world_size(14)
	var quoted := false
	var max_labels := 3 if Touch.shown() else MAX_LABELS
	for i in labels:
		if placed.size() >= max_labels and rarities[i] < Rarity.Enemy.UNIQUE:
			continue
		var r := radii[i]
		var w := maxf(r * 2.0, 30.0)
		var top := positions[i] + Vector2(-w / 2.0, -visual_radius(r) * 1.1 - 8.0)
		var name_y := -6.0 - (14.0 if not _state_ids(i).is_empty() else 0.0)
		var box := label_box(font, names[i], name_size, Vector2(positions[i].x, top.y + name_y))
		for attempt in LABEL_STACK:
			var clash := false
			for other in placed:
				if box.intersects(other):
					clash = true
					break
			if not clash:
				break
			box.position.y -= name_size + 3.0
			name_y -= name_size + 3.0
		placed.append(box)
		var name_at := Vector2(box.position.x, top.y + name_y)
		draw_string_outline(font, name_at, names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, 4, Color(0, 0, 0, 0.8))
		draw_string(font, name_at, names[i], HORIZONTAL_ALIGNMENT_LEFT, -1, name_size, Rarity.enemy_color(rarities[i]))
		var quote_t := float((traits[i] as Dictionary).get("quote_t", 0.0))
		if quote_t > 0.0 and not quoted:
			quoted = true
			_draw_quote(font, positions[i].x, top.y + name_y - 18.0, String(traits[i]["quote"]), clampf(quote_t / 0.4, 0.0, 1.0))


## Nombres de élite a la vez en pantalla y renglones que puede subir uno para no pisar a otro (T285).
const MAX_LABELS := 6
const LABEL_STACK := 4

# --- Dibujo por lotes: rectángulos, círculos y aros como triángulos de un solo arreglo ---

const BAR_LIFE := Color("c83232")
const BAR_POISON := Color("4fa04a")
const BAR_COLD := Color("5a9ad0")

var _state_buf := PackedStringArray()


## Ids de los estados del enemigo, en el mismo orden que ailments_of(), sin crear
## diccionarios (para el dibujo de cada fotograma). Se reutiliza el mismo arreglo.
func _state_ids(i: int) -> PackedStringArray:
	_state_buf.clear()
	if freeze_time[i] > 0.0:
		_state_buf.append(Ailments.FREEZE)
	elif stuns[i] > 0.0:
		_state_buf.append("stun")
	if burn_time[i] > 0.0:
		_state_buf.append(Ailments.BURN)
	if shock_time[i] > 0.0:
		_state_buf.append(Ailments.SHOCK)
	if chill_time[i] > 0.0:
		_state_buf.append(Ailments.CHILL)
	if poison_time[i] > 0.0:
		_state_buf.append(Ailments.POISON)
	if bleed_time[i] > 0.0:
		_state_buf.append(Ailments.BLEED)
	if dot_time[i] > 0.0:
		_state_buf.append("corrupt")
	return _state_buf

var _batch_points := PackedVector2Array()
var _batch_colors := PackedColorArray()
var _batch_indices := PackedInt32Array()


func _batch_rect(r: Rect2, c: Color) -> void:
	var b := _batch_points.size()
	_batch_points.append_array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	for k in 4:
		_batch_colors.append(c)
	_batch_indices.append_array([b, b + 1, b + 2, b, b + 2, b + 3])


## Direcciones de un círculo de `segments` lados (calculadas una vez: sin senos ni
## cosenos por vértice en cada fotograma).
static var _unit_circles := {}


static func _unit_circle(segments: int) -> PackedVector2Array:
	if not _unit_circles.has(segments):
		var dirs := PackedVector2Array()
		for k in segments + 1:
			dirs.append(Vector2.from_angle(TAU * k / segments))
		_unit_circles[segments] = dirs
	return _unit_circles[segments]


func _batch_circle(p: Vector2, radius: float, c: Color, segments := 12) -> void:
	var b := _batch_points.size()
	var dirs := _unit_circle(segments)
	_batch_points.append(p)
	_batch_colors.append(c)
	for k in segments:
		_batch_points.append(p + dirs[k] * radius)
		_batch_colors.append(c)
		_batch_indices.append_array([b, b + 1 + k, b + 1 + (k + 1) % segments])


## Disco aplastado en vertical (sombras en el suelo).
func _batch_oval(p: Vector2, radius: float, squash: float, c: Color, segments := 12) -> void:
	var b := _batch_points.size()
	var dirs := _unit_circle(segments)
	_batch_points.append(p)
	_batch_colors.append(c)
	for k in segments:
		_batch_points.append(p + Vector2(dirs[k].x, dirs[k].y * squash) * radius)
		_batch_colors.append(c)
		_batch_indices.append_array([b, b + 1 + k, b + 1 + (k + 1) % segments])


## Un aviso «caliente»: le queda menos de esto para pegar (T285). Se pinta más fuerte y más claro.
const TELEGRAPH_HOT := 0.3
const TELEGRAPH_NOW := Color(1.0, 0.55, 0.3)
## Con más avisos de ataque a la vista que estos, se dibujan sin adornos (T279).
const TELEGRAPH_DETAIL := 10
var _telegraphs_seen := 0


func _batch_ring(p: Vector2, radius: float, width: float, c: Color, segments := 12) -> void:
	var b := _batch_points.size()
	var dirs := _unit_circle(segments)
	var inner := radius - width * 0.5
	var outer := radius + width * 0.5
	for k in segments + 1:
		_batch_points.append_array([p + dirs[k] * inner, p + dirs[k] * outer])
		_batch_colors.append_array([c, c])
		if k < segments:
			_batch_indices.append_array([b + k * 2, b + k * 2 + 1, b + k * 2 + 3, b + k * 2, b + k * 2 + 3, b + k * 2 + 2])


## Polígono convexo como abanico de triángulos en el lote (avisos de cono y de carga:
## sin triangular en cada fotograma como draw_colored_polygon).
func _batch_convex(points: PackedVector2Array, c: Color) -> void:
	if points.size() < 3:
		return
	var b := _batch_points.size()
	_batch_points.append_array(points)
	for k in points.size():
		_batch_colors.append(c)
	for k in range(1, points.size() - 1):
		_batch_indices.append_array([b, b + k, b + k + 1])


## Arco de `from` a `to` (radianes) con grosor `width`.
func _batch_arc(p: Vector2, radius: float, from: float, to: float, width: float, c: Color, segments := 12) -> void:
	var b := _batch_points.size()
	for k in segments + 1:
		var d := Vector2.from_angle(lerpf(from, to, float(k) / segments))
		_batch_points.append_array([p + d * (radius - width * 0.5), p + d * (radius + width * 0.5)])
		_batch_colors.append_array([c, c])
		if k < segments:
			_batch_indices.append_array([b + k * 2, b + k * 2 + 1, b + k * 2 + 3, b + k * 2, b + k * 2 + 3, b + k * 2 + 2])


func _flush_batch() -> void:
	if not _batch_indices.is_empty():
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _batch_indices, _batch_points, _batch_colors)
	_batch_points.clear()
	_batch_colors.clear()
	_batch_indices.clear()


# --- MultiMesh de formas (T68): discos y rectángulos, una instancia cada uno ---
# Cada instancia ocupa SHAPE_STRIDE floats del búfer: la Transform2D (8, con dos de
# relleno) y el color (4). Se escriben por índice y se pasan de una vez.

const SHAPE_STRIDE := 12
const DISC_SEGMENTS := 16
var _disc_mm: MultiMesh
var _quad_mm: MultiMesh
var _disc_buf := PackedFloat32Array()
var _quad_buf := PackedFloat32Array()
var _disc_n := 0
var _quad_n := 0


func _make_shape_mm(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.mesh = mesh
	var inst := MultiMeshInstance2D.new()
	inst.multimesh = mm
	add_child(inst)
	return mm


## Disco de radio 1 (abanico de DISC_SEGMENTS triángulos).
func _disc_mesh() -> ArrayMesh:
	var verts := PackedVector2Array([Vector2.ZERO])
	var idx := PackedInt32Array()
	for k in DISC_SEGMENTS:
		verts.append(Vector2.from_angle(TAU * k / DISC_SEGMENTS))
		idx.append_array([0, 1 + k, 1 + (k + 1) % DISC_SEGMENTS])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Un disco de radio `radius` en `p`. (Se escribe en el miembro directamente: pasar
## el búfer a otra función y escribir allí lo copiaría entero en cada llamada.)
func _shape_disc(p: Vector2, radius: float, c: Color) -> void:
	var i := _disc_n * SHAPE_STRIDE
	if i + SHAPE_STRIDE > _disc_buf.size():
		_disc_buf.resize(maxi(SHAPE_STRIDE * 64, _disc_buf.size() * 2))
	_disc_buf[i] = radius
	_disc_buf[i + 1] = 0.0
	_disc_buf[i + 2] = 0.0
	_disc_buf[i + 3] = p.x
	_disc_buf[i + 4] = 0.0
	_disc_buf[i + 5] = radius
	_disc_buf[i + 6] = 0.0
	_disc_buf[i + 7] = p.y
	_disc_buf[i + 8] = c.r
	_disc_buf[i + 9] = c.g
	_disc_buf[i + 10] = c.b
	_disc_buf[i + 11] = c.a
	_disc_n += 1


func _shape_rect(r: Rect2, c: Color) -> void:
	var i := _quad_n * SHAPE_STRIDE
	if i + SHAPE_STRIDE > _quad_buf.size():
		_quad_buf.resize(maxi(SHAPE_STRIDE * 64, _quad_buf.size() * 2))
	_quad_buf[i] = r.size.x
	_quad_buf[i + 1] = 0.0
	_quad_buf[i + 2] = 0.0
	_quad_buf[i + 3] = r.position.x
	_quad_buf[i + 4] = 0.0
	_quad_buf[i + 5] = r.size.y
	_quad_buf[i + 6] = 0.0
	_quad_buf[i + 7] = r.position.y
	_quad_buf[i + 8] = c.r
	_quad_buf[i + 9] = c.g
	_quad_buf[i + 10] = c.b
	_quad_buf[i + 11] = c.a
	_quad_n += 1


## Pasa lo escrito en el fotograma a las dos MultiMesh.
func _flush_shapes() -> void:
	for pair in [[_disc_mm, _disc_buf, _disc_n], [_quad_mm, _quad_buf, _quad_n]]:
		var mm: MultiMesh = pair[0]
		if mm == null:
			continue
		var buf: PackedFloat32Array = pair[1]
		var cap := buf.size() / SHAPE_STRIDE
		if mm.instance_count != cap:
			mm.instance_count = cap
		if cap > 0:
			mm.buffer = buf
		mm.visible_instance_count = pair[2]
	_disc_n = 0
	_quad_n = 0


const TELEGRAPH := Color(1.0, 0.25, 0.2)
const STUN_ORBIT := Color("7fb8e0")
const STUN_LOCK := Color("c8c8d0")


## Modo daltónico: rayas diagonales dentro de un círculo de aviso, para que el
## peligro se lea por la forma y no solo por el rojo.
func _hatch_circle(c: Vector2, r: float, color: Color) -> void:
	if not Ailments.colorblind or r < 8.0:
		return
	var step := 14.0
	var k := -r
	while k <= r:
		# Cuerda a 45°: recta x - y = k cortada con el círculo.
		var d := absf(k) / sqrt(2.0)
		if d < r:
			var half := sqrt(r * r - d * d)
			var mid := c + Vector2(k, -k) * 0.5
			var along := Vector2(1, 1).normalized() * half
			draw_line(mid - along, mid + along, Color(color, 0.55), 2.0)
		k += step


## Rol: insignia sobre la cabeza (escudo, cruz, mira, chevrones) y, el guardián,
## el círculo de los que protege.
func _draw_role(i: int, role: String, tt: float) -> void:
	var c: Color = ROLE_COLORS[role]
	var p := positions[i] + Vector2(0, -visual_radius(radii[i]) * 1.1 - 24.0)
	if role == "tank":
		var pulse := 0.5 + 0.5 * sin(tt * 3.0 + ids[i])
		_batch_ring(positions[i], ROLE_TANK_RADIUS, 2.0, Color(c, 0.18 + 0.12 * pulse), 40)
	# Fondo y aro de la insignia por lotes; el símbolo encima (se dibuja después del lote).
	_batch_circle(p, 7.5, Color(0.04, 0.03, 0.06, 0.9), 12)
	_batch_ring(p, 7.5, 1.5, c, 16)
	_role_marks.append([p, role, c, i, tt])


var _role_marks: Array = []


## Símbolo de cada insignia de rol (escudo, cruz, mira, chevrones), sobre su fondo,
## y el accesorio que distingue a sanadores y francotiradores sobre su sprite.
func _draw_role_marks() -> void:
	for m in _role_marks:
		var p: Vector2 = m[0]
		var c: Color = m[2]
		var i: int = m[3]
		if i < positions.size():
			_draw_role_gear(i, String(m[1]), c, float(m[4]))
		_draw_role_symbol(p, String(m[1]), c)
	_role_marks.clear()


## Sanador: halo verde y brazalete con la cruz. Francotirador: visor rojo y un rifle
## largo que apunta hacia donde mira (con el láser encendido mientras carga el tiro).
func _draw_role_gear(i: int, role: String, c: Color, tt: float) -> void:
	var body := positions[i]
	var r := visual_radius(radii[i])
	var head := body + Vector2(0, -r * 0.85)
	match role:
		"healer":
			draw_set_transform(head + Vector2(0, -r * 0.45 + sin(tt * 3.0 + ids[i]) * 1.5), 0.0, Vector2(1.0, 0.35))
			draw_arc(Vector2.ZERO, r * 0.45, 0.0, TAU, 20, Color(c, 0.9), 3.0, true)
			draw_set_transform(Vector2.ZERO)
			var band := body + Vector2(r * 0.5, -r * 0.35)
			draw_rect(Rect2(band - Vector2(5, 4), Vector2(10, 8)), Color("f2f2f0"))
			draw_rect(Rect2(band - Vector2(1, 3), Vector2(2, 6)), c.darkened(0.2))
			draw_rect(Rect2(band - Vector2(3, 1), Vector2(6, 2)), c.darkened(0.2))
		"sniper":
			var dir := attack_dirs[i] if attack_dirs[i] != Vector2.ZERO else Vector2.RIGHT
			var grip := body + Vector2(0, -r * 0.3)
			draw_line(grip, grip + dir * r * 1.6, Color("3a3a42"), 3.0, true)
			draw_rect(Rect2(grip + dir * r * 0.5 - Vector2(3, 5), Vector2(6, 3)), Color("1a1a1e"))   # la mira
			draw_line(head + Vector2(-r * 0.3, 0), head + Vector2(r * 0.3, 0), Color(c, 0.95), 3.0)   # visor
			if windups[i] > 0.0:
				draw_line(grip + dir * r * 1.6, grip + dir * r * 6.0, Color(1.0, 0.2, 0.15, 0.5), 1.0)


func _draw_role_symbol(p: Vector2, role: String, c: Color) -> void:
	match role:
		"tank":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-4, -4), p + Vector2(4, -4), p + Vector2(3.5, 1), p + Vector2(0, 5), p + Vector2(-3.5, 1)]), c)
		"healer":
			draw_rect(Rect2(p + Vector2(-1.5, -4.5), Vector2(3, 9)), c)
			draw_rect(Rect2(p + Vector2(-4.5, -1.5), Vector2(9, 3)), c)
		"sniper":
			draw_arc(p, 3.5, 0.0, TAU, 12, c, 1.5, true)
			for k in 4:
				var d := Vector2.from_angle(PI / 2.0 * k)
				draw_line(p + d * 2.0, p + d * 5.5, c, 1.5)
		"swarm":
			for k in 2:
				draw_polyline(PackedVector2Array([p + Vector2(-4, -1 + k * 4 - 2), p + Vector2(0, -4 + k * 4 - 2), p + Vector2(4, -1 + k * 4 - 2)]), c, 1.5)


## Bocadillo con la frase de un raro, centrado en `x` y con el pico hacia abajo en `bottom`.
func _draw_quote(font: Font, x: float, bottom: float, text: String, alpha: float) -> void:
	var size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	var box := Rect2(x - size.x / 2.0 - 8.0, bottom - size.y - 8.0, size.x + 16.0, size.y + 6.0)
	draw_rect(box, Color(0.95, 0.92, 0.82, 0.92 * alpha))
	draw_rect(box, Color(0.1, 0.08, 0.1, alpha), false, 1.5)
	draw_colored_polygon(PackedVector2Array([Vector2(x - 6.0, box.end.y), Vector2(x + 6.0, box.end.y), Vector2(x, box.end.y + 7.0)]),
		Color(0.95, 0.92, 0.82, 0.92 * alpha))
	draw_string(font, Vector2(box.position.x + 8.0, box.end.y - 6.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.12, 0.1, 0.12, alpha))


func _draw_attacks(font: Font, view: Rect2) -> void:
	var all_types := enemy_types()
	var far_view := view.grow(ROLE_SNIPE_RANGE)   # los avisos grandes (cargas, francotiradores) se ven desde lejos
	var marks: Array = []   # "!" de los golpes pesados: encima de los círculos (que van por lotes)
	var tele_t := Time.get_ticks_msec() / 1000.0   # animación de los avisos (T99)
	var post_fx: Array[Callable] = []
	# (T279) Con muchos avisos a la vez, sin los adornos animados del borde y con menos lados:
	# el relleno rojo que avisa del golpe se ve igual y cuesta la mitad.
	var crowded := _telegraphs_seen > TELEGRAPH_DETAIL or GraphicsQuality.lean()
	var seg := 16 if crowded else 32
	var dim := 0.6 if crowded else 1.0
	_telegraphs_seen = 0
	for i in positions.size():
		if not far_view.has_point(positions[i]) or (windups[i] <= 0.0 and not casting.has(ids[i])):
			continue
		_telegraphs_seen += 1
		# (T285) Lo que va a pegar ya (le quedan menos de TELEGRAPH_HOT s) destaca; con multitud, lo demás se apaga.
		var hot := windups[i] > 0.0 and windups[i] < TELEGRAPH_HOT
		var base_a := dim * (1.5 if hot else 1.0)
		var fill_a := 2.1 if hot else dim
		var atk: Dictionary = all_types[types[i]].get("attack", {}) if types[i] < all_types.size() else {}
		var pos := positions[i]
		var dir := attack_dirs[i]
		if windups[i] > 0.0 and (traits[i] as Dictionary).get("heavy_on", false):
			# Golpe pesado: círculo rojo que se llena y un "!" encima.
			var ht := clampf(1.0 - windups[i] / HEAVY_WINDUP, 0.0, 1.0)
			var hr := _heavy_radius(i)
			_batch_circle(pos, hr, Color(TELEGRAPH, 0.12 * base_a), seg)
			_batch_circle(pos, hr * ht, Color(TELEGRAPH_NOW if hot else TELEGRAPH, 0.26 * fill_a), seg)
			if not crowded: post_fx.append(FxArt.marching_ring.bind(self, pos, hr, tele_t, Color(TELEGRAPH, 0.6 + 0.4 * ht)))   # borde de trazos que gira (T99)
			if not crowded: post_fx.append(FxArt.closing_ripples.bind(self, pos, hr, tele_t, Color(TELEGRAPH.lightened(0.3), 0.7)))
			_hatch_circle(pos, hr, Color.WHITE)
			marks.append([pos + Vector2(-20.0, -visual_radius(radii[i]) * 1.1 - 30.0), TELEGRAPH.lerp(Color.WHITE, ht * 0.5)])
		elif windups[i] > 0.0 and (traits[i] as Dictionary).get("snipe_on", false):
			# Francotirador: línea roja que se estrecha y brilla justo antes del disparo.
			var st := clampf(1.0 - windups[i] / ROLE_SNIPE_WINDUP, 0.0, 1.0)
			var end := pos + dir * ROLE_SNIPE_RANGE
			draw_line(pos, end, Color(TELEGRAPH, 0.08 + 0.1 * st), 14.0 * (1.0 - st) + 3.0)
			draw_line(pos, end, Color(TELEGRAPH, 0.35 + 0.6 * st), 1.5 + st, true)
			draw_circle(pos + dir * (radii[i] + 6.0), 3.0 + 5.0 * st, Color(1.0, 0.8, 0.6, 0.5 + 0.5 * st))
		elif windups[i] > 0.0:
			var total := maxf(0.05, float(atk.get("windup", 0.5)))
			var t := clampf(1.0 - windups[i] / total, 0.0, 1.0)
			match String(atk.get("kind", "")):
				"slam":
					var radius := float(atk.get("radius", 100.0))
					_batch_circle(pos, radius, Color(TELEGRAPH, 0.10 * base_a), seg)
					_batch_circle(pos, radius * t, Color(TELEGRAPH_NOW if hot else TELEGRAPH, 0.22 * fill_a), seg)
					if not crowded: post_fx.append(FxArt.marching_ring.bind(self, pos, radius, tele_t, Color(TELEGRAPH, 0.7), 2.5))
					if not crowded: post_fx.append(FxArt.closing_ripples.bind(self, pos, radius, tele_t, Color(TELEGRAPH.lightened(0.3), 0.6)))
					_hatch_circle(pos, radius, Color.WHITE)
				"cone":
					var radius := float(atk.get("range", 160.0)) + 20.0
					var half := deg_to_rad(float(atk.get("angle", 60.0))) / 2.0
					_batch_convex(_cone_points(pos, dir, radius, half), Color(TELEGRAPH, 0.10 * base_a))
					if t > 0.03:
						_batch_convex(_cone_points(pos, dir, radius * t, half), Color(TELEGRAPH_NOW if hot else TELEGRAPH, 0.22 * fill_a))
					var outline := _cone_points(pos, dir, radius, half)
					outline.append(outline[0])
					draw_polyline(outline, Color(TELEGRAPH, 0.7), 2.0, true)
					if not crowded: post_fx.append(FxArt.chevrons.bind(self, pos, dir, radius, radius * sin(half) * 0.35, tele_t, Color(TELEGRAPH.lightened(0.3), 0.75)))   # flechas hacia fuera (T99)
				"charge":
					var length := float(atk.get("dash_speed", 600.0)) * float(atk.get("dash_time", 0.5))
					var w := float(atk.get("width", 30.0)) + radii[i]
					var side := dir.orthogonal() * w * 0.5
					_batch_convex(PackedVector2Array([pos + side, pos + side + dir * length, pos - side + dir * length, pos - side]), Color(TELEGRAPH, 0.10 * base_a))
					if t > 0.03:   # con t = 0 el polígono no tiene área y no se puede triangular
						_batch_convex(PackedVector2Array([pos + side, pos + side + dir * length * t, pos - side + dir * length * t, pos - side]), Color(TELEGRAPH_NOW if hot else TELEGRAPH, 0.22 * fill_a))
					draw_polyline(PackedVector2Array([pos + side, pos + side + dir * length]), Color(TELEGRAPH, 0.6), 2.0, true)
					draw_polyline(PackedVector2Array([pos - side, pos - side + dir * length]), Color(TELEGRAPH, 0.6), 2.0, true)
					if not crowded: post_fx.append(FxArt.chevrons.bind(self, pos, dir, length, w * 0.35, tele_t, Color(TELEGRAPH.lightened(0.3), 0.8)))   # hacia dónde embiste (T99)
				"blink":
					var dest := attack_dirs[i]
					draw_arc(dest, radii[i] + 6.0, 0.0, TAU, 24, Color(Color(atk.get("color", "c08aff")), 0.4 + 0.5 * t), 2.0, true)
					draw_circle(dest, (radii[i] + 6.0) * t, Color(Color(atk.get("color", "c08aff")), 0.2))
				"summon":
					# Círculo de invocación con runas de código girando.
					var sc := Color(atk.get("color", "7a4ad9"))
					draw_arc(pos, radii[i] + 30.0, 0.0, TAU, 32, Color(sc, 0.3 + 0.5 * t), 2.0, true)
					for k in 6:
						var ra := TAU * k / 6.0 + t * 3.0
						draw_string(font, pos + Vector2.from_angle(ra) * (radii[i] + 30.0) + Vector2(-4, 4), "#$%&{}"[k], HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(sc, 0.4 + 0.6 * t))
				"seeker":
					var oc := Color(atk.get("color", "5cd0ff"))
					draw_circle(pos + dir * (radii[i] + 8.0), 4.0 + 8.0 * t, Color(oc, 0.35))
					draw_circle(pos + dir * (radii[i] + 8.0), 2.0 + 4.0 * t, oc)
				"lob_pool":
					var target: Vector2 = attack_dirs[i]
					var pr_radius := float(atk.get("radius", 70.0))
					var lc := Color(atk.get("color", "6fd36b"))
					_batch_circle(target, pr_radius, Color(lc, 0.08), 28)
					_batch_circle(target, pr_radius * t, Color(lc, 0.2), 28)
					_batch_ring(target, pr_radius, 2.0, Color(lc, 0.7), 32)
					_hatch_circle(target, pr_radius, Color.WHITE)
					var arc_top := pos.lerp(target, t) + Vector2(0, -sin(t * PI) * 90.0)
					draw_circle(arc_top, 6.0, lc)
				"ranged":
					draw_line(pos, pos + dir * 60.0, Color(Color(atk.get("color", "e0c040")), 0.6 * t), 2.0, true)
					draw_circle(pos + dir * (radii[i] + 4.0), 3.0 + 4.0 * t, Color(atk.get("color", "e0c040")))
		if casting.has(ids[i]):
			var cast: Dictionary = casting[ids[i]]
			var def: Dictionary = cast["def"]
			var t: float = 1.0 - cast["time"] / maxf(0.05, cast["total"])
			var label: String = "¡%s!" % def.get("name", "")
			var top := pos + Vector2(-150.0, -visual_radius(radii[i]) * 1.1 - 40.0)
			draw_string_outline(font, top, label, HORIZONTAL_ALIGNMENT_CENTER, 300.0, 18, 5, Color.BLACK)
			draw_string(font, top, label, HORIZONTAL_ALIGNMENT_CENTER, 300.0, 18, Color(def.get("color", "ff8c2a")))
			draw_arc(pos, radii[i] + 10.0, -PI / 2.0, -PI / 2.0 + TAU * t, 40, Color(def.get("color", "ff8c2a")), 3.0, true)
			if String(def.get("kind", "")) == "projectile_nova":
				# Aviso de la nova: las líneas por donde saldrán los proyectiles (los huecos son seguros).
				var count := int(def.get("count", 12))
				var nc := Color(def.get("color", "ff5050"))
				for k in count:
					var ray := Vector2.from_angle(float(cast.get("offset", 0.0)) + TAU * k / count)
					draw_line(pos + ray * (radii[i] + 14.0), pos + ray * (radii[i] + 60.0 + 260.0 * t), Color(nc, 0.15 + 0.35 * t), 3.0, true)
	_flush_batch()   # círculos de aviso de todos los enemigos: una llamada
	for f in post_fx:   # bordes y flechas de los avisos, encima de los rellenos (T99)
		f.call()
	for m in marks:
		draw_string_outline(font, m[0], "!", HORIZONTAL_ALIGNMENT_CENTER, 40.0, 26, 6, Color.BLACK)
		draw_string(font, m[0], "!", HORIZONTAL_ALIGNMENT_CENTER, 40.0, 26, m[1])
	# Charcos de daño degenerativo: burbujean y se desvanecen al final.
	var now := Time.get_ticks_msec() / 1000.0
	for pool in pools:
		var fade: float = clampf(pool["life"] / 0.8, 0.0, 1.0)
		var pc: Color = pool["color"]
		var pp: Vector2 = pool["pos"]
		if pool.get("pit", false):
			_draw_pit(pp, pool["radius"], int(pool.get("seed", 0)), fade)
			continue
		draw_set_transform(pp, 0.0, Vector2(1.0, 0.6))
		draw_circle(Vector2.ZERO, pool["radius"], Color(pc, 0.22 * fade))
		draw_circle(Vector2.ZERO, pool["radius"] * 0.7, Color(pc, 0.18 * fade))
		draw_arc(Vector2.ZERO, pool["radius"], 0.0, TAU, 32, Color(pc, 0.55 * fade), 2.0, true)
		draw_set_transform(Vector2.ZERO)
		for k in 4:
			var ph := fmod(now * 0.9 + k * 0.25 + pp.x * 0.01, 1.0)
			var bp := pp + Vector2(cos(k * 1.9) * pool["radius"] * 0.5, sin(k * 2.7) * pool["radius"] * 0.25)
			draw_circle(bp + Vector2(0, -ph * 10.0), 2.0 + ph * 3.0, Color(pc.lightened(0.3), 0.6 * (1.0 - ph) * fade))
	for h in hazards:
		var t: float = clampf(h["time"] / h["delay"], 0.0, 1.0)
		var c: Color = h["color"]
		if h.get("kind", "") == "beam":
			var b: Vector2 = h["pos"] + h["dir"] * h["length"]
			draw_line(h["pos"], b, Color(c, 0.10), h["radius"] * 2.0)
			draw_line(h["pos"], b, Color(c, 0.25 + 0.5 * t), 2.0 + 4.0 * t, true)
			continue
		if h.get("kind", "") == "safe_zones":
			_draw_safe_zones(h, t)
			continue
		if h.get("kind", "") == "break":
			_draw_breaking_floor(h, t)
			continue
		draw_circle(h["pos"], h["radius"], Color(c, 0.10))
		draw_circle(h["pos"], h["radius"] * t, Color(c, 0.25))
		draw_arc(h["pos"], h["radius"], 0.0, TAU, 40, Color(c, 0.8), 2.0, true)
		_hatch_circle(h["pos"], h["radius"], Color.WHITE)
	_draw_channels()
	for fx in _flashes_fx:
		var a: float = 1.0 - fx["time"] / 0.25
		var c: Color = fx["color"]
		if fx["type"] == "beam":
			draw_line(fx["pos"], fx["end"], Color(c, 0.7 * a), fx["radius"] * 2.0)
			draw_line(fx["pos"], fx["end"], Color(1, 1, 1, 0.8 * a), fx["radius"] * 0.5)
			continue
		if fx["type"] == "cone":
			draw_colored_polygon(_cone_points(fx["pos"], fx["dir"], fx["radius"], fx["half"]), Color(c, 0.45 * a))
		else:
			draw_circle(fx["pos"], fx["radius"], Color(c, 0.45 * a))
	# (T279) Proyectiles: sombras, estelas y cuerpos en el lote (antes, cuatro llamadas de dibujo cada uno).
	for pr in projectiles:   # sombras en el suelo, debajo de todos los proyectiles
		_batch_oval(pr["pos"] + Vector2(0, SkillController.PROJECTILE_SHADOW_DROP), maxf(4.0, float(pr["radius"])), 0.45, Color(0, 0, 0, 0.22))
	for pr in projectiles:
		var c: Color = pr["color"]
		if pr.has("orb"):
			# Orbe perseguidor: halo que pulsa y se apaga al final de su vida.
			var life_fade: float = clampf(pr["life"] / 1.0, 0.25, 1.0)
			var pulse := 0.5 + 0.5 * sin(now * 8.0 + pr["pos"].x * 0.05)
			_batch_circle(pr["pos"], pr["radius"] * (1.6 + 0.3 * pulse), Color(c, 0.18 * life_fade))
			_batch_circle(pr["pos"], pr["radius"], Color(c, 0.85 * life_fade))
			_batch_circle(pr["pos"], pr["radius"] * 0.4, Color(1, 1, 1, 0.9 * life_fade))
			continue
		var dir: Vector2 = pr["vel"].normalized()
		var side := dir.orthogonal() * float(pr["radius"]) * 0.5
		_batch_convex(PackedVector2Array([pr["pos"] - dir * 16.0 + side, pr["pos"] + side, pr["pos"] - side, pr["pos"] - dir * 16.0 - side]), Color(c, 0.45))
		_batch_circle(pr["pos"], pr["radius"], c)
		_batch_circle(pr["pos"], pr["radius"] * 0.45, Color.WHITE)
	_flush_batch()


## Losa a punto de romperse: grietas que crecen desde el centro y un relleno rojo
## que se llena como el de los golpes pesados.
func _draw_breaking_floor(h: Dictionary, t: float) -> void:
	var p: Vector2 = h["pos"]
	var r: float = h["radius"]
	var sd: int = h["seed"]
	draw_circle(p, r, Color(TELEGRAPH, 0.10))
	draw_circle(p, r * t, Color(TELEGRAPH, 0.24))
	FxArt.marching_ring(self, p, r, Time.get_ticks_msec() / 1000.0, Color(TELEGRAPH, 0.55 + 0.45 * t))   # borde de trazos (T99)
	for k in 6:
		var a := TAU * k / 6.0 + sd
		var mid := p + Vector2.from_angle(a + 0.3) * r * 0.45 * t
		var tip := p + Vector2.from_angle(a - 0.15) * r * 0.95 * t
		draw_polyline(PackedVector2Array([p, mid, tip]), Color(0.1, 0.07, 0.05, 0.85), 2.5)
	_hatch_circle(p, r, Color.WHITE)


## Agujero en el suelo (losa rota): negro con borde irregular de cascotes.
func _draw_pit(p: Vector2, r: float, sd: int, fade: float) -> void:
	var pts := PackedVector2Array()
	for k in 16:
		pts.append(p + Vector2.from_angle(TAU * k / 16.0) * r * (0.85 + 0.15 * sin(k * 2.3 + sd)) * Vector2(1.0, 0.75))
	draw_colored_polygon(pts, Color(0.02, 0.01, 0.03, 0.92 * fade))
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.45, 0.38, 0.3, 0.8 * fade), 3.0)
	_hatch_circle(p, r * 0.8, Color(0.6, 0.2, 0.9))


## Zonas seguras: la arena entera en rojo que se oscurece con el aviso y unos
## círculos verdes (con cruces en modo daltónico) que giran: ahí no te toca.
func _draw_safe_zones(h: Dictionary, t: float) -> void:
	var c: Color = h["color"]
	var center: Vector2 = h["pos"]
	draw_circle(center, h["radius"], Color(c, 0.06 + 0.12 * t))
	draw_arc(center, h["radius"], 0.0, TAU, 64, Color(c, 0.4 + 0.5 * t), 4.0, true)
	for s in h["safe"]:
		var sc: Vector2 = center + Vector2.from_angle(s["angle"]) * float(s["dist"])
		var sr: float = s["radius"]
		draw_circle(sc, sr, Color(0.15, 0.6, 0.3, 0.45))
		draw_arc(sc, sr, 0.0, TAU, 36, Color(0.6, 1.0, 0.7, 0.9), 3.0, true)
		if Ailments.colorblind:
			for k in 4:
				var d := Vector2.from_angle(PI / 4.0 + PI / 2.0 * k) * sr * 0.5
				draw_line(sc - d, sc + d, Color(1, 1, 1, 0.7), 3.0)
	if Ailments.colorblind:
		_hatch_circle(center, h["radius"], Color.WHITE)


## Adds que canalizan: un hilo hacia el jefe que se tensa y un aro con lo que les queda.
func _draw_channels() -> void:
	for add_id in _channels:
		var ai := index_of(add_id)
		var ch: Dictionary = _channels[add_id]
		var bi := index_of(ch["boss_id"])
		if ai == -1 or bi == -1:
			continue
		var frac := 1.0 - float(ch["time"]) / maxf(0.01, float(ch["total"]))
		var c: Color = ch["color"]
		draw_line(positions[ai], positions[bi], Color(c, 0.25 + 0.6 * frac), 2.0 + 4.0 * frac, true)
		draw_arc(positions[ai], radii[ai] + 12.0, -PI / 2.0, -PI / 2.0 + TAU * frac, 32, Color(c.lerp(TELEGRAPH, frac), 0.95), 4.0, true)
		if frac > 0.75:
			draw_arc(positions[ai], radii[ai] + 18.0, 0.0, TAU, 24, Color(TELEGRAPH, 0.4 + 0.5 * sin(Time.get_ticks_msec() / 60.0)), 2.0, true)


static func _cone_points(origin: Vector2, dir: Vector2, radius: float, half: float) -> PackedVector2Array:
	var pts := PackedVector2Array([origin])
	for k in 13:
		pts.append(origin + dir.rotated(lerpf(-half, half, k / 12.0)) * radius)
	return pts


## Efectos visuales baratos de cada estado sobre el enemigo.
## Versión barata de los efectos (muchos enemigos en pantalla): un halo del color
## de cada estado activo y un aro del primer afijo, sin partículas ni suavizado.
func _draw_ailment_fx_simple(i: int) -> void:
	var p := positions[i] + Vector2(0, -radii[i] * 0.4)
	var r := radii[i] * 1.2
	var k := 0
	if burn_time[i] > 0.0:
		_shape_disc(p, r, Color(Ailments.color(Ailments.BURN), 0.22))
		k += 1
	if shock_time[i] > 0.0:
		_shape_disc(p, r + k * 2.0, Color(Ailments.color(Ailments.SHOCK), 0.22))
		k += 1
	if chill_time[i] > 0.0:
		_shape_disc(p, r + k * 2.0, Color(Ailments.color(Ailments.CHILL), 0.22))
		k += 1
	if poison_time[i] > 0.0:
		_shape_disc(p, r + k * 2.0, Color(Ailments.color(Ailments.POISON), 0.22))
		k += 1
	if bleed_time[i] > 0.0:
		_shape_disc(p, r + k * 2.0, Color(Ailments.color(Ailments.BLEED), 0.22))
	if freeze_time[i] > 0.0:
		_shape_disc(p, r, Color(0.8, 0.95, 1.0, 0.45))
	var aff: Array = traits[i].get("affixes", [])
	if not aff.is_empty():
		_batch_ring(positions[i], radii[i] * 1.55, 2.0, Color(affix_defs().get(aff[0], {}).get("color", "ffffff")))


func _draw_ailment_fx(i: int, tt: float) -> void:
	var p := positions[i]
	var r := radii[i]
	var jitter := ids[i] * 0.37
	if dot_time[i] > 0.0:
		# Burbujas de corrupción.
		for k in 3:
			var ph := fmod(tt * 1.2 + k / 3.0 + jitter, 1.0)
			draw_circle(p + Vector2((k - 1) * r * 0.5, -r - ph * 16.0), 2.5, Color(0.7, 0.3, 0.9, 0.8 * (1.0 - ph)))
	# Veneno, quemado y sangrado (T99: formas de llama, burbujas que revientan y gotas).
	if poison_time[i] > 0.0:
		FxArt.bubbles(self, p + Vector2(0, -r * 0.4), r, tt, jitter + 0.5, Color(0.45, 0.9, 0.4))
	if burn_time[i] > 0.0:
		FxArt.flames(self, p + Vector2(0, -r * 0.2), r, tt, jitter)
	if bleed_time[i] > 0.0:
		FxArt.drops(self, p + Vector2(0, -r * 0.3), r, tt, jitter)
	if shock_time[i] > 0.0:
		_draw_shock_fx(p, r, tt, jitter)
	if freeze_time[i] > 0.0 or chill_time[i] > 0.0:
		_draw_frost_fx(p, r, tt, jitter, freeze_time[i] > 0.0)


## Electrocutado: arcos que no paran, un resplandor amarillo y chispas que saltan.
func _draw_shock_fx(p: Vector2, r: float, tt: float, jitter: float) -> void:
	var c := p + Vector2(0, -r * 0.4)
	draw_circle(c, r * 1.25, Color(1.0, 0.95, 0.4, 0.10 + 0.06 * sin(tt * 18.0 + jitter)))
	for k in 3:  # tres arcos persistentes, cada uno cambia de forma ~10 veces por segundo
		var seed_t := floorf(tt * 10.0 + k * 3.0 + jitter)
		var a := fposmod(seed_t * 2.399 + k * 2.1, TAU)
		var from := c + Vector2.from_angle(a) * r * 0.5
		var to := c + Vector2.from_angle(a + 0.9 + fposmod(seed_t * 1.7, 1.2)) * r * 1.3
		var pts := PackedVector2Array([from])
		for s in 1:
			var mid := from.lerp(to, 0.5) + (to - from).orthogonal().normalized() * (fposmod(seed_t * 3.1, 1.0) - 0.5) * r
			pts.append(mid)
		pts.append(to)
		draw_polyline(pts, Color(1.0, 0.95, 0.5, 0.9), 1.8, true)
		draw_circle(to, 1.8, Color(1.0, 1.0, 0.8, 0.9))
	for k in 4:  # chispas sueltas que se apagan
		var ph := fposmod(tt * 2.3 + k * 0.25 + jitter, 1.0)
		var dir := Vector2.from_angle(k * 1.7 + floorf(tt * 2.3 + k * 0.25 + jitter) * 0.9)
		draw_circle(c + dir * r * (0.8 + ph * 0.9), 1.5 * (1.0 - ph), Color(1.0, 0.95, 0.4, 1.0 - ph))


## Helado/congelado: escarcha que cubre el sprite, copos que caen y cristales en la base.
func _draw_frost_fx(p: Vector2, r: float, tt: float, jitter: float, frozen: bool) -> void:
	var c := p + Vector2(0, -r * 0.45)
	var cover := PackedVector2Array()
	for k in 18:  # silueta irregular de escarcha sobre el cuerpo
		var a := TAU * k / 18.0
		var wob := 1.0 + 0.08 * sin(a * 5.0 + jitter)
		cover.append(c + Vector2(cos(a) * r * 1.05 * wob, sin(a) * r * 1.5 * wob))
	draw_colored_polygon(cover, Color(0.72, 0.92, 1.0, 0.42 if frozen else 0.2))
	# Cristales de la base (más altos y claros si está congelado).
	var n := 7 if frozen else 4
	for k in n:
		var bx := (float(k) / (n - 1) - 0.5) * r * 2.2
		var h := r * (0.5 + 0.5 * fposmod(sin(k * 12.9898 + jitter) * 43758.5, 1.0)) * (1.5 if frozen else 0.8)
		var base := p + Vector2(bx, r * 0.5)
		draw_colored_polygon(PackedVector2Array([base + Vector2(-3, 0), base + Vector2(0, -h), base + Vector2(3, 0)]),
			Color(0.82, 0.96, 1.0, 0.85 if frozen else 0.6))
	if frozen:
		draw_polyline(cover + PackedVector2Array([cover[0]]), Color(0.88, 0.98, 1.0, 0.9), 1.5, true)
	else:
		draw_set_transform(p + Vector2(0, r * 0.5), 0.0, Vector2(1.0, 0.45))
		draw_arc(Vector2.ZERO, r * 1.3, 0.0, TAU, 20, Color(0.55, 0.8, 1.0, 0.7), 2.0, true)
		draw_set_transform(Vector2.ZERO)
	for k in 3:  # copos que caen
		var ph := fposmod(tt * 0.8 + k / 3.0 + jitter, 1.0)
		var q := c + Vector2((k - 1) * r * 0.7 + sin(tt * 2.0 + k) * 3.0, -r * 1.5 + ph * r * 2.4)
		draw_circle(q, 1.6, Color(0.9, 0.98, 1.0, 0.9 * (1.0 - ph * 0.6)))


## Aro de color por afijo, girando alrededor del enemigo.
func _draw_affix_fx(i: int, tt: float) -> void:
	var aff: Array = traits[i].get("affixes", [])
	if aff.is_empty():
		return
	var k := 0
	if float(traits[i].get("shield", 0.0)) > 0.0:
		draw_arc(positions[i] + Vector2(0, -radii[i] * 0.4), radii[i] * 1.5, 0.0, TAU, 28, Color(0.55, 0.8, 1.0, 0.6), 3.0, true)
	for aid in aff:
		var c := Color(affix_defs().get(aid, {}).get("color", "ffffff"))
		var radius := radii[i] * 1.55 + k * 4.0
		var a0 := tt * (1.6 + k * 0.5) + ids[i]
		draw_set_transform(positions[i] + Vector2(0, radii[i] * 0.5), 0.0, Vector2(1.0, 0.5))
		for q in 3:
			draw_arc(Vector2.ZERO, radius, a0 + TAU * q / 3.0, a0 + TAU * q / 3.0 + 1.3, 10, Color(c, 0.85), 2.5, true)
		draw_set_transform(Vector2.ZERO)
		k += 1


func _draw_stun(p: Vector2) -> void:
	# Candado girando: proceso bloqueado.
	var a := Time.get_ticks_msec() / 300.0
	for k in 3:
		var q := p + Vector2.from_angle(a + TAU * k / 3.0) * Vector2(12, 5)
		_batch_circle(q, 2.5, STUN_ORBIT, 6)
	_batch_rect(Rect2(p + Vector2(-5, -3), Vector2(10, 8)), STUN_LOCK)
	_batch_arc(p + Vector2(0, -3), 4.0, PI, TAU, 2.0, STUN_LOCK, 6)


func _kill(i: int) -> void:
	last_killer = killer_of(i)
	var rarity := rarities[i]
	var info: Dictionary = Rarity.ENEMY_INFO[rarity]
	var types_list := enemy_types()
	var type_mult: float = types_list[types[i]].get("xp_mult", 1.0) if types[i] < types_list.size() else 1.0
	var xp := int(BASE_EXPERIENCE * info.xp_mult * type_mult * (1.0 + 0.15 * (area_level - 1)))
	var pos := positions[i]
	var type_id: String = types_list[types[i]]["id"] if types[i] < types_list.size() else ""
	# Explosión al morir: solo la más grande (Termonuclear sustituye a Explosivo).
	var best_boom := {}
	var boom_color := Color("ffb030")
	for aid in traits[i].get("affixes", []):
		var boom: Dictionary = affix_defs().get(aid, {}).get("death_explosion", {})
		if not boom.is_empty() and float(boom.get("radius", 100.0)) > float(best_boom.get("radius", 0.0)):
			best_boom = boom
			boom_color = Color(affix_defs()[aid].get("color", "ffb030"))
	if not best_boom.is_empty():
		hazards.append({"pos": pos, "radius": float(best_boom.get("radius", 100.0)), "time": 0.0, "delay": float(best_boom.get("delay", 0.9)),
			"damage": damages[i] * float(best_boom.get("damage_mult", 2.0)), "color": boom_color})
	boss_phases.erase(ids[i])
	phase_shield.erase(ids[i])
	var was_nemesis: bool = (traits[i] as Dictionary).get("nemesis", false)
	last_killed_id = ids[i]
	last_kill_kind = _kill_type if _kill_type != "" else "physical"
	_death_feedback(i)
	_remove(i)
	enemy_killed.emit(rarity, xp, pos, type_id)
	last_killed_id = 0
	if was_nemesis:
		nemesis_killed.emit(pos)


## Muerte con estilo según lo que lo mató (ver ImpactFx.death) y su sonido.
func _death_feedback(i: int) -> void:
	var kind := _kill_type if _kill_type != "" else "physical"
	_kill_type = ""
	var material := material_of(i)
	if impact:
		var tint := Rarity.enemy_color(rarities[i]) if rarities[i] != Rarity.Enemy.NORMAL else Color("c8b8a0")
		impact.death(positions[i] - Vector2(0.0, radii[i] * 0.6), kind, visual_radius(radii[i]) * 0.5, tint, material)
	if leaves_corpse(kind, material):
		var all_types := enemy_types()
		var t: Dictionary = all_types[types[i]] if types[i] < all_types.size() else {}
		corpses.append({"pos": positions[i], "row": float(EnemySheet.row(int(t.get("sprite_row", 0)), EnemySheet.Dir.SIDE)), "left": facings[i] > 0.5,
			"size": draw_size(radii[i], float(t.get("scale", 1.0))), "t": CORPSE_TIME})
		if corpses.size() > MAX_CORPSES:
			corpses.pop_front()
	match kind:
		"fire":
			Sfx.play("death_ash", -10.0)
		"cold":
			Sfx.play("shatter", -12.0)
		"lightning":
			Sfx.play("arc", -14.0)
		"chaos":
			Sfx.play("poison", -14.0)
		_:
			# Físico: según de qué está hecho (chatarra, añicos, carne o bits).
			match material:
				"metal":
					Sfx.play("hit_metal", -10.0, 0.8)
				"crystal":
					Sfx.play("shatter", -12.0, 1.2)
				"flesh":
					Sfx.play("hit_flesh", -10.0, 0.85)
				_:
					Sfx.play("death_decompile", -14.0)


## Borrado O(1): el último enemigo ocupa el hueco.
## Inyección de Prompt (T209): saca al enemigo i de su bando sin matarlo y devuelve lo que
## hace falta para que pelee del lado del jugador y, al acabar, darlo por muerto con
## release_charmed (su experiencia y su botín no se pierden).
func take_for_charm(i: int) -> Dictionary:
	var types_list := enemy_types()
	var t: Dictionary = types_list[types[i]] if types[i] < types_list.size() else {}
	var info := {"type": types[i], "rarity": rarities[i], "damage": damages[i], "name": names[i],
		"sprite_row": int(t.get("sprite_row", 0)), "type_id": String(t.get("id", "")), "radius": radii[i]}
	boss_phases.erase(ids[i])
	phase_shield.erase(ids[i])
	_remove(i)
	return info


## El enemigo convertido «se cuelga» y cae: cuenta como muerto (experiencia y botín).
func release_charmed(info: Dictionary, pos: Vector2) -> void:
	var rarity := int(info["rarity"])
	var types_list := enemy_types()
	var type_mult: float = types_list[int(info["type"])].get("xp_mult", 1.0) if int(info["type"]) < types_list.size() else 1.0
	var xp := int(BASE_EXPERIENCE * Rarity.ENEMY_INFO[rarity].xp_mult * type_mult * (1.0 + 0.15 * (area_level - 1)))
	enemy_killed.emit(rarity, xp, pos, String(info["type_id"]))


func _remove(i: int) -> void:
	var last := positions.size() - 1
	abilities.erase(ids[i])
	casting.erase(ids[i])
	_cache_hit.erase(ids[i])
	_last_pos.erase(ids[i])
	if i != last:
		ids[i] = ids[last]
		positions[i] = positions[last]
		lives[i] = lives[last]
		max_lives[i] = max_lives[last]
		damages[i] = damages[last]
		speeds[i] = speeds[last]
		radii[i] = radii[last]
		cooldowns[i] = cooldowns[last]
		rarities[i] = rarities[last]
		types[i] = types[last]
		facings[i] = facings[last]
		phases[i] = phases[last]
		flashes[i] = flashes[last]
		names[i] = names[last]
		stuns[i] = stuns[last]
		windups[i] = windups[last]
		attack_dirs[i] = attack_dirs[last]
		dashes[i] = dashes[last]
		dash_hit[i] = dash_hit[last]
		immune[i] = immune[last]
		dot_dps[i] = dot_dps[last]
		dot_time[i] = dot_time[last]
		burn_dps[i] = burn_dps[last]
		burn_time[i] = burn_time[last]
		shock_time[i] = shock_time[last]
		shock_amp[i] = shock_amp[last]
		chill_time[i] = chill_time[last]
		freeze_time[i] = freeze_time[last]
		poison_dps[i] = poison_dps[last]
		poison_time[i] = poison_time[last]
		poison_stacks[i] = poison_stacks[last]
		bleed_dps[i] = bleed_dps[last]
		bleed_time[i] = bleed_time[last]
		knocks[i] = knocks[last]
		traits[i] = traits[last]
	_resize_all(last)


func _resize_all(n: int) -> void:
	ids.resize(n)
	positions.resize(n)
	lives.resize(n)
	max_lives.resize(n)
	damages.resize(n)
	speeds.resize(n)
	radii.resize(n)
	cooldowns.resize(n)
	rarities.resize(n)
	types.resize(n)
	facings.resize(n)
	phases.resize(n)
	flashes.resize(n)
	names.resize(n)
	stuns.resize(n)
	windups.resize(n)
	attack_dirs.resize(n)
	dashes.resize(n)
	dash_hit.resize(n)
	immune.resize(n)
	dot_dps.resize(n)
	dot_time.resize(n)
	burn_dps.resize(n)
	burn_time.resize(n)
	shock_time.resize(n)
	shock_amp.resize(n)
	chill_time.resize(n)
	freeze_time.resize(n)
	poison_dps.resize(n)
	poison_time.resize(n)
	poison_stacks.resize(n)
	bleed_dps.resize(n)
	bleed_time.resize(n)
	knocks.resize(n)
	traits.resize(n)


# --- Presión con multitud (T284): manadas que despiertan y turnos de ataque ---

## Reglas de multitud: las pone World en las zonas generadas de la historia. Fuera de ellas
## (oleadas, incidentes, arenas de jefe, pruebas) todo va como siempre.
var crowd_rules := false
## Los que aparecen mientras esto vale true nacen dormidos: la población de la zona al entrar.
## Lo que aparece después (emboscadas, invocados, pruebas de estrés) nace despierto.
var spawn_asleep := false
## Un enemigo sin despertar te ve desde aquí (antes, cualquiera a menos de `aggro_range`,
## 850 px, iba a por ti: en una plaza abierta, diez manadas a la vez).
const NOTICE_RANGE := 320.0
## Al despertar avisa a los suyos: los dormidos a esta distancia despiertan tras PACK_ALERT_DELAY.
const PACK_ALERT := 230.0
const PACK_ALERT_DELAY := 0.35
## Golpes cuerpo a cuerpo de enemigos normales por ATTACK_INTERVAL a un mismo jugador, y
## disparos que empiezan a prepararse por RANGED_WINDOW. Los élites y los únicos no esperan turno.
const MELEE_SLOTS := 3
## Embestidas, golpes de área y conos de enemigos normales que empiezan a prepararse por SPECIAL_WINDOW
## (eran la mitad del daño y, apilados, no hay quien los lea ni los esquive).
const SPECIAL_SLOTS := 2
const SPECIAL_WINDOW := 1.0
const RANGED_SLOTS := 3
const RANGED_WINDOW := 0.8
var melee_hits_total := 0
var _alerts: Array = []   # [posición, segundos que faltan]
var _turns := {}          # quién recibe (o &"ranged") -> momentos (`_clock`) de los últimos turnos dados


## Para medir (piloto táctil, T284): daño lanzado al jugador por tipo de ataque, antes de sus defensas.
var tally_on := false
var damage_tally := {}


func _tally(key: String, amount: float) -> void:
	damage_tally[key] = float(damage_tally.get(key, 0.0)) + amount


## ¿Despierta el dormido `i`? Te ve de cerca o ya lo han herido. Si despierta, avisa a su manada.
func _wakes(i: int, tr_i: Dictionary, dist: float) -> bool:
	if dist >= NOTICE_RANGE and lives[i] >= max_lives[i]:
		return false
	tr_i.erase("asleep")
	_alerts.append([positions[i], PACK_ALERT_DELAY])
	return true


## Los avisos cumplidos despiertan a los dormidos cercanos (un solo salto: no se encadenan).
func _spread_alerts(delta: float) -> void:
	for k in range(_alerts.size() - 1, -1, -1):
		var a: Array = _alerts[k]
		a[1] = float(a[1]) - delta
		if float(a[1]) > 0.0:
			continue
		_alerts.remove_at(k)
		var at: Vector2 = a[0]
		for j in positions.size():
			if (traits[j] as Dictionary).has("asleep") and positions[j].distance_squared_to(at) < PACK_ALERT * PACK_ALERT:
				(traits[j] as Dictionary).erase("asleep")


## Pide turno: true si en los últimos `window` segundos se dieron menos de `slots` a `key`.
func _turn(key: Variant, slots: int, window: float) -> bool:
	var given: Array = _turns.get(key, [])
	while not given.is_empty() and _clock - float(given[0]) > window:
		given.pop_front()
	if given.size() >= slots:
		_turns[key] = given
		return false
	given.append(_clock)
	_turns[key] = given
	return true


## Cuántos siguen sin despertar (para las pruebas y el piloto).
func asleep_count() -> int:
	var n := 0
	for tr in traits:
		if (tr as Dictionary).has("asleep"):
			n += 1
	return n


## Enemigos dormidos (T279): a más de DORMANT_RANGE veces el alcance de alerta de su objetivo.
const DORMANT_RANGE := 1.6
const DORMANT_EVERY := 8
## Cuántos se saltaron el paso entero en la última simulación (para medir y para las pruebas).
var dormant_last := 0

## Obstáculos por celdas (T279): cada enemigo miraba los 150 de la zona en cada paso.
const OBSTACLE_CELL := 160.0
const OBSTACLE_REACH := 70.0   # radio de enemigo hasta el que vale la rejilla; los mayores miran todos
var _obstacle_grid := {}
var _obstacle_sig := Vector3(-1, 0, 0)
const _NO_OBSTACLES: Array[Vector3] = []


func _obstacles_near(p: Vector2, r: float) -> Array[Vector3]:
	if obstacles.is_empty():
		return _NO_OBSTACLES
	if r > OBSTACLE_REACH:
		return obstacles
	var sig := Vector3(obstacles.size(), obstacles[0].x + obstacles[obstacles.size() - 1].x, obstacles[0].y + obstacles[obstacles.size() - 1].y)
	if sig != _obstacle_sig:   # cambió la zona
		_obstacle_sig = sig
		_obstacle_grid.clear()
		for o in obstacles:
			var reach := o.z + OBSTACLE_REACH
			for cx in range(floori((o.x - reach) / OBSTACLE_CELL), floori((o.x + reach) / OBSTACLE_CELL) + 1):
				for cy in range(floori((o.y - reach) / OBSTACLE_CELL), floori((o.y + reach) / OBSTACLE_CELL) + 1):
					var key := Vector2i(cx, cy)
					if not _obstacle_grid.has(key):
						var fresh: Array[Vector3] = []
						_obstacle_grid[key] = fresh
					(_obstacle_grid[key] as Array[Vector3]).append(o)
	var bucket: Variant = _obstacle_grid.get(Vector2i(floori(p.x / OBSTACLE_CELL), floori(p.y / OBSTACLE_CELL)))
	return bucket if bucket != null else _NO_OBSTACLES


func _rebuild_grid() -> void:
	_grid.clear()
	for i in positions.size():
		var c := _cell_of(positions[i])
		var bucket = _grid.get(c)
		if bucket == null:
			_grid[c] = [i]
		else:
			bucket.append(i)


func _cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / GRID_CELL), floori(p.y / GRID_CELL))


## Nombre generado de un raro: "<fallo> <dueño>" o "<fallo> <epíteto>" (con su género).
static func rare_name() -> String:
	var bug: Array = Sim.pick(RARE_BUGS)
	if Sim.randf() < 0.5:
		return "%s %s" % [bug[0], Sim.pick(RARE_OWNERS)]
	return "%s %s" % [bug[0], Sim.pick(RARE_EPITHETS)[0 if bug[1] == "m" else 1]]


func _random_name(rarity: Rarity.Enemy) -> String:
	match rarity:
		Rarity.Enemy.ELITE:
			return rare_name()
		Rarity.Enemy.UNIQUE:
			return Sim.pick(UNIQUE_NAMES)
	return ""


# --- Medida de rendimiento (Prof, T278): envoltorios de las funciones de arriba ---

func _process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_process__body(delta)
	Prof.add(&"enemy_manager._process", prof_t)


func _physics_process(delta: float) -> void:
	var prof_t := Time.get_ticks_usec()
	_physics_process__body(delta)
	Prof.add(&"enemy_manager._physics_process", prof_t)


func _draw() -> void:
	var prof_t := Time.get_ticks_usec()
	_draw__body()
	Prof.add(&"enemy_manager._draw", prof_t)
