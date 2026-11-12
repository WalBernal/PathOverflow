class_name AccountPanel
extends UiWindow
## Ventana «Cuenta» (T239): entrar o crear cuenta con correo y contraseña (CloudClient)
## y, ya dentro, ver con qué cuenta estás, poner nombre a este dispositivo y cerrar
## sesión. Jugar sin cuenta sigue igual: nada obliga a entrar.
## Pensada para el dedo: casillas y botones grandes, teclado de correo en el celular,
## ver u ocultar la contraseña, y la ventana se aparta del teclado (UiWindow).

const FIELD_H := 52.0
const WIDTH := 460.0

var cloud: CloudClient
## Abre «Partida en la nube» (T240); si no se da, el botón no sale.
var open_sync := Callable()
## Abre «Copias» (T244); si no se da, el botón no sale.
var open_backups := Callable()
## La sincronización automática (T243); sin ella no salen su estado ni sus botones.
var auto: AutoSync
var _sync_line: Label
var _create := false
var _busy := false
var _box: VBoxContainer
var _email: LineEdit
var _password: LineEdit
var _status: Label
var _submit_button: Button
var _device: LineEdit


func _init(p_cloud: CloudClient = null, p_open_sync := Callable(), p_auto: AutoSync = null, p_open_backups := Callable()) -> void:
	super()
	cloud = p_cloud
	open_sync = p_open_sync
	auto = p_auto
	open_backups = p_open_backups
	title = "Cuenta"
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	_box.custom_minimum_size.x = WIDTH
	set_content(_box)
	close_requested.connect(queue_free)
	refresh()


## Texto de la tarjeta del menú: «Cuenta · Entrar» o «ana@ejemplo.com · en la nube ✓»
## (el correo, recortado si es largo).
## Con la sincronización automática (T243), lo segundo es su estado: «Nube ✓»,
## «Sincronizando…», «Sin conexión», «Nube: 1 conflicto».
static func account_label(p_cloud: CloudClient, auto: AutoSync = null) -> String:
	if not p_cloud.signed_in():
		return "Cuenta · Entrar"
	var mail := p_cloud.email()
	if mail.length() > 20:
		mail = mail.left(18) + "…"
	var state := auto.label() if auto != null else ""
	return "%s · %s" % [mail, state if state != "" else "en la nube ✓"]


## Reconstruye la ventana según haya sesión o no.
func refresh() -> void:
	for ch in _box.get_children():
		_box.remove_child(ch)
		ch.queue_free()
	_email = null
	_password = null
	_device = null
	_submit_button = null
	_sync_line = null
	if cloud == null or not cloud.configured():
		subtitle = "Sin nube en esta versión"
		_box.add_child(_note(CloudClient.ERRORS["config"]))
	elif cloud.signed_in():
		_build_signed_in()
	else:
		_build_form()
	_status = UiStyle.label("", 15, UiStyle.DANGER)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = WIDTH
	_status.visible = false
	_box.add_child(_status)


func _build_form() -> void:
	subtitle = "Tu partida, en el PC y en el celular"
	# Entrar | Crear cuenta.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_box.add_child(tabs)
	for pair in [["Entrar", false], ["Crear cuenta", true]]:
		var is_create: bool = pair[1]
		var tab := UiStyle.button(pair[0], func() -> void: set_create(is_create), 0)
		tab.custom_minimum_size.y = 46
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.button_pressed = is_create == _create
		tab.add_theme_font_size_override("font_size", 17)
		tabs.add_child(tab)
	_email = _field("tu@correo.com", cloud.email())
	_email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	_box.add_child(_labeled("Correo", _email))
	_password = _field("Contraseña", "")
	_password.secret = true
	_password.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_password.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_password)
	var show := UiStyle.button("Ver", func() -> void: pass, 76)
	show.custom_minimum_size.y = FIELD_H
	show.toggle_mode = true
	show.focus_mode = Control.FOCUS_NONE
	show.toggled.connect(func(on: bool) -> void:
		_password.secret = not on
		show.text = "Ocultar" if on else "Ver")
	row.add_child(show)
	_box.add_child(_labeled("Contraseña" + (" (mínimo %d caracteres)" % CloudClient.PASSWORD_MIN if _create else ""), row))
	_submit_button = UiStyle.button("CREAR CUENTA" if _create else "ENTRAR", submit, 0)
	_submit_button.custom_minimum_size.y = 56
	_submit_button.add_theme_font_size_override("font_size", 20)
	TouchPointer.gold(_submit_button)
	_box.add_child(_submit_button)
	_email.text_submitted.connect(func(_t: String) -> void: _password.grab_focus())
	_password.text_submitted.connect(func(_t: String) -> void: submit())
	if not _create:
		var forgot := Button.new()
		forgot.text = "Olvidé mi contraseña"
		forgot.flat = true
		forgot.custom_minimum_size.y = 40
		forgot.add_theme_color_override("font_color", UiStyle.ACCENT)
		forgot.pressed.connect(recover)
		_box.add_child(forgot)
	_box.add_child(_note("Jugar sin cuenta sigue igual. La cuenta solo sirve para guardar tu partida en la nube y seguirla en otro dispositivo."))
	var privacy := Button.new()
	privacy.text = "Qué se guarda y cómo borrarlo"
	privacy.flat = true
	privacy.custom_minimum_size.y = 40
	privacy.add_theme_color_override("font_color", UiStyle.ACCENT)
	privacy.pressed.connect(open_privacy)
	_box.add_child(privacy)


func _build_signed_in() -> void:
	subtitle = "En la nube ✓"
	_box.add_child(UiStyle.label("Conectado como", 14, UiStyle.MUTED))
	_box.add_child(UiStyle.label(cloud.email(), 22, UiStyle.ACCENT))
	if open_sync.is_valid():
		var sync_button := UiStyle.button("PARTIDA EN LA NUBE", func() -> void: open_sync.call(), 0)
		sync_button.custom_minimum_size.y = 56
		sync_button.add_theme_font_size_override("font_size", 19)
		TouchPointer.gold(sync_button)
		_box.add_child(sync_button)
		_box.add_child(_note("Guarda tu partida en la nube o tráela a este dispositivo. Nada se pisa sin preguntar."))
	if auto != null:
		# Sincronización automática (T243): su estado, apagarla o encenderla y pasarla ahora.
		_sync_line = _note(auto.detail())
		_box.add_child(_sync_line)
		var sync_row := HBoxContainer.new()
		sync_row.add_theme_constant_override("separation", 8)
		_box.add_child(sync_row)
		var toggle := UiStyle.button("", func() -> void: pass, 0)
		toggle.custom_minimum_size.y = 46
		toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var paint := func() -> void: toggle.text = "Sincronizar sola: " + ("sí" if AutoSync.enabled() else "no")
		toggle.pressed.connect(func() -> void:
			AutoSync.set_enabled(not AutoSync.enabled())
			paint.call()
			auto.run())   # (encendida, sincroniza ya; apagada, deja el estado en «apagada»)
		paint.call()
		sync_row.add_child(toggle)
		var now := UiStyle.button("Sincronizar ahora", func() -> void: auto.run(), 0)
		now.custom_minimum_size.y = 46
		now.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sync_row.add_child(now)
		if not auto.changed.is_connected(_on_auto_changed):
			auto.changed.connect(_on_auto_changed)
	_device = _field("Nombre de este dispositivo", SaveMeta.device_name())
	_device.max_length = 24
	_device.text_submitted.connect(func(_t: String) -> void: save_device_name())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_device.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_device)
	var save := UiStyle.button("Guardar", save_device_name, 100)
	save.custom_minimum_size.y = FIELD_H
	row.add_child(save)
	_box.add_child(_labeled("Este dispositivo (así saldrá junto a cada partida)", row))
	_box.add_child(_note("En un dispositivo se entra una sola vez: la sesión se queda guardada aquí, cifrada. La contraseña no se guarda."))
	var out := UiStyle.button("Cerrar sesión", sign_out, 0)
	out.custom_minimum_size.y = 48
	_box.add_child(out)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	_box.add_child(row2)
	if open_backups.is_valid():
		var copies := UiStyle.button("Copias", func() -> void: open_backups.call(), 0)
		copies.custom_minimum_size.y = 44
		copies.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(copies)
	var privacy := UiStyle.button("Qué se guarda", open_privacy, 0)
	privacy.custom_minimum_size.y = 44
	privacy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(privacy)
	var erase := UiStyle.button("Borrar mi cuenta…", ask_delete_account, 0)
	erase.custom_minimum_size.y = 44
	erase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	erase.add_theme_color_override("font_color", UiStyle.DANGER)
	row2.add_child(erase)


func _on_auto_changed() -> void:
	if is_instance_valid(_sync_line):
		_sync_line.text = auto.detail()


func _field(placeholder: String, text: String) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = text
	e.custom_minimum_size.y = FIELD_H
	e.add_theme_font_size_override("font_size", 18)
	e.select_all_on_focus = false
	return e


func _labeled(text: String, control: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.add_child(UiStyle.label(text, 14, UiStyle.MUTED))
	v.add_child(control)
	return v


func _note(text: String) -> Label:
	var l := UiStyle.label(text, 13, UiStyle.MUTED)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = WIDTH
	return l


func set_create(on: bool) -> void:
	if _busy or on == _create:
		refresh()   # (deja pulsada la pestaña que toca)
		return
	var mail := _email.text if _email else ""
	_create = on
	refresh()
	_email.text = mail


func status_text() -> String:
	return _status.text if _status and _status.visible else ""


func _say(text: String, good := false) -> void:
	if _status == null:
		return
	_status.text = text
	_status.visible = text != ""
	_status.add_theme_color_override("font_color", UiStyle.OK if good else UiStyle.DANGER)


func _set_busy(on: bool, text := "") -> void:
	_busy = on
	if _submit_button:
		_submit_button.disabled = on
		_submit_button.text = text if on else ("CREAR CUENTA" if _create else "ENTRAR")


## Entra o crea la cuenta con lo escrito.
func submit() -> void:
	if _busy or _email == null:
		return
	var mail := _email.text.strip_edges()
	var password := _password.text
	if _create:
		var problem := CloudClient.check_credentials(mail, password)
		if problem != "":
			_say(CloudClient.ERRORS[problem])
			return
	elif mail == "" or password == "":
		_say("Escribe tu correo y tu contraseña.")
		return
	_say("")
	_set_busy(true, "Creando la cuenta…" if _create else "Entrando…")
	var r: Dictionary
	if _create:
		r = await cloud.sign_up(mail, password)
	else:
		r = await cloud.sign_in(mail, password)
	if not is_instance_valid(self):
		return
	_set_busy(false)
	if r["ok"]:
		refresh()
		_say("Cuenta creada. Ya estás dentro." if _create else "Dentro. Bienvenido de vuelta.", true)
		_create = false
	else:
		_say(r["message"])


func recover() -> void:
	if _busy or _email == null:
		return
	var mail := _email.text.strip_edges()
	if CloudClient.check_credentials(mail, "x".repeat(CloudClient.PASSWORD_MIN)) != "":
		_say("Escribe arriba tu correo y vuelve a tocar «Olvidé mi contraseña».")
		return
	_set_busy(true, "Enviando…")
	var r: Dictionary = await cloud.recover(mail)
	if not is_instance_valid(self):
		return
	_set_busy(false)
	if r["ok"]:
		_say("Si hay una cuenta con ese correo, le llegará un enlace para cambiar la contraseña.", true)
	else:
		_say(r["message"])


func save_device_name() -> void:
	if _device == null:
		return
	var name := _device.text.strip_edges()
	if name.length() < 2:
		_say("El nombre necesita al menos 2 caracteres.")
		return
	SaveMeta.set_device_name(name)
	_device.text = SaveMeta.device_name()
	_device.release_focus()
	_say("Este dispositivo ahora se llama «%s»." % SaveMeta.device_name(), true)


## Lo mismo que docs/privacidad.md, corto y dentro del juego (T241).
const PRIVACY := [
	["Qué se guarda", "Tu correo (para entrar) y tu partida: los personajes, el alijo y los récords del espacio de guardado que subas, con la fecha y el nombre que le pusiste a cada dispositivo."],
	["Qué no", "Tu contraseña no se guarda en el juego ni la vemos: el servicio de cuentas solo conserva una huella. No se recogen contactos, ubicación, publicidad ni un historial de lo que haces."],
	["Amigos", "Mientras juegas con la cuenta abierta, el juego apunta el nombre de tu personaje, dónde andas («Incidente, oleada 12») y el código de tu partida por internet. Solo lo ven tus amigos; se pisa cada medio minuto y no queda historial. También se guarda quién es tu amigo, a quién has bloqueado y las solicitudes sin contestar. Nadie se hace amigo tuyo sin que aceptes."],
	["Dónde", "En Supabase, el servicio de cuentas y base de datos que usa el juego. Cada cuenta solo puede leer y escribir lo suyo."],
	["Cómo borrarlo", "«Borrar mi cuenta…» borra la cuenta y todo lo que tiene en la nube, en el momento y sin vuelta atrás. Lo que hay guardado en tus dispositivos se queda en ellos."],
	["Sin cuenta", "El juego funciona igual y no envía nada de tu partida a ningún sitio."],
]


func open_privacy() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size.x = WIDTH + 80.0
	for pair in PRIVACY:
		box.add_child(UiStyle.label(pair[0], 16, UiStyle.ACCENT))
		var text := UiStyle.label(pair[1], 14, UiStyle.TEXT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = WIDTH + 80.0
		box.add_child(text)
	var win := UiWindow.new()
	win.title = "Tus datos"
	win.subtitle = "Corto y sin letra pequeña"
	win.set_content(box)
	win.close_requested.connect(win.queue_free)
	add_child(win)


## Aviso serio antes de borrar la cuenta (UiModal en rojo; la opción segura, con el foco).
func ask_delete_account() -> void:
	if _busy or cloud == null or not cloud.signed_in():
		return
	UiModal.open(self, {"title": "Borrar mi cuenta",
		"text": "¿Borrar la cuenta %s y todo lo que tiene en la nube?" % cloud.email(),
		"note": "Sin git revert: la cuenta y las partidas de la nube desaparecen ahora mismo. Lo que hay guardado en este dispositivo se queda aquí.",
		"ok": "Borrar para siempre", "cancel": "Mejor no", "danger": true}, delete_account)


func delete_account() -> void:
	if _busy:
		return
	_busy = true
	_say("Borrando la cuenta…", true)
	var r: Dictionary = await cloud.delete_account()
	if not is_instance_valid(self):
		return
	_busy = false
	if not r["ok"]:
		_say("%s La cuenta sigue como estaba." % r["message"])
		return
	refresh()
	_say("Cuenta borrada, con todo lo que tenía en la nube. Tus partidas de este dispositivo siguen aquí.", true)


func sign_out() -> void:
	if _busy:
		return
	_busy = true
	await cloud.sign_out()
	if not is_instance_valid(self):
		return
	_busy = false
	refresh()
	_say("Sesión cerrada. Tus partidas de este dispositivo siguen aquí.", true)
