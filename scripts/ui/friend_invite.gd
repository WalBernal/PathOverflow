class_name FriendInvite
extends CanvasLayer
## El aviso «Lain te invita a su partida» (T264) o «Lain quiere ser tu amigo»: una
## tarjeta arriba, por encima de todo, con «Unirse» (o «Aceptar») y «Ahora no». Se quita sola al cabo de un rato. La ponen la lista de
## personajes y la partida; `join` es lo que hace «Unirse» (func(room)).

const LAYER := 90
## Segundos que se queda a la vista.
const STAY := 45.0

var friends: Friends
var join := Callable()
var _card: PanelContainer
var _text: Label
var _room := ""
var _request := ""
var _yes: Button
var _left := 0.0


func _init(p_friends: Friends = null, p_join := Callable()) -> void:
	friends = p_friends
	join = p_join
	layer = LAYER
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.theme = UiStyle.make_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UiStyle.inset_style(UiStyle.ACCENT))
	root.add_child(_card)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 14)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	_card.add_child(row)
	_text = UiStyle.label("", 17, UiStyle.TEXT)
	_text.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_text)
	_yes = UiStyle.button("Unirse", accept, 120)
	TouchPointer.gold(_yes)
	var no := UiStyle.button("Ahora no", dismiss, 120)
	for b in [_yes, no]:
		b.custom_minimum_size.y = 52
		row.add_child(b)
	_card.visible = false
	if friends != null:
		friends.invited.connect(show_invitation)
		friends.requested.connect(show_request)


func _exit_tree() -> void:
	if friends != null and friends.invited.is_connected(show_invitation):
		friends.invited.disconnect(show_invitation)
	if friends != null and friends.requested.is_connected(show_request):
		friends.requested.disconnect(show_request)


static func text_of(invitation: Dictionary) -> String:
	return "%s te invita a su partida" % String(invitation.get("name", "Un amigo"))


static func request_text(request: Dictionary) -> String:
	return "%s quiere ser tu amigo" % String(request.get("name", "Alguien"))


func show_invitation(invitation: Dictionary) -> void:
	_room = String(invitation.get("room", ""))
	if _room == "":
		return
	_request = ""
	_text.text = text_of(invitation)
	_yes.text = "Unirse"
	_left = STAY
	_card.visible = true


## Una solicitud de amistad: «Aceptar» la acepta; «Ahora no» la deja en la ventana de
## amigos para luego (no la rechaza). No tapa una invitación a jugar que esté a la vista.
func show_request(request: Dictionary) -> void:
	if _card.visible and _room != "":
		return
	_request = String(request.get("id", ""))
	if _request == "":
		return
	_room = ""
	_text.text = request_text(request)
	_yes.text = "Aceptar"
	_left = STAY
	_card.visible = true


func showing() -> bool:
	return _card.visible


func accept() -> void:
	var room := _room
	var request := _request
	dismiss()
	if room != "" and join.is_valid():
		join.call(room)
	elif request != "" and friends != null:
		friends.answer(request, true)


func dismiss() -> void:
	_room = ""
	_request = ""
	_card.visible = false


func _process(delta: float) -> void:
	if _card.visible:
		_left -= delta
		if _left <= 0.0:
			dismiss()
