extends SceneTree

# Three complete game scenes with independent ENet sockets on loopback.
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

func configure_loopback():
	# Loading three worlds on one thread creates artificial RTT spikes.
	# Keep the fixed-step loopback deterministic. jitter.gd covers packet loss.
	for g in games:
		for peer in g.online.socket.get_peers():
			peer.throttle_configure(5000,2,0)

func play(count: int):
	for i in count:
		for g in games:
			g._physics_process(DT)
		if i%8==0:
			await process_frame
	# Drain the last snapshot even when the fixed-step loop outruns ENet.
	pump(3)

func _initialize():
	var Session = load("res://online.gd")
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
	var field = a.room.find_child("Invite",true,false)
	field.text = h.invite
	for button in a.room.find_children("*","Button",true,false):
		if button.text=="Join":
			button.pressed.emit()
	pump()
	b.room.find_child("Invite",true,false).text_submitted.emit(h.invite)
	pump()
	check(a.online.slot==1 and b.online.slot==2 and a.online.roster==7 and b.online.roster==7,"Host assigns distinct trucks")
	configure_loopback()
	h.choose_car(2)
	a.online.choose_car(1)
	b.online.choose_car(2)
	pump()
	check(h.cars==[2,1,2] and a.online.cars==h.cars and b.online.cars==h.cars,"All seats can choose independently, including duplicates")
	check(a.player.car==1 and host.player.car==2 and b.trucks[1].car==1,"Car previews follow lobby choices")
	a.online._request(Session.Action.CHOOSE,99)
	pump()
	check(h.cars[1]==1,"Host rejects unknown car IDs")
	var extra = Session.new()
	extra.join(h.invite)
	for i in 8:
		h.poll()
		extra.poll()
		OS.delay_msec(2)
	check(not extra.socket,"Fourth driver declined")
	h.set_map(host.Arena.Map.SWITCHYARD)
	h.start()
	pump()
	if failed or not a.racing or not b.racing:
		quit(1)
		return
	check(a.player==a.trucks[1] and b.player==b.trucks[2] and b.arena.run>0 and a.racing and not b.player2,"Guests follow their own trucks in Switchyard")
	check(host.is_human(host.trucks[2]) and not host.is_human(host.trucks[3]) and not host.endless,"Three drivers, two bots, three lives")
	b.online.send_controls(Vector2(-3,1),true,true)
	b.online.socket.flush()
	pump()
	check(h.drive[2]==Vector2(-1,1) and h.firing[2] and h.handbrake[2] and h.drive[1]==Vector2.ZERO,"Input bound to sender and clamped")
	b.online.send_controls(Vector2(NAN,1),true)
	b.online.socket.flush()
	pump()
	check(h.drive[2].is_finite(),"Non-finite control rejected")
	h._last_input[2] = Time.get_ticks_msec()-500
	pump()
	check(h.drive[2]==Vector2.ZERO and not h.firing[2] and not h.handbrake[2],"Stale throttle, fire and handbrake released")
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
	a.online._request(Session.Action.CHOOSE,0)
	a._ultimate(0)
	pump()
	check(driver.active==0 and driver.car==1,"Host locks the car and rejects early activation")
	driver.cooldown = 0
	a._ultimate(0)
	pump()
	await play(4)
	check(driver.active>0 and a.player.active>0 and b.trucks[1].active>0 and a.player.cooldown>15 and host.player.active==0,"Guest ultimate is bound to sender and replicated")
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
	check(a.player.car==1 and a.player.active==0,"Lobby keeps car after the round")
	a.online.choose_car(2)
	pump()
	h.set_map(host.Arena.Map.BOWL)
	h.start()
	pump()
	await play(4)
	check(a.arena.run==0 and a.player.lives==3 and b.player.kos==0 and b.alive==5 and b.online.round_id==2,"Rematch resets the arena without reconnecting")
	check(a.player.car==2 and a.player.cooldown>7 and host.trucks[1].car==2,"Changed car starts fresh on rematch")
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
	configure_loopback()
	h.set_map(host.Arena.Map.DUSTWORKS)
	h.start()
	pump()
	await play(4)
	check(a.arena.title=="Dustworks" and b.arena.barrels.size()==16 and b.weapons.pads.size()==24,"Third map, barrels and extra pickups reach both guests")
	driver = host.trucks[1]
	driver.damage(45,null,Vector2.RIGHT)
	await play(4)
	var repair = host.weapons.pads[-1]
	driver.point = repair.p
	driver.recover()
	driver.ammo = 2
	driver.weapon = host.weapons.ROCKET
	await play(6)
	check(driver.hp==90 and a.player.hp==90 and b.trucks[1].hp==90 and a.player.ammo==2 and not b.weapons.pads[-1].display.visible,"Host applies health without replacing ammo and replicates pickup cooldown")
	var same := true
	for part in driver.body.get_children():
		same = same and part.visible==a.player.body.get_child(part.get_index()).visible
	check(same,"Repaired body panels agree")
	var barrel: Vector3 = host.arena.barrels[-1].position
	driver.point = Vector2(barrel.x,barrel.z)
	driver.recover()
	await play(6)
	check(host.arena.broken==32768 and a.arena.broken==32768 and b.arena.broken==32768,"Barrels knocked over once and replicated")
	driver.point = Vector2(-43,25)
	driver.heading = PI/2
	driver.recover()
	driver.speed = 18.
	for i in 44:
		a.online.send_controls(Vector2(-1,1),false,true)
		a.online.flush()
		host._physics_process(DT)
		b._physics_process(DT)
		a.online.poll()
		if i%8==0:
			await process_frame
	check(driver.slip>.6 and b.trucks[1].slip>.5 and not b.fx.clouds.is_empty(),"Guest drift throws dirt on another guest's screen")
	h.close()
	pump()
	check(not b.online.socket and b.room.visible and b.mode==b.Mode.READY and b.player==b.trucks[0],"Host shutdown returns guests to the menu")
	for g in games:
		g.queue_free()
	await process_frame
	quit(1 if failed else 0)
