class_name RoomCode
extends RefCounted
## El código de una partida por internet (T263): corto y fácil de dictar, una palabra de
## programador y dos cifras («KERNEL-42»). Quien crea la partida lo recibe; quien se une lo
## escribe. Lógica pura.

## Sin palabras que se confundan al oído ni letras dudosas al escribirlas deprisa.
const WORDS := ["KERNEL", "SUDO", "COMMIT", "MERGE", "REBASE", "DEBUG", "PATCH", "CACHE", "STACK", "HEAP", "MUTEX", "DAEMON", "PROXY",
	"TOKEN", "LAMBDA", "PIXEL", "SOCKET", "BUFFER", "CRON", "SHELL", "ROOT", "FORK", "PIPE", "HASH", "NODO", "BUCLE", "PUNTERO", "PARCHE",
	"RAMA", "COLA", "PILA", "TABLA", "CLAVE", "VECTOR", "MATRIZ", "BINARIO", "COMPILA", "DEPURA", "SCRIPT", "QUERY"]
const MAX_LENGTH := 24


## Un código nuevo: PALABRA-NN.
static func generate(rng: RandomNumberGenerator = null) -> String:
	var r := rng
	if r == null:
		r = RandomNumberGenerator.new()
		r.randomize()
	return "%s-%02d" % [WORDS[r.randi_range(0, WORDS.size() - 1)], r.randi_range(10, 99)]


## Lo que escribió el jugador, como lo entiende el repetidor: en mayúsculas, sin espacios
## ni tildes raras, y con el guion entre la palabra y el número aunque no lo pusiera
## («kernel 42», «Kernel42» y «KERNEL-42» son lo mismo).
static func normalize(text: String) -> String:
	var out := ""
	for ch in text.strip_edges().to_upper():
		if (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9"):
			out += ch
		elif ch in [" ", "-", "_", "."] and out != "" and not out.ends_with("-"):
			out += "-"
	out = out.trim_suffix("-")
	if not out.contains("-"):
		# Sin separador: se pone donde acaban las letras y empiezan las cifras.
		for i in range(1, out.length()):
			if out[i] >= "0" and out[i] <= "9" and out[i - 1] >= "A" and out[i - 1] <= "Z":
				out = out.left(i) + "-" + out.substr(i)
				break
	return out.left(MAX_LENGTH)


## ¿Es un código que el repetidor acepta? (De 3 a 24 letras, cifras o guiones.)
static func valid(code: String) -> bool:
	if code.length() < 3 or code.length() > MAX_LENGTH:
		return false
	for ch in code:
		if not ((ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "-"):
			return false
	return true


## La dirección web (para despertarlo o comprobar que está) de un repetidor ws:// o wss://.
static func http_url(relay_url: String) -> String:
	if relay_url.begins_with("wss://"):
		return "https://" + relay_url.trim_prefix("wss://")
	if relay_url.begins_with("ws://"):
		return "http://" + relay_url.trim_prefix("ws://")
	return relay_url
