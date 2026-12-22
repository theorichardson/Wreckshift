extends Control

const Session = preload("res://online.gd")
const HUD = preload("res://hud.gd")
var game
var net: Session
var rows := VBoxContainer.new()
var address := ""
var entry := ""

func _ready():
	net = game.online
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color("0a0c164f")
	add_child(shade)
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT)
	panel.offset_left = 40
	panel.offset_right = 552
	panel.grow_vertical = GROW_DIRECTION_BOTH
	var box := _box(Color("12151ff5"))
	box.border_width_top = 4
	box.border_color = HUD.CYAN
	box.content_margin_left = 30
	box.content_margin_right = 30
	box.content_margin_bottom = 24
	box.content_margin_top = 24
	panel.add_theme_stylebox_override("panel",box)
	panel.add_child(rows)
	rows.add_theme_constant_override("separation",12)
	hide()

func _box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(4)
	box.set_content_margin_all(10)
	return box

func _label(words: String, px := 17, color := HUD.SUBTLE, strong := false, parent: Container = rows) -> Label:
	var label := Label.new()
	label.text = words
	label.add_theme_font_override("font",game.hud.bold if strong else game.hud.regular)
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",color)
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label

func _button(words: String, action: Callable, primary := false, parent: Container = rows) -> Button:
	var button := Button.new()
	button.text = words
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_override("font",game.hud.bold)
	button.add_theme_font_size_override("font_size",17)
	button.add_theme_stylebox_override("normal",_box(HUD.PAPER if primary else Color("303543")))
	button.add_theme_stylebox_override("hover",_box(HUD.CYAN))
	button.add_theme_stylebox_override("pressed",_box(HUD.GOLD))
	button.add_theme_color_override("font_color",HUD.INK if primary else HUD.PAPER)
	button.add_theme_color_override("font_hover_color",HUD.INK)
	button.add_theme_color_override("font_pressed_color",HUD.INK)
	button.custom_minimum_size = Vector2(116,44)
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",12)
	rows.add_child(row)
	return row

func _input(event: InputEvent):
	if not visible or not event.is_pressed() or event.is_echo():
		return
	if (event is InputEventKey and event.keycode==KEY_ESCAPE) or (event is InputEventJoypadButton and event.button_index==JOY_BUTTON_B):
		get_viewport().set_input_as_handled()
		if net.phase in [Session.Phase.OFF,Session.Phase.RACING]:
			hide()
		else:
			net.close()

func refresh(reason := ""):
	for child in rows.get_children():
		rows.remove_child(child)
		child.queue_free()
	show()
	_label("ONLINE     /     2–3 PLAYERS",14,HUD.CYAN,true)
	match net.phase:
		Session.Phase.OFF:
			_setup(reason)
		Session.Phase.CONNECTING:
			_label("Creating room…" if net.hosting else "Joining room…",36,HUD.PAPER,true)
			_label("Connecting through Epic Online Services…" if net.epic else "Waiting for the host to accept your invite.")
			_button("Cancel",net.close)
		Session.Phase.LOBBY:
			_lobby()
		Session.Phase.RACING:
			_label(game.arena.title,36,HUD.PAPER,true)
			_label("The round keeps running while this menu is open." if game.mode==game.Mode.FIGHT else "Round over")
			_button("Back to game",hide,true)
			if net.hosting:
				_button("Return everyone to lobby",net.lobby)
			_button("Close room" if net.hosting else "Leave room",net.close)

func _setup(reason: String):
	_label("Play with friends",36,HUD.PAPER,true)
	_label("One driver per Mac. Bots fill the other trucks.")
	if reason:
		_label(reason,16,HUD.GOLD,true)
	rows.add_child(HSeparator.new())
	if Session.Epic.credentials():
		_button("Create online room",net.open_epic.bind(true),true)
		_label("Play across Wi-Fi networks. Epic uses a device ID for guests. No Epic account needed.",15)
	else:
		_label("LAN build   ·   Epic room codes are unavailable",16,HUD.GOLD,true)
	_label("Join a room",20,HUD.PAPER,true)
	var row := _row()
	var field := LineEdit.new()
	field.name = "Invite"
	field.placeholder_text = "Room code or LAN invite"
	field.text = entry
	field.max_length = 48
	field.size_flags_horizontal = SIZE_EXPAND_FILL
	field.add_theme_font_size_override("font_size",17)
	field.add_theme_stylebox_override("normal",_box(Color("242936")))
	field.text_submitted.connect(_join)
	row.add_child(field)
	_button("Join",func(): _join(field.text),true,row)
	rows.add_child(HSeparator.new())
	_label("Host on a local network",18,HUD.PAPER,true)
	row = _row()
	var list := OptionButton.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_font_size_override("font_size",17)
	row.add_child(list)
	var ips := PackedStringArray()
	for ip in IP.get_local_addresses():
		match Session.network_label(ip):
			"VPN": ips.insert(0,ip)
			"LAN": ips.append(ip)
	ips.append("127.0.0.1")
	for ip in ips:
		list.add_item("%s   ·   %s"%[Session.network_label(ip),ip])
	if not ips.has(address):
		address = ips[0]
	list.select(ips.find(address))
	_button("Host",_host.bind(list,ips),true,row)
	_label("LAN for shared Wi-Fi   ·   VPN for a private network",15)
	_button("Back to title",hide)

func _join(code: String):
	entry = code.strip_edges()
	net.join(entry)

func _host(list: OptionButton, ips: PackedStringArray):
	address = ips[list.selected]
	net.host(address)

func _lobby():
	_label("Lobby",36,HUD.PAPER,true)
	if net.hosting:
		var row := _row()
		_label(net.invite,28 if net.epic else 21,HUD.GOLD,true,row)
		var copy := _button("Copy code" if net.epic else "Copy invite",_copy_invite,false,row)
		copy.pressed.connect(func(): copy.text = "Copied")
		_label("Friends enter this code under Join a room." if net.epic else "Send this invite privately to your friends.",16)
	rows.add_child(HSeparator.new())
	for i in Session.MAX_DRIVERS:
		var t = game.trucks[i]
		var row := _row()
		_label(t.callsign.capitalize(),20,t.tint,true,row)
		var role := "Host" if i==0 else ("Joined" if net.has_driver(i) else "Open")
		if net.slot==i:
			role += "   ·   You"
		_label(role,17,HUD.PAPER,false,row).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rows.add_child(HSeparator.new())
	var map := "Switchyard" if net.yard else "Cinder Bowl"
	var row := _row()
	_label(map+"   ·   3 lives",18,HUD.PAPER,true,row)
	if net.hosting:
		_button("Change map",func(): net.set_map(not net.yard),false,row)
	_label("WASD to drive   ·   Space to fire   ·   R to flip",16)
	if net.hosting:
		var ready := not net.guests.is_empty()
		_button("Start round" if ready else "Waiting for a friend…",net.start,true).disabled = not ready
	else:
		_label("Waiting for the host to start…",18,HUD.CYAN,true)
	_button("Close room" if net.hosting else "Leave room",net.close)

func _copy_invite():
	DisplayServer.clipboard_set(net.invite)
