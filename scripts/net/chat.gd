class_name Chat
## Hablar con el grupo (T271). Dos formas:
##
## - **Frases rápidas**: ocho frases hechas que se eligen en la rueda (como los gestos) y
##   salen en un bocadillo sobre quien la dice, con la voz de su personaje si la frase
##   tiene toma grabada (audio/voces/frase_<id>_<m|f>.ogg). No hace falta teclado.
## - **Chat de texto** (PC, opcional): Enter, escribir, Enter. Lo que llega pasa por un
##   filtro de palabrotas y se puede apagar del todo (Pausa → Diálogos).
##
## A cualquier jugador se le puede **silenciar** («Jugar con alguien»): dejan de verse sus
## gestos, sus señales, sus frases y su chat. Se recuerda por nombre entre partidas.

## Frases rápidas, en el orden de la rueda (desde arriba, en el sentido del reloj).
const PHRASES := [
	{"id": "voy", "text": "¡Voy!", "color": "3fb950"},
	{"id": "espera", "text": "¡Espera!", "color": "f59e0b"},
	{"id": "refrescos", "text": "Necesito refrescos.", "color": "58a6ff"},
	{"id": "commit", "text": "¡Buen commit!", "color": "e8c87a"},
	{"id": "ayuda", "text": "¡Necesito un hotfix!", "color": "f85149"},
	{"id": "rollback", "text": "¡Rollback, atrás!", "color": "ff7b72"},
	{"id": "listo", "text": "Listo para el deploy.", "color": "2dd4bf"},
	{"id": "perdon", "text": "Culpa mía, lo arreglo.", "color": "a371f7"},
]
## Cuánto dura a la vista el bocadillo de una frase o de un mensaje.
const SAY_TIME := 3.4
const MAX_TEXT := 120
## Lo que cabe en el bocadillo de un mensaje escrito (el registro lo enseña entero).
const BUBBLE_TEXT := 48
## Como mucho estos mensajes de texto por jugador cada CHAT_WINDOW segundos.
const CHAT_LIMIT := 5
const CHAT_WINDOW := 10.0
const CHAT_COLOR := "c9d1d9"

## Palabras que se tapan (comparadas sin acentos, sin mayúsculas y deshaciendo lo más
## típico de escribirlas con números). Corta a propósito: es un chat entre conocidos.
const BLOCKED := ["puta", "puto", "putos", "putas", "pendejo", "pendeja", "pendejos", "verga", "chinga", "chingada", "chingar", "culero", "culera",
	"mierda", "cabron", "cabrona", "joto", "marica", "maricon", "zorra", "pinche", "mamon", "idiota", "imbecil", "estupido", "estupida",
	"fuck", "fucking", "shit", "bitch", "asshole", "nigger", "nigga", "faggot", "retard", "cunt", "whore", "slut"]

static var _player: AudioStreamPlayer
static var _muted_loaded := false
static var _muted := {}


static func phrase(index: int) -> Dictionary:
	return PHRASES[index] if index >= 0 and index < PHRASES.size() else {}


## El audio de la frase `index` con la voz `voice` (0 masculina, 1 femenina).
static func voice_id(index: int, voice: int) -> String:
	var p := phrase(index)
	return "" if p.is_empty() else "frase_%s_%s" % [p["id"], "f" if voice == 1 else "m"]


## ¿Está encendido el chat de texto? (Las frases rápidas no dependen de esto.)
static func enabled() -> bool:
	return bool(GameSettings.get_value("social", "chat", true))


static func set_enabled(on: bool) -> void:
	GameSettings.set_value("social", "chat", on)


# --- Silenciar ---

static func _load_muted() -> void:
	if _muted_loaded:
		return
	_muted_loaded = true
	var saved: Variant = GameSettings.get_value("social", "muted", [])
	if saved is Array:
		for n in saved:
			_muted[String(n)] = true


static func _key(player_name: String) -> String:
	return player_name.strip_edges().to_lower()


static func is_muted(player_name: String) -> bool:
	_load_muted()
	return _key(player_name) != "" and _muted.has(_key(player_name))


## Silencia o deja de silenciar. Devuelve cómo queda.
static func set_muted(player_name: String, on: bool, save := true) -> bool:
	_load_muted()
	var k := _key(player_name)
	if k == "":
		return false
	if on:
		_muted[k] = true
		while _muted.size() > 100:
			_muted.erase(_muted.keys()[0])
	else:
		_muted.erase(k)
	if save:
		GameSettings.set_value("social", "muted", _muted.keys())
	return on


# --- Texto ---

## ¿Se acepta otro mensaje de quien ya mandó los de `times` (segundos)? Apunta este.
static func allow(times: Array, now: float) -> bool:
	while not times.is_empty() and now - float(times[0]) > CHAT_WINDOW:
		times.pop_front()
	if times.size() >= CHAT_LIMIT:
		return false
	times.append(now)
	return true


## Un mensaje listo para enseñar: una línea, sin caracteres raros, recortado y con las
## palabrotas tapadas. "" si no queda nada que decir.
static func clean(raw: String) -> String:
	var out := ""
	for ch in raw.left(MAX_TEXT * 4):
		var code := ch.unicode_at(0)
		if code == 9 or code == 10 or code == 13:
			out += " "
		elif code >= 32 and code != 127 and not (code >= 0x200B and code <= 0x200F) and not (code >= 0x202A and code <= 0x202E) and code != 0xFEFF:
			out += ch
	var words := out.split(" ", false)
	var kept: Array[String] = []
	for w in words:
		kept.append(mask(w))
	return " ".join(kept).left(MAX_TEXT).strip_edges()


## La palabra, o asteriscos si es de las tapadas (conserva los signos de alrededor).
static func mask(word: String) -> String:
	var core := normalize(word)
	if core == "":
		return word
	for bad in BLOCKED:
		if core == bad or (bad.length() >= 5 and core.begins_with(bad) and core.length() <= bad.length() + 2):
			return "*".repeat(mini(word.length(), 8))
	return word


## La palabra como se compara: minúsculas, sin acentos, sin signos, con los números más
## usados como letras y sin letras repetidas («puuuta», «p.u.t.a», «m1erd4»).
static func normalize(word: String) -> String:
	const SWAP := {"á": "a", "é": "e", "í": "i", "ó": "o", "ú": "u", "ü": "u", "ñ": "n", "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s", "!": "i"}
	var out := ""
	const EDGES := "¡!¿?.,;:\"'()[]{}*-_~…"
	for ch in word.to_lower().lstrip(EDGES).rstrip(EDGES):
		var c: String = SWAP.get(ch, ch)
		var code := c.unicode_at(0)
		if code < 97 or code > 122:
			continue
		if out.is_empty() or out[out.length() - 1] != c:
			out += c
	return out


## «Lain: voy para allá», como sale en el registro.
static func line(player_name: String, text: String) -> String:
	return "%s: %s" % [player_name, text]


## Lo que cabe en el bocadillo.
static func bubble(text: String) -> String:
	return text if text.length() <= BUBBLE_TEXT else text.left(BUBBLE_TEXT - 1) + "…"


## Dice la frase `index` con la voz `voice`. Devuelve si había toma y sonó.
static func play_voice(index: int, voice: int) -> bool:
	var id := voice_id(index, voice)
	var volume := Sfx.sfx_volume() * DialogueBox.voice_volume()
	if not VoiceLines.has_line(id) or not VoiceLines.enabled() or volume <= 0.001:
		return false
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return false
	if _player == null or not is_instance_valid(_player):
		_player = AudioStreamPlayer.new()
		_player.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child(_player)
	_player.stream = load(VoiceLines.path_for(id))
	_player.volume_db = linear_to_db(volume)
	_player.play()
	return true
