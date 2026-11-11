class_name UpdateCheck
extends Node
## Aviso de actualización (T140): en la pantalla de título pregunta, sin bloquear y con
## tiempo límite, si hay una versión más nueva. Lee un latest.json publicado junto a cada
## APK en GitHub Releases ({version, url, notes}; tools/publicar_version.ps1 lo prepara)
## desde application/config/update_url de project.godot. Si hay una nueva, avisa (`found`)
## y la pantalla de título muestra el panel de UpdatePanel.
## T232: en Android el propio juego descarga el APK (APK_PATH) y abre el aviso de
## instalación de Android; el permiso «instalar apps de esta fuente» se pide una sola vez
## desde el juego (el preset lo declara en permissions/custom_permissions: Godot 4.7 no lo
## trae en su lista). En PC se abre la
## página de la última versión en el navegador.
## Se apaga en Pausa → Gráficos y datos → «Buscar actualizaciones».

signal found(info: Dictionary)

const TIMEOUT := 6.0

var _http: HTTPRequest


static func enabled() -> bool:
	return bool(GameSettings.get_value("interface", "check_updates", true))


static func set_enabled(on: bool) -> void:
	GameSettings.set_value("interface", "check_updates", on)


static func url() -> String:
	return String(ProjectSettings.get_setting("application/config/update_url", ""))


## Pregunta (si está encendido y hay dirección). Sin red o con error, no pasa nada.
func check() -> void:
	if not enabled() or url() == "" or _http != null:
		return
	_http = HTTPRequest.new()
	_http.timeout = TIMEOUT
	_http.max_redirects = 8   # releases/latest/download/... redirige al archivo
	add_child(_http)
	_http.request_completed.connect(_on_completed)
	if _http.request(url()) != OK:
		_http.queue_free()
		_http = null


func _on_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_http.queue_free()
	_http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var info := newer(body.get_string_from_utf8(), GameVersion.full())
	if not info.is_empty():
		found.emit(info)


## El latest.json si trae una versión más nueva que `current` (y una dirección de
## descarga https), o vacío.
static func newer(json_text: String, current: String) -> Dictionary:
	var data: Variant = JSON.parse_string(json_text)
	if not (data is Dictionary):
		return {}
	var v := String(data.get("version", ""))
	var link := String(data.get("url", ""))
	if v == "" or not link.begins_with("https://") or compare(v, current) <= 0:
		return {}
	return {"version": v, "url": link, "notes": String(data.get("notes", ""))}


## --- Descarga e instalación (T232) ---

## Dónde se guarda el APK descargado (la carpeta interna del juego, que el FileProvider
## de Godot comparte con el instalador de Android).
const APK_PATH := "user://actualizacion.apk"
const INSTALL_PERMISSION := "android.permission.REQUEST_INSTALL_PACKAGES"
## Un APK de verdad pesa decenas de MB; menos de esto es una página de error.
const MIN_APK_BYTES := 1_000_000


## ¿Este juego puede descargar e instalar la actualización él solo? (Android)
static func installs_itself() -> bool:
	return OS.get_name() == "Android"


## ¿Android ya dejó una vez que el juego instale actualizaciones? Godot no sabe
## preguntarlo sin más (`OS.get_granted_permissions` nunca lo lista, aunque esté dado:
## en la 4.5 y la 4.6 el panel se quedaba en «DAR PERMISO» para siempre), así que se
## recuerda cuando `request_install_permission` dice que sí. Si el jugador lo quita
## después, el instalador de Android lo vuelve a pedir él mismo.
static func has_install_permission() -> bool:
	return bool(GameSettings.get_value("interface", "install_permission", false))


## Pide el permiso: si ya está dado devuelve true (y lo recuerda) sin abrir nada; si no,
## abre el ajuste de Android «Permitir de esta fuente» del juego y devuelve false.
static func request_install_permission() -> bool:
	var granted := OS.request_permission(INSTALL_PERMISSION)
	if granted:
		GameSettings.set_value("interface", "install_permission", true)
	return granted


## Abre el aviso de Android «¿Quieres actualizar esta app?» con el APK descargado.
## `version`: la que se va a instalar, para saber al volver a abrir si entró.
static func open_installer(version := "") -> bool:
	if version != "":
		GameSettings.set_value("interface", "pending_update", version)
	return OS.shell_open(ProjectSettings.globalize_path(APK_PATH)) == OK


## Al abrir el juego: si esta versión es la que se mandó instalar desde aquí, el permiso
## está dado (la próxima vez no hace falta explicarlo). Devuelve si fue así.
static func confirm_installed(current: String) -> bool:
	var pending := String(GameSettings.get_value("interface", "pending_update", ""))
	if pending == "":
		return false
	GameSettings.set_value("interface", "pending_update", "")
	if compare(current, pending) < 0:
		return false   # no llegó a instalarse
	GameSettings.set_value("interface", "install_permission", true)
	return true


## Borra el APK de una actualización ya instalada (ocupa espacio).
static func cleanup() -> void:
	if FileAccess.file_exists(APK_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(APK_PATH))


## ¿Lo descargado parece un APK? (Un zip: empieza por «PK» y pesa lo suficiente.)
static func looks_like_apk(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var ok := f.get_length() >= MIN_APK_BYTES and f.get_buffer(2) == PackedByteArray([0x50, 0x4B])
	f.close()
	return ok


## En PC: la página de la última versión (de «.../releases/latest/download/X.apk» o
## «.../releases/download/v1/X.apk» sale «.../releases/latest»).
static func release_page(download_url: String) -> String:
	var at := download_url.find("/releases/")
	return download_url if at < 0 else download_url.substr(0, at) + "/releases/latest"


## «12,3 de 48,0 MB» para la barra de descarga (sin el total si aún no se sabe).
static func progress_text(done: int, total: int) -> String:
	var mb := func(b: int) -> String: return ("%.1f" % (b / 1_048_576.0)).replace(".", ",")
	if total <= 0:
		return "%s MB" % mb.call(done)
	return "%s de %s MB" % [mb.call(done), mb.call(total)]


## -1, 0 o 1 según `a` sea menor, igual o mayor que `b` («3.10.0» > «3.9.2»).
static func compare(a: String, b: String) -> int:
	var pa := a.split(".")
	var pb := b.split(".")
	for k in maxi(pa.size(), pb.size()):
		var x := int(pa[k]) if k < pa.size() else 0
		var y := int(pb[k]) if k < pb.size() else 0
		if x != y:
			return 1 if x > y else -1
	return 0
