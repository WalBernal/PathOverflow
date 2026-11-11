class_name AutoSync
extends RefCounted
## Sincronizar sin pedirlo (T243): con la sesión abierta, la partida se iguala sola con la
## nube al abrir el juego, al llegar a la lista de personajes y al dejar la app en segundo
## plano. Mientras se juega no se trae nada (ni tirones ni partidas pisadas a media
## sesión): solo se sube al salir. Lo que cambió en los dos lados no se toca: queda como
## conflicto para que lo resuelva el jugador.
##
## Guarda su estado para el indicador («Nube ✓», «Sincronizando…», «Sin conexión»...).
## Se apaga en Cuenta → «Sincronizar sola».
##
## Sobre «solo con wifi»: Godot no sabe si la conexión es wifi o datos sin un plugin
## nativo (el APK se exporta sin Gradle), así que no hay ese ajuste. Una pasada mueve
## unas decenas de KB y solo lo que cambió.

signal changed

const OFF := "off"            # sin cuenta, sin nube o apagada
const IDLE := "idle"          # con cuenta, aún sin pasar
const WORKING := "working"
const OK := "ok"
const OFFLINE := "offline"    # sin red: se reintenta en la siguiente ocasión
const CONFLICT := "conflict"
const ERROR := "error"

var cloud: CloudClient
## El espacio de guardado activo: func() -> String («user://» o «user://espacio_2/»).
var root_of: Callable = func() -> String: return CharacterSaves.slot_root(CharacterSaves.slot())
var ladder_path := Ladder.BOARD_PATH
var base_path := CloudSync.BASE_PATH
var backups_dir := SavePackage.BACKUPS_DIR
## Mientras se juega: no se escribe nada en este dispositivo.
var playing := false
var status := OFF
## El resultado de la última pasada (CloudSync.auto) y cuándo acabó bien la última.
var last: Dictionary = {}
var last_ok := 0
var clock: Callable = func() -> int: return int(Time.get_unix_time_from_system())
var _running := false
var _again := false
var _again_downloads := false


func _init(p_cloud: CloudClient) -> void:
	cloud = p_cloud
	last_ok = int(GameSettings.get_value("cloud", "last_sync", 0)) if can_run() else 0
	status = IDLE if can_run() else OFF
	_was_signed = cloud != null and cloud.signed_in()
	if cloud != null:
		cloud.session_changed.connect(_on_session_changed)


var _was_signed := false


## Al entrar en la cuenta se sincroniza; al salir, se apaga. (La sesión también «cambia»
## cada vez que se renueva: eso no cuenta.)
func _on_session_changed() -> void:
	var signed := cloud.signed_in()
	if signed == _was_signed:
		return
	_was_signed = signed
	if signed:
		run()
	else:
		_set_status(OFF)


static func enabled() -> bool:
	return bool(GameSettings.get_value("cloud", "auto", true))


static func set_enabled(on: bool) -> void:
	GameSettings.set_value("cloud", "auto", on)


## Pruebas y capturas: nada de sincronizar con la cuenta de verdad de este equipo.
static var suspended := false


## ¿Hay con qué sincronizar? (Nube configurada, sesión abierta y sin apagar.)
func can_run() -> bool:
	return not suspended and cloud != null and cloud.configured() and cloud.signed_in() and enabled()


## El motor de una pasada para el espacio activo.
func make_sync() -> CloudSync:
	var s := CloudSync.new(cloud, String(root_of.call()), ladder_path)
	s.base_path = base_path
	s.backups_dir = backups_dir
	return s


## Una pasada. `downloads`: si esta ocasión puede traer cosas (no al salir de una partida
## a medias). Si ya hay una en marcha, se encadena otra al terminar. Devuelve el resultado.
func run(downloads := true) -> Dictionary:
	if not can_run():
		_set_status(OFF)
		return {"ok": false, "error": "off"}
	if _running:
		_again = true
		_again_downloads = _again_downloads or downloads
		return {"ok": false, "error": "busy"}
	_running = true
	_set_status(WORKING)
	var r: Dictionary = await make_sync().auto(downloads and not playing, func() -> bool: return not playing)
	_running = false
	last = r
	_last_try = int(clock.call())
	var offline: bool = not r["ok"] and String(r.get("error", "")) in ["sin_red", "tiempo", "cuota"]
	_fails = _fails + 1 if offline else 0
	if not can_run():
		_set_status(OFF)   # cerró la sesión mientras tanto
	elif r["ok"]:
		last_ok = int(clock.call())
		GameSettings.set_value("cloud", "last_sync", last_ok)
		_set_status(CONFLICT if int(r.get("conflicts", 0)) > 0 else OK)
	elif offline:
		_set_status(OFFLINE)
	else:
		_set_status(ERROR)
	if _again:
		var with_downloads := _again_downloads
		_again = false
		_again_downloads = false
		return await run(with_downloads)
	return r


func _set_status(s: String) -> void:
	status = s
	changed.emit()


# --- Sin conexión (T245) ---
#
# No hay una cola aparte: lo pendiente es, sencillamente, lo que aún es distinto en los
# dos lados, y cada pasada lo vuelve a calcular. Si una pasada se corta, la siguiente
# sigue donde quedó (lo ya subido está igual; lo demás se reintenta). Sin red se
# reintenta sola, cada vez más espaciado, hasta que vuelve.

const RETRY_FIRST := 30
const RETRY_MAX := 300

var _last_try := 0
var _fails := 0


## Segundos de espera tras `fails` intentos seguidos sin red: 30, 60, 120, 240, 300...
static func retry_delay(fails: int) -> int:
	return mini(RETRY_FIRST * int(pow(2.0, float(maxi(fails, 1) - 1))), RETRY_MAX)


## ¿Toca reintentar? (Solo si la última pasada se quedó sin red.)
func retry_due() -> bool:
	return status == OFFLINE and not _running and can_run() and int(clock.call()) - _last_try >= retry_delay(_fails)


## Se llama cada pocos segundos (un temporizador de GameData): reintenta si toca.
func tick() -> void:
	if retry_due():
		run()


## Texto corto del indicador: «Nube ✓», «Sincronizando…», «Sin conexión»...
func label() -> String:
	match status:
		WORKING:
			return "Sincronizando…"
		OK:
			return "Nube ✓" if int(last.get("pending", 0)) == 0 else "Nube: %d por traer" % int(last.get("pending", 0))
		OFFLINE:
			return "Sin conexión"
		CONFLICT:
			var n := int(last.get("conflicts", 0))
			return "Nube: %d conflicto%s" % [n, "" if n == 1 else "s"]
		ERROR:
			return "Nube: error"
		IDLE:
			return "Nube…"
	return ""


## La frase larga (al tocar el indicador): qué pasó y cuándo fue la última vez.
func detail() -> String:
	var when := "Última sincronización: %s." % UiStyle.relative_time(last_ok) if last_ok > 0 else "Todavía no se ha sincronizado en este dispositivo."
	match status:
		OFF:
			return "La sincronización está apagada o no hay cuenta."
		WORKING:
			return "Sincronizando con la nube…"
		OFFLINE:
			return "Sin conexión: lo pendiente se sube en cuanto haya red. " + when
		CONFLICT:
			return "Hay partidas que cambiaron en dos dispositivos: ábrelas en «Partida en la nube» para elegir. " + when
		ERROR:
			return "%s %s" % [String(last.get("message", CloudClient.ERRORS["servidor"])), when]
		OK:
			var parts: PackedStringArray = []
			for pair in [["uploaded", "subida", ""], ["downloaded", "traída", ""], ["deleted", "borrada", " de la nube"]]:
				var n := int(last.get(pair[0], 0))
				if n > 0:
					parts.append("%d %s%s%s" % [n, pair[1], "" if n == 1 else "s", pair[2]])
			if int(last.get("pending", 0)) > 0:
				parts.append("%d por traer cuando vuelvas a la lista de personajes" % int(last.get("pending", 0)))
			return ("Todo al día. " if parts.is_empty() else ", ".join(parts) + ". ") + when
	return when
