class_name GameSettings
## Opciones del jugador en user://settings.cfg (el mismo archivo que usa
## MusicPlayer para el silencio). Se lee y se escribe al momento: son pocas.

const PATH := "user://settings.cfg"

## Valores por defecto en el celular (T106) mientras el jugador no elija otro:
## calidad media (las luces, además, con el tope de GraphicsQuality.MOBILE_LIGHTS)
## e interfaz al 140 % para que se lea y se toque bien en una pantalla chica.
const MOBILE_DEFAULTS := {
	"graphics/quality": 1,
	"interface/scale": 1.4,
	"interface/show_fps": false,   # la línea de FPS y depuración (T144)
	"graphics/adaptive": true,     # calidad que se adapta sola (T281)
	"controls/auto_pickup": 1,     # recoger solo lo mágico o mejor, y lo que no es equipo (T291)
}

## Para las pruebas y las capturas: hacer como si fuera un celular.
static var force_mobile := false


## Celular o tableta (export de Android o iOS). Una laptop con pantalla táctil no cuenta:
## tiene su tarjeta gráfica y su teclado, y no debe bajar la calidad por defecto.
static func is_mobile() -> bool:
	return force_mobile or OS.has_feature("mobile")


## El archivo, ya leído (T278). Antes cada `get_value` lo abría y lo analizaba del disco, y
## hay funciones que preguntan una opción decenas de veces por fotograma (Touch.shown()).
static var _cfg: ConfigFile


static func _loaded() -> ConfigFile:
	if _cfg == null:
		_cfg = ConfigFile.new()
		_cfg.load(PATH)   # si no existe, queda vacío: valen los valores por defecto
	return _cfg


## Olvida lo leído: la próxima consulta vuelve al disco (si otro escribió el archivo).
static func forget() -> void:
	_cfg = null


static func get_value(section: String, key: String, default: Variant) -> Variant:
	if is_mobile():
		default = MOBILE_DEFAULTS.get(section + "/" + key, default)
	return _loaded().get_value(section, key, default)


static func set_value(section: String, key: String, value: Variant) -> void:
	var cfg := ConfigFile.new()
	cfg.load(PATH)  # del disco (MusicPlayer escribe el mismo archivo); si no existe, se crea
	cfg.set_value(section, key, value)
	cfg.save(PATH)
	_cfg = cfg