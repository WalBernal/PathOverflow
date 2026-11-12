class_name PartyMember
extends RefCounted
## Lo que es de cada jugador de la partida (T257): su personaje, sus habilidades, su racha,
## su informe de la zona y su botín. El del jugador de este equipo (`local`) usa lo de
## siempre del mundo (HUD, suelo, filtro); el de los demás lo lleva el anfitrión aparte y
## se lo entrega (`drops`), sin dibujarlo en su propia pantalla.

## A esta distancia de una baja, te toca su experiencia y tu botín (quien la hizo, siempre).
const SHARE_RANGE := 1400.0
## Niveles por debajo de la zona a partir de los cuales la experiencia en grupo se recorta,
## cuánto por nivel de más, y lo mínimo que queda.
const XP_GAP := 6
const XP_CUT_PER_LEVEL := 0.15
const XP_FLOOR := 0.1

var player: Player
var character: CharacterData
var skills: SkillController
var local := false
var streak := KillStreak.new()
## La visita a la zona en curso (como World._visit): para su informe.
var visit: Dictionary = {}
var rng := RandomNumberGenerator.new()
var generator: ItemGenerator
## Lo que ha hecho en esta zona.
var kills := 0
var deaths := 0
var experience := 0
## Caído («core dump», T259): cuánto lleva en el suelo y cuánto lleva un compañero a su lado.
var down := false
var down_time := 0.0
var revive := 0.0
## A cuántos compañeros ha levantado (para el informe de equipo, T260).
var revives := 0
## Su botín pendiente de entregar (jugadores que no son el local):
## [{kind: "item"|"tokens"|"patch", pos, item?, amount?, id?}].
var drops: Array = []


## Experiencia de una baja para un personaje de nivel `level` en una zona de nivel
## `zone_level`, jugando en grupo: entera, salvo que vaya muy por debajo de la zona.
static func shared_experience(amount: int, level: int, zone_level: int) -> int:
	var gap := zone_level - level - XP_GAP
	if gap <= 0:
		return amount
	return maxi(1, int(round(amount * maxf(XP_FLOOR, 1.0 - XP_CUT_PER_LEVEL * gap))))


# --- Que no se pueda «remolcar» sin jugar (T267) ---

## Tras tantos segundos sin pegar ni lanzar nada, la experiencia de las bajas de los demás
## se queda en esta parte (las que haces tú, siempre enteras).
const IDLE_AFTER := 20.0
const IDLE_SHARE := 0.25
## Diferencia de niveles entre dos jugadores a partir de la cual se avisa al juntarse.
const LEVEL_WARNING := 8

## Segundos que lleva sin hacer nada (pegar o lanzar).
var idle := 0.0
var _damage_seen := 0.0


## Un paso de su reloj: `damage_total` es todo el daño que lleva hecho.
func tick_effort(delta: float, damage_total: float) -> void:
	if damage_total > _damage_seen + 0.5:
		idle = 0.0
	else:
		idle += delta
	_damage_seen = damage_total


## Cuánto de la experiencia de una baja le toca según lo que lleva sin hacer nada.
static func effort(idle_seconds: float, own_kill := false) -> float:
	return 1.0 if own_kill or idle_seconds <= IDLE_AFTER else IDLE_SHARE


## La experiencia que le toca de una baja: recortada si va muy por debajo de la zona y si
## lleva un rato mirando.
func earned_experience(amount: int, zone_level: int, own_kill: bool) -> int:
	return maxi(1, roundi(shared_experience(amount, character.level, zone_level) * effort(idle, own_kill)))


## El aviso al juntarse dos jugadores de niveles muy distintos ("" si no hace falta).
## `mine` y `theirs`: los niveles; `their_name`: el otro.
static func level_warning(mine: int, theirs: int, their_name: String) -> String:
	if absi(mine - theirs) < LEVEL_WARNING:
		return ""
	if mine < theirs:
		return "%s es nivel %d y tú %d: en zonas por encima de tu nivel ganarás menos experiencia, y casi nada si solo miras." % [their_name, theirs, mine]
	return "%s es nivel %d y tú %d: en tus zonas ganará menos experiencia, y casi nada si solo mira." % [their_name, theirs, mine]


## «Zona de nivel 30 y tú 12: recibirás el 10 % de la experiencia.» ("" si la recibe entera).
static func zone_warning(level: int, zone_level: int) -> String:
	var part := shared_experience(100, level, zone_level)
	return "" if part >= 100 else "Esta zona es de nivel %d y tú %d: recibirás el %d %% de la experiencia." % [zone_level, level, part]


# --- Caer y reanimar, y la dificultad con más jugadores (T259, lo decidido en T247) ---

## Un compañero vivo tiene que quedarse este tiempo a esta distancia para reanimar.
const REVIVE_TIME := 3.0
const REVIVE_RANGE := 90.0
## Con cuánta vida vuelve.
const REVIVE_LIFE := 0.4
## Si nadie lo reanima en este tiempo, al campamento.
const DOWN_LIMIT := 30.0
## Por cada jugador además del primero: vida de los enemigos y cuántos normales salen.
const LIFE_PER_PLAYER := 0.7
const COUNT_PER_PLAYER := 0.25


static func life_mult(players: int) -> float:
	return 1.0 + LIFE_PER_PLAYER * maxi(0, players - 1)


## Cuántos enemigos normales salen donde con un jugador saldrían `count`.
static func scaled_count(count: int, players: int) -> int:
	return roundi(count * (1.0 + COUNT_PER_PLAYER * maxi(0, players - 1)))


## «2 jugadores: +70 % de vida enemiga y +25 % de enemigos». "" con uno.
static func difficulty_text(players: int) -> String:
	if players <= 1:
		return ""
	return "%d jugadores: +%d %% de vida enemiga y +%d %% de enemigos" % [players, roundi(LIFE_PER_PLAYER * (players - 1) * 100.0), roundi(COUNT_PER_PLAYER * (players - 1) * 100.0)]


## Un paso del reloj de un jugador caído. `helped`: hay un compañero vivo a su lado.
## Devuelve "revive" (toca levantarlo), "give_up" (se acabó su tiempo) o "".
func tick_down(delta: float, helped: bool) -> String:
	down = true
	down_time += delta
	revive = clampf(revive + (delta if helped else -2.0 * delta), 0.0, REVIVE_TIME)
	if revive >= REVIVE_TIME:
		return "revive"
	return "give_up" if down_time >= DOWN_LIMIT else ""


## Dónde poner la flecha de un compañero que está fuera de `view` (en el borde, hacia él).
static func edge_point(view: Rect2, pos: Vector2, margin := 34.0) -> Vector2:
	var inner := view.grow(-margin)
	return Vector2(clampf(pos.x, inner.position.x, inner.end.x), clampf(pos.y, inner.position.y, inner.end.y))


func stand_up() -> void:
	down = false
	down_time = 0.0
	revive = 0.0


## ¿Le toca la baja hecha en `pos`? Vivo y cerca, o es quien la hizo.
func shares(pos: Vector2, killer: Player) -> bool:
	if not is_instance_valid(player):
		return false
	return player == killer or (player.is_alive() and player.global_position.distance_to(pos) <= SHARE_RANGE)


## Lo que ha recibido, en corto: {items, tokens, patches}.
func loot_summary() -> Dictionary:
	var out := {"items": 0, "tokens": 0, "patches": 0}
	for d in drops:
		match String(d["kind"]):
			"item": out["items"] += 1
			"tokens": out["tokens"] += int(d["amount"])
			"patch": out["patches"] += 1
	return out
