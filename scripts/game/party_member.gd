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
