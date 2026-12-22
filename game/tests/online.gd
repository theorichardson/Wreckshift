extends SceneTree

# Three complete game scenes with independent ENet sockets on loopback.
const Session = preload("res://online.gd")
const DT := 1./60
var games := []
var failed := false

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func pump(count := 8):
	for i in count:
		for g in games:
			g.online.poll()
		OS.delay_msec(2)

func play(count: int):
	for i in count:
		for g in games:
			g._physics_process(DT)
		if i%8==0:
			await process_frame

func _initialize():
	await process_frame
	seed(55)
	for i in 3:
		var game = load("res://main.tscn").instantiate()
		game.viewport.own_world_3d = true
		root.add_child(game)
		game.set_physics_process(false)
		game.audio.muted = true
		game.room.refresh()
		games.append(game)
	var host = games[0]
	var a = games[1]
	var b = games[2]
	var h = host.online
	check(Session.network_label("100.77.10.1")=="VPN" and Session.network_label("192.168.1.22")=="LAN" and Session.network_label("203.0.113.1")=="","Private network selector")
	var networks = host.room.find_children("*","OptionButton",true,false)[0]
	networks.select(networks.item_count-1)
	for button in host.room.find_children("*","Button",true,false):
		if button.text=="Host":
			button.pressed.emit()
	check(h.hosting and h.phase==Session.Phase.LOBBY,"Host opens a private room")
	h.start()
	check(not host.racing,"Host waits for another driver")
	a.online.join("bad")
	check(not a.online.socket,"Invalid invite stays offline")
	a.online.join("127.0.0.1/000000")
	pump()
	check(not a.online.socket and h.guests.is_empty(),"Wrong room code is rejected")
	var field = a.room.find_children("*","LineEdit",true,false)[-1]
	field.text = h.invite
	for button in a.room.find_children("*","Button",true,false):
		if button.text=="Join":
			button.pressed.emit()
	pump()
	b.room.find_children("*","LineEdit",true,false)[-1].text_submitted.emit(h.invite)
	pump()
	check(a.online.slot==1 and b.online.slot==2 and a.online.roster==7 and b.online.roster==7,"Host assigns distinct trucks")
	var extra := Session.new()
	extra.join(h.invite)
	for i in 8:
		h.poll()
		extra.poll()
		OS.delay_msec(2)
	check(not extra.socket,"Fourth driver declined")
	h.set_map(true)
	h.start()
	pump()
	if failed or not a.racing or not b.racing:
		quit(1)
		return
	check(a.player==a.trucks[1] and b.player==b.trucks[2] and b.arena.run>0 and a.racing and not b.player2,"Guests follow their own trucks in Switchyard")
	check(host.is_human(host.trucks[2]) and not host.is_human(host.trucks[3]) and not host.endless,"Three drivers, two bots, three lives")
	b.online.send_controls(Vector2(-3,1),true)
	b.online.socket.flush()
	pump()
	check(h.drive[2]==Vector2(-1,1) and h.firing[2] and h.drive[1]==Vector2.ZERO,"Input bound to sender and clamped")
	b.online.send_controls(Vector2(NAN,1),true)
	b.online.socket.flush()
	pump()
	check(h.drive[2].is_finite(),"Non-finite control rejected")
	h._last_input[2] = Time.get_ticks_msec()-500
	pump()
	check(h.drive[2]==Vector2.ZERO and not h.firing[2],"Stale throttle and fire released")
	var driver = host.trucks[1]
	var pad = host.weapons.pads[1]
	driver.point = pad.p
	driver.recover()
	await play(12)
	check(a.player.ammo==24 and b.weapons.pads[1].timer>0 and not a.weapons.pads[1].display.visible,"Crate and ammo agree")
	a.online.send_controls(Vector2(0,1),true)
	a.online.socket.flush()
	pump()
	host._physics_process(DT)
	host._physics_process(DT)
	pump()
	check(driver.speed>0 and a.player.ammo==23 and b.trucks[1].ammo==23 and not b.frames.projectiles.is_empty(),"Guest drives and fires on the host, peers see the shot")
	driver.inverted = true
	b.online.request_flip()
	b.online.socket.flush()
	pump()
	check(driver.inverted,"Peer cannot flip another driver's truck")
	a.online.request_flip()
	a.online.socket.flush()
	pump()
	check(not driver.inverted,"Guest can flip their own truck")
	driver.damage(100,host.player,Vector2.RIGHT)
	await play(4)
	check(a.player.wreck_body!=null and a.player.lives==2 and b.trucks[0].kos==1 and b.trucks[1].hp==0,"Damage, wreck, life and KO replicate")
	driver.respawn_time = .01
	await play(5)
	check(a.player.hp==100 and a.player.wreck_body==null and a.player.wheels[0].visible and a.player.ammo==0,"Respawn restores the guest's truck")
	check(a.player.point.distance_to(driver.point)<.5 and a.elapsed>0 and a.frames.target.size()*4<1200,"Chase position tracks the host with a compact frame")
	for t in host.trucks:
		if t!=driver:
			t.lives = 1
			t.damage(100,driver,Vector2.RIGHT)
	await play(90)
	check(host.mode==host.Mode.WIN and b.mode==host.Mode.WIN and a.player.kos==4 and b.camera_driver()==b.trucks[1],"Guest wins and eliminated drivers spectate")
	h.lobby()
	pump()
	h.set_map(false)
	h.start()
	pump()
	await play(4)
	check(a.arena.run==0 and a.player.lives==3 and b.player.kos==0 and b.alive==5 and b.online.round_id==2,"Rematch resets the arena without reconnecting")
	var prev: float = a.elapsed
	var stale = host.frames.pack(host)
	stale[0] = 1
	stale[1] = 900
	a.online._from_host(1,stale.to_byte_array())
	check(a.elapsed==prev,"Old snapshots cannot change a rematch")
	a.online.close()
	pump()
	check(not host.is_human(host.trucks[1]) and b.online.roster==5 and b.racing,"Bot takes over when a guest leaves")
	a.online.join(h.invite)
	pump()
	check(not a.online.socket,"Mid-round join declined")
	h.lobby()
	pump()
	a.online.join(h.invite)
	pump()
	check(a.online.slot==1 and b.online.slot==2 and h.roster==7,"Lobby accepts a replacement without moving the other driver")
	h.close()
	pump()
	check(not b.online.socket and b.room.visible and b.mode==b.Mode.READY and b.player==b.trucks[0],"Host shutdown returns guests to the menu")
	for g in games:
		g.queue_free()
	await process_frame
	quit(1 if failed else 0)
