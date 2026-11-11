class_name Emotes
## Los gestos y las señales del juego en red (T252). Un gesto es una frase corta de
## programador que sale en un bocadillo sobre tu cabeza; una señal es una marca en el
## suelo que los demás ven en el mundo y en el minimapa.

## Gestos, en el orden de la rueda (desde arriba, en el sentido del reloj).
const LIST := [
	{"id": "lgtm", "text": "LGTM", "color": "3fb950", "pitch": 1.5},
	{"id": "works", "text": "Funciona en mi máquina", "color": "2dd4bf", "pitch": 1.2},
	{"id": "coffee", "text": "¿Café?", "color": "d9a441", "pitch": 0.9},
	{"id": "blame", "text": "git blame…", "color": "f59e0b", "pitch": 0.75},
	{"id": "ship", "text": "¡Ship it!", "color": "a371f7", "pitch": 1.7},
	{"id": "f", "text": "F", "color": "8b949e", "pitch": 0.6},
	{"id": "404", "text": "404: ni idea", "color": "f85149", "pitch": 0.8},
	{"id": "thanks", "text": "¡Gracias!", "color": "e8c87a", "pitch": 1.35},
]

## Señales en el suelo.
const PINGS := [
	{"id": "here", "text": "Por aquí", "color": "2dd4bf"},
	{"id": "danger", "text": "Cuidado", "color": "f85149"},
	{"id": "loot", "text": "Botín", "color": "e8c87a"},
]

## Cuánto dura a la vista un bocadillo y una señal.
const EMOTE_TIME := 2.8
const PING_TIME := 7.0
## Como mucho estos gestos o señales por jugador cada RATE_WINDOW segundos (lo demás se ignora).
const RATE_LIMIT := 4
const RATE_WINDOW := 5.0


static func emote(index: int) -> Dictionary:
	return LIST[index] if index >= 0 and index < LIST.size() else {}


static func ping(index: int) -> Dictionary:
	return PINGS[index] if index >= 0 and index < PINGS.size() else {}


## ¿Se acepta otro gesto o señal de quien ya mandó los de `times` (segundos)? Apunta este.
static func allow(times: Array, now: float) -> bool:
	while not times.is_empty() and now - float(times[0]) > RATE_WINDOW:
		times.pop_front()
	if times.size() >= RATE_LIMIT:
		return false
	times.append(now)
	return true
