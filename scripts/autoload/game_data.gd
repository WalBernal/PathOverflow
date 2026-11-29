extends Node
## Autoload "GameData": datos estáticos del juego (cargados una sola vez) y el
## personaje con el que se está jugando.

const CLASSES_PATH := "res://data/classes.json"
const PASSIVE_TREE_PATH := "res://data/passive_tree.json"
const ACT_PATHS := ["res://data/act1.json", "res://data/act2.json", "res://data/act3.json", "res://data/act4.json"]
const CUTSCENES_PATH := "res://data/cutscenes.json"
const TITLE_SCENE := "res://scenes/menu/title_screen.tscn"
const MAIN_MENU_SCENE := "res://scenes/menu/main_menu.tscn"
const CREATION_SCENE := "res://scenes/menu/character_creation.tscn"
const WORLD_SCENE := "res://scenes/game/world.tscn"
const PROLOGUE_SCENE := "res://scenes/prologue/prologue.tscn"

var classes: Array = []
var passive_tree: PassiveTree
var items: ItemDatabase
## Actos en orden (data/actN.json). `act` es el primero (donde empieza todo).
var acts: Array = []
var act: Dictionary = {}
## Zonas de todos los actos por id; cada una sabe su acto en "act".
var zones: Dictionary = {}
## Escenas (data/cutscenes.json) por id.
var cutscenes: Dictionary = {}
## Música (data/music.json): pistas y pista de cada zona.
var music: Dictionary = {}
## Personaje elegido en la pantalla de inicio (null = ninguno todavía).
var current_character: CharacterData
## Personaje a medio crear (nombre y apariencia del creador) mientras dura el
## prólogo: la clase se elige allí. {name, appearance, skip_prologue}
var pending_creation: Dictionary = {}


func _ready() -> void:
	GraphicsQuality.apply_fps()   # límite de FPS (T144)
	Gamepad.setup()
	Controls.setup()   # lo que el jugador reasignó en Pausa → Controles
	var data = DataLoader.load_json(CLASSES_PATH)
	if data is Dictionary:
		classes = data.get("classes", [])
		AscendancyTree.expand_classes(classes)   # árboles de 20 nodos (ascendancy_trees.json)
	passive_tree = PassiveTree.load_from_json(PASSIVE_TREE_PATH)
	items = ItemDatabase.load_from_dir()
	var migrated := CharacterSaves.migrate_from_old_project_names()
	if migrated > 0:
		print("Guardados copiados desde el nombre antiguo del proyecto: %d archivos" % migrated)
	for path in ACT_PATHS:
		var act_data = DataLoader.load_json(path)
		if not act_data is Dictionary:
			continue
		acts.append(act_data)
		for z in act_data.get("zones", []):
			z["act"] = act_data["id"]
			Zone.scale_def(z)   # zonas agrandadas ("scale" en el act*.json)
			zones[z["id"]] = z
	act = acts[0] if not acts.is_empty() else {}
	_dev_net.call_deferred()
	var cutscene_data = DataLoader.load_json(CUTSCENES_PATH)
	if cutscene_data is Dictionary:
		cutscenes = cutscene_data.get("cutscenes", {})
		for id in cutscenes:   # la escena sabe su id (el de sus voces grabadas, VoiceLines)
			if cutscenes[id] is Dictionary:
				cutscenes[id]["id"] = id
	var music_data = DataLoader.load_json("res://data/music.json")
	if music_data is Dictionary:
		music = music_data


## Acto al que pertenece una zona ({} si no existe).
func act_of_zone(zone_id: String) -> Dictionary:
	var act_id: String = zones.get(zone_id, {}).get("act", "")
	for a in acts:
		if a["id"] == act_id:
			return a
	return {}


## Pueblo (punto de reaparición) del acto de esa zona.
## ¿La zona es el campamento de algún acto? (Sin enemigos: T250 enseña ahí a los compañeros.)
func is_town(zone_id: String) -> bool:
	for a in acts:
		if String(a.get("town", "")) == zone_id:
			return true
	return false


func town_for_zone(zone_id: String) -> String:
	return act_of_zone(zone_id).get("town", act.get("town", "campamento"))


func get_class_def(class_id: StringName) -> Dictionary:
	for c in classes:
		if StringName(c["id"]) == class_id:
			return c
	return {}


## Personaje nuevo con su arma inicial. Si `persistent`, recibe id y se guarda.
func create_character(char_name: String, class_id: StringName, appearance: Dictionary, persistent := true) -> CharacterData:
	var class_def := get_class_def(class_id)
	var c := CharacterData.new(class_def, passive_tree)
	c.character_name = char_name.strip_edges()
	c.appearance = CharacterAppearance.sanitize(appearance)
	var weapon_id: String = class_def.get("starter_weapon", "")
	if items.bases.has(weapon_id):
		c.inventory.set_equipped("weapon", ItemGenerator.new(items).generate(1, Rarity.Item.NORMAL, weapon_id))
	give_starter_skills(c)
	c.flags[CharacterData.STARTER_KIT_FLAG] = true
	var starters := Flask.starter_set(items)
	for i in mini(starters.size(), Inventory.FLASK_SLOTS):
		c.inventory.flasks[i] = starters[i]
	# Los personajes nuevos empiezan en la zona tutorial.
	c.flags["zone"] = act.get("start_zone", "tutorial")
	if persistent:
		c.id = CharacterSaves.new_id()
		c.created_at = int(Time.get_unix_time_from_system())
		save_character(c)
	return c


func load_character(id: String) -> CharacterData:
	var data := CharacterSaves.read(id)
	if data.is_empty():
		return null
	var class_def := get_class_def(StringName(data["class_id"]))
	if class_def.is_empty():
		push_error("Clase desconocida en el guardado: %s" % data["class_id"])
		return null
	var c := CharacterData.from_dict(data, class_def, passive_tree, items)
	# Migración v1 -> v2: los guardados de antes de las habilidades no tienen placas.
	if int(data.get("save_version", 1)) < 2:
		give_starter_skills(c)
	# Kits de 3 habilidades: a los personajes de antes se les regala la que les falte.
	if not c.flags.has(CharacterData.STARTER_KIT_FLAG):
		c.give_missing_starter_skills(items)
	return c


## Personaje temporal nivel 15 pre-armado para «Reto de Aula» (Bloque 3):
## entra directo al campamento con sus 5 habilidades clave (incluida la de nv. 12),
## equipo raro de nivel 15, RAM útiles y 15 puntos de pasiva para probar cualquier clase en clase.
func create_classroom_character(class_id: StringName) -> CharacterData:
	var class_def := get_class_def(class_id)
	if class_def.is_empty():
		class_def = classes[0]
	var c := create_character("Aula · %s" % String(class_def.get("name", "Egresado")).get_slice(" ", 0),
		StringName(class_def["id"]), CharacterAppearance.default(), false)
	c.set_level(15)
	var gen := ItemGenerator.new(items)
	var weapon_id: String = class_def.get("starter_weapon", "")
	if items.bases.has(weapon_id):
		c.inventory.set_equipped("weapon", gen.generate(15, Rarity.Item.RARE, weapon_id))
	var armor_by_class := {
		"guerrero": "cota_de_placas", "duelista": "chaleco_de_cuero", "exploradora": "chaleco_de_cuero",
		"hacker": "sudadera_con_capucha", "hechicero": "tunica_de_seda", "templario": "cota_de_placas",
		"full_stack": "sudadera_con_capucha",
	}
	var body_id := String(armor_by_class.get(String(class_def["id"]), "sudadera_con_capucha"))
	if items.bases.has(body_id):
		c.inventory.set_equipped("body", gen.generate(15, Rarity.Item.RARE, body_id))
	# Desbloqueos de nivel hasta 15 (incluye movimiento nv. 8 y habilidad firma nv. 12).
	var slot_i := 3
	for u in class_def.get("unlocks", []):
		if int(u.get("level", 99)) <= 15 and u.has("skill") and slot_i < Inventory.HOTBAR_SIZE:
			var sid := String(u["skill"])
			if items.skills.skills.has(sid):
				var sdef: Dictionary = items.skills.skills[sid]
				var g: String = RamModule.GENERATION_BY_ATTRIBUTE.get(sdef.get("attribute", "str"), "DDR3")
				c.inventory.set_board(slot_i, Motherboard.new(sdef, 10, [g, g, g]))
				slot_i += 1
	# Subir las placas iniciales a nivel 10 e instalar una RAM útil en la placa principal.
	for i in Inventory.HOTBAR_SIZE:
		var b: Motherboard = c.inventory.boards[i]
		if b != null:
			b.level = 10
	var main_board: Motherboard = c.inventory.boards[0]
	if main_board != null and not main_board.slots.is_empty():
		var gen0 := String(main_board.slots[0])
		for rid in items.skills.rams:
			var rdef: Dictionary = items.skills.rams[rid]
			if String(rdef.get("generation", "")) == gen0 and int(rdef.get("min_level", 1)) <= 12:
				var mod := RamModule.new(rdef)
				if mod.supports(main_board.skill_def):
					main_board.rams[0] = mod
					break
	c.flags["zone"] = act.get("town", "campamento")
	c.flags["tutorial_done"] = true
	c.flags["classroom_trial"] = true
	c.recalculate()
	return c


## Placas base iniciales de la clase (3 ranuras de la generación de su atributo).
func give_starter_skills(c: CharacterData) -> void:
	var generator := ItemGenerator.new(items)
	var skill_ids: Array = c.class_def.get("starter_skills", [])
	for i in mini(skill_ids.size(), Inventory.HOTBAR_SIZE):
		if items.skills.skills.has(skill_ids[i]) and c.inventory.boards[i] == null:
			var def: Dictionary = items.skills.skills[skill_ids[i]]
			var gen: String = RamModule.GENERATION_BY_ATTRIBUTE.get(def.get("attribute", "str"), "DDR3")
			c.inventory.set_board(i, Motherboard.new(def, 1, [gen, gen, gen]))


var _cloud: CloudClient


## El cliente de la nube (T238), uno para todo el juego, con la sesión guardada en este
## dispositivo ya cargada. No toca la red hasta que se le pide algo.
func cloud() -> CloudClient:
	if _cloud == null:
		_cloud = CloudClient.new(self)
		_cloud.load_session()
	return _cloud


var _net: NetSession


## La sesión de juego en red (T249), una para todo el juego: crear partida, unirse y
## quién está. Cuelga de aquí con nombre fijo para que anfitrión e invitado coincidan.
func net() -> NetSession:
	if _net == null:
		_net = NetSession.new()
		_net.name = "NetSession"
		_net.process_mode = Node.PROCESS_MODE_ALWAYS
		# T272: para volver a entrar por internet tras un corte hace falta presentarse otra vez.
		_net.token_provider = func() -> String:
			var c := cloud()
			return await c.fresh_token() if c != null else ""
		add_child(_net)
	return _net


## Quién soy para los demás: el personaje con el que estoy (o, sin él, uno genérico).
func net_identity() -> Dictionary:
	var c := current_character
	if c == null:
		return {"name": "Egresado", "class_id": "", "level": 1, "zone": ""}
	return {"name": c.character_name, "class_id": String(c.class_def.get("id", "")), "level": c.level, "zone": String(c.flags.get("zone", ""))}


## Solo para tools/dos_ventanas.ps1: `-- red=anfitrion` abre una partida al arrancar y
## `-- red=invitado` se une a la primera que encuentre en este equipo. El estado de la
## sesión se ve en el título de la ventana (la pantalla «Jugar con alguien» es T251).
func _dev_net() -> void:
	var mode := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("red="):
			mode = arg.trim_prefix("red=")
	if mode == "":
		return
	AutoSync.suspended = true   # dos juegos en el mismo equipo comparten guardados: nada de nube
	var session := net()
	session.me = {"name": "Anfitrión" if mode == "anfitrion" else "Invitado", "class_id": "", "level": 1, "zone": "campamento"}
	var retitle := func() -> void:
		var who: PackedStringArray = []
		for p in session.players():
			who.append(String(p["name"]) + (" (yo)" if p["me"] else ""))
		var line := "Path Overflow · %s · %s" % [mode, ", ".join(who) if not who.is_empty() else "sin sesión"]
		DisplayServer.window_set_title(line)
		print(line)
	session.roster_changed.connect(retitle)
	session.failed.connect(func(_reason: String, detail: String) -> void: DisplayServer.window_set_title("Path Overflow · %s · %s" % [mode, detail]))
	session.ended.connect(func(reason: String) -> void: DisplayServer.window_set_title("Path Overflow · %s · %s" % [mode, NetSession.MESSAGES.get(reason, reason)]))
	# `repetidor=ws://…` y `sala=CODIGO`: la partida va por el repetidor de internet (T262).
	var relay_url := ""
	var room := "PRUEBA"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("repetidor="):
			relay_url = arg.trim_prefix("repetidor=")
		elif arg.begins_with("sala="):
			room = arg.trim_prefix("sala=")
	if mode == "anfitrion":
		var problem := session.host_relay(relay_url, room) if relay_url != "" else session.host()
		if problem != "":
			DisplayServer.window_set_title("Path Overflow · anfitrion · " + problem)
	elif relay_url != "":
		session.join_relay(relay_url, room)
	else:
		session.join("127.0.0.1")
	retitle.call()


var _friends: Friends
## Qué estoy haciendo, para mis amigos: func() -> String. Lo pone el mundo al cargar; sin
## él (en la lista de personajes) se dice eso.
var activity_source := Callable()


## Los amigos de la cuenta (T264), uno para todo el juego: un latido cada medio minuto
## apunta qué estoy haciendo y trae lo de ellos. Sin cuenta no hace nada.
func friends() -> Friends:
	if _friends == null:
		_friends = Friends.new(cloud(), GameVersion.full())
		_friends.status = func() -> Dictionary:
			var session := net()
			return {"name": String(net_identity()["name"]), "text": String(activity_source.call()) if activity_source.is_valid() else Friends.activity(""),
				"room": session.room_code if session.active() else ""}
		var timer := Timer.new()
		timer.wait_time = Friends.BEAT
		timer.autostart = true
		timer.process_mode = Node.PROCESS_MODE_ALWAYS
		timer.timeout.connect(_friends.tick)
		add_child(timer)
		_friends.tick()
	return _friends


var _auto_sync: AutoSync


## La sincronización automática (T243), una para todo el juego.
func auto_sync() -> AutoSync:
	if _auto_sync == null:
		_auto_sync = AutoSync.new(cloud())
		# T245: si se quedó sin red, lo reintenta sola (cada vez más espaciado) hasta que vuelve.
		var timer := Timer.new()
		timer.wait_time = 10.0
		timer.autostart = true
		timer.process_mode = Node.PROCESS_MODE_ALWAYS
		timer.timeout.connect(_auto_sync.tick)
		add_child(timer)
	return _auto_sync


## Guarda el personaje (no hace nada con personajes temporales sin id).
func save_character(c: CharacterData) -> Error:
	if c == null or c.id == "":
		return OK
	c.last_played = int(Time.get_unix_time_from_system())
	c.sync = SaveMeta.next(c.sync)   # T237: cada guardado sube la revisión
	var err := CharacterSaves.write(c.to_dict())
	if err != OK:
		push_error("No se pudo guardar a %s: %s" % [c.character_name, error_string(err)])
	return err

## F11 o Alt+Enter: pantalla completa / ventana (en cualquier pantalla).
func _input(event: InputEvent) -> void:
	Gamepad.note_event(event)
	Touch.note_event(event)
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if key.keycode == KEY_F11 or (key.keycode == KEY_ENTER and key.alt_pressed):
		var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		get_viewport().set_input_as_handled()


## Al cerrar, se apaga el ayudante de la voz del narrador.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		NarratorVoice.shutdown()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


## Botón o gesto Atrás de Android (T141; en project.godot, quit_on_go_back=false):
## en el título y el menú pregunta antes de salir (`ask_quit` de la pantalla); en lo
## demás es Esc (cierra la ventana de arriba o abre la pausa).
func go_back() -> void:
	if UiModal.is_open():
		UiModal.current.cancel()   # T233: Atrás con un aviso abierto = la opción segura
		return
	var scene := get_tree().current_scene
	if scene and scene.has_method("ask_quit"):
		if UiWindow.close_top(get_tree()):
			return   # Opciones abierta en el título: Atrás la cierra
		scene.call("ask_quit")
		return
	for pressed in [true, false]:
		var esc := InputEventAction.new()
		esc.action = &"ui_cancel"
		esc.pressed = pressed
		Input.parse_input_event(esc)


## Aviso «¿Salir del juego?» para el botón Atrás en el título y el menú principal
## (T233: con el estilo del juego, UiModal).
static func quit_dialog(parent: Node) -> UiModal:
	return UiModal.open(parent, {"title": "Salir", "text": "¿Salir del juego?",
		"note": "Lo guardado se queda guardado.", "ok": "Salir", "cancel": "Seguir jugando"},
		func() -> void: parent.get_tree().quit())
