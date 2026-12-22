extends SceneTree

var failed := false

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func _initialize():
	await process_frame
	var session = load("res://online.gd")
	var api = session.Epic
	check(ClassDB.class_exists("EOSGMultiplayerPeer") and Engine.has_singleton("IEOS"),"Mac Epic SDK bindings loaded")
	var code: String = api.generate()
	var display := code.left(4)+"-"+code.right(4)
	check(code.length()==8 and api.normalize(display.to_lower())==code and api.normalize("O0I1 ??")=="","Eight-character room code entry")
	var options = api.options(code)
	check(options.lobby_id==api.PREFIX+code and options.max_lobby_members==3 and options.disable_host_migration and options.enable_join_by_id and options.permission_level==2,"Unlisted, three-seat lobby with a fixed owner and join by ID")
	var net = session.new()
	net.join("XYZ")
	check(net.phase==session.Phase.OFF and not net.epic,"Invalid codes never contact Epic")
	if not api.credentials():
		net.open_epic(true)
		check(not net.epic and net.phase==session.Phase.OFF,"Unconfigured builds fail closed and keep LAN available")
	if OS.get_cmdline_user_args().has("--live"):
		if not api.credentials():
			push_error("Live test requires an EOS Game Services client.")
			quit(1)
			return
		net.closed.connect(func(reason): print("Room closed ",reason))
		net.open_epic(true)
		while net.phase==session.Phase.CONNECTING:
			net.poll()
			await process_frame
		check(net.phase==session.Phase.LOBBY and net.epic.lobby.is_active(),"Real Device ID login and Epic room creation")
		if net.epic:
			var room = net.epic.lobby
			net.close()
			var deadline := Time.get_ticks_msec()+12000
			while room.is_active() and Time.get_ticks_msec()<deadline:
				await process_frame
			check(not room.is_active(),"Live test room destroyed")
	quit(int(failed))
