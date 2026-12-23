extends Node

const Garage = preload("res://garage.gd")
const Truck = preload("res://truck.gd")
const Arena = preload("res://arena.gd")
const Arsenal = preload("res://weapons.gd")
const Overlay = preload("res://hud.gd")
enum Mode { READY, FIGHT, PAUSED, WIN, LOSS }

# Keep the chosen arena and mode across rematches.
static var two_player := OS.get_cmdline_user_args().has("--two-player")
static var map_id := Arena.Map.BOWL if OS.get_cmdline_user_args().has("--bowl") else (
	Arena.Map.SWITCHYARD if OS.get_cmdline_user_args().has("--switchyard") else Arena.Map.DUSTWORKS)
static var unlimited_lives := true
static var local_cars := [Garage.Car.OUTLAW,Garage.Car.OUTLAW]
var in_lobby: bool:
	get: return online.phase==Session.Phase.LOBBY

var endless: bool:
	get: return not racing and two_player and unlimited_lives

const Session = preload("res://online.gd")
const Frames = preload("res://online_frames.gd")
var online := Session.new()
var room := preload("res://online_menu.gd").new()
var frames := Frames.new()
var racing: bool:
	get: return online.phase==Session.Phase.RACING
var _playing_round := 0
var _previewing := false
var _send_in := 0.
var _focused := true

var mode := Mode.READY
var paused_from := Mode.READY
var arena := Arena.new()
var camera := Camera3D.new()
var viewport := SubViewport.new()
var screen := TextureRect.new()
var hud := Overlay.new()
var menu := preload("res://match_menu.gd").new()
var audio := preload("res://sounds.gd").new()
var fx := preload("res://effects.gd").new()
var weapons := Arsenal.new()
var trucks: Array[Truck] = []
var player: Truck
var player2: Truck
var controls := preload("res://controls.gd").new()
var disconnected := -1
var elapsed := 0.
var alive := 5 # Drivers still in contention, including those waiting to respawn.
var shake := 0.
var camera_yaw := 0.
var zoom := 0.
var camera_height := 0.
var focus := Vector2.ZERO
var message := ""
var notice := 0.
var contacts := preload("res://impacts.gd").new()
var jolt := Vector2.ZERO
var end_delay := 0.
var result := Mode.READY

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	controls.sync(Input.get_connected_joypads(),two_player)
	controls.enter_setup(two_player)
	Input.joy_connection_changed.connect(_pad_changed)
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(viewport)
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	screen.texture = viewport.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(screen)
	get_viewport().size_changed.connect(_resize)
	add_child(audio)
	_build_field()
	menu.game = self
	hud.game = self
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	room.game = self
	add_child(room)
	room.hidden.connect(func(): controls.enter_setup(two_player))
	online.changed.connect(_room_changed)
	online.closed.connect(_room_closed)
	online.received_frame.connect(_receive_frame)
	online.flip.connect(_flip)
	online.ultimate.connect(_ultimate)

func _build_field():
	viewport.add_child(arena)
	arena.build(map_id)
	arena.add_child(camera)
	arena.add_child(fx)
	fx.arena = arena
	fx.debris_hit.connect(_debris_hit)
	arena.add_child(weapons)
	weapons.build(self)
	var picks := online.cars if racing or in_lobby else local_cars
	_spawn("BRAWLER","ec8053",picks[0])
	_spawn("VIPER","54c1ac",picks[1])
	_spawn("RELAY","e6bb64",picks[2] if picks.size()>2 else Garage.Car.BASTION)
	_spawn("HAVOC","bd739a",Garage.Car.STRIKER)
	_spawn("HEX","88b1d2",Garage.Car.OUTLAW)
	player = trucks[online.slot] if racing or in_lobby else trucks[0]
	player2 = trucks[1] if two_player and not racing and not in_lobby else null
	focus = player.point
	camera_yaw = player.heading
	_configure_view()

func _new_field():
	viewport.remove_child(arena)
	arena.queue_free()
	arena = Arena.new()
	camera = Camera3D.new()
	fx = preload("res://effects.gd").new()
	weapons = Arsenal.new()
	contacts = preload("res://impacts.gd").new()
	frames = Frames.new()
	trucks.clear()
	elapsed = 0
	end_delay = 0
	result = Mode.READY
	alive = 5
	shake = 0
	jolt = Vector2.ZERO
	zoom = 0
	camera_height = 0
	notice = 0
	_send_in = 0
	_build_field()

func _room_changed():
	if racing:
		if _playing_round!=online.round_id:
			_playing_round = online.round_id
			map_id = online.map_id
			mode = Mode.FIGHT
			controls.sync(Input.get_connected_joypads(),false)
			_new_field()
			room.hide()
		elif online.hosting and mode==Mode.FIGHT:
			# A departing guest might have been the last surviving human.
			_check_result()
	else:
		mode = Mode.READY
		if in_lobby:
			if not _previewing or _playing_round or map_id!=online.map_id:
				_playing_round = 0
				map_id = online.map_id
				_previewing = true
				_new_field()
			else:
				for i in Session.MAX_DRIVERS:
					_swap_car(i,online.cars[i])
		room.refresh()

func _room_closed(reason: String):
	mode = Mode.READY
	if _playing_round or _previewing:
		_previewing = false
		_playing_round = 0
		_new_field()
	menu.focus_default()
	room.refresh(reason)

func _receive_frame(data: PackedFloat32Array):
	frames.receive(self,data)

func _flip(index: int):
	var t := trucks[index]
	if mode==Mode.FIGHT and t.inverted and t.hp>0:
		t.recover()

func _exit_tree():
	online.closed.disconnect(_room_closed)
	online.close()

func _resize():
	var size := get_viewport().get_visible_rect().size
	viewport.size = Vector2i(round(540*size.x/size.y),540)
	if player2:
		# Keep the whole wall, roofs and player markers in frame even in a narrow window.
		var aspect := float(viewport.size.x)/viewport.size.y
		camera.size = maxf(65.,(78.+2*arena.run)/aspect)
		screen.material.set_shader_parameter("span",camera.size*Vector2(aspect,1./camera.basis.z.y))

func _configure_view():
	if player2:
		# Fixed heading and equal scale at both ends of the bowl.
		camera.position = Vector3(0,54,40)
		camera.look_at(Vector3(0,3,0))
		camera.set_orthogonal(65.,1.,130.)
		screen.material = ShaderMaterial.new()
		screen.material.shader = preload("res://bowl.gdshader")
		screen.material.set_shader_parameter("run",arena.run)
		arena.clear_view(Vector2(0,40),Vector2.ZERO)
	else:
		camera.set_perspective(54,1.,4000.)
		screen.material = null
	_resize()
	_follow(0)

func _spawn(callsign: String, tint: String, car: int):
	var start = arena.grid(two_player and not racing and not in_lobby)[trucks.size()]
	var truck := Truck.new()
	arena.add_child(truck)
	truck.setup(self,start[0],start[1],callsign,Color(tint),car)
	trucks.append(truck)

func _swap_car(slot: int, car: int):
	var old := trucks[slot]
	if old.car==car:
		return
	var next := Truck.new()
	arena.add_child(next)
	next.setup(self,old.point,old.heading,old.callsign,old.tint,car)
	trucks[slot] = next
	if old==player:
		player = next
	if old==player2:
		player2 = next
	old.queue_free()

func choose_car(slot: int, car: int):
	if mode!=Mode.READY or room.visible or (slot==1 and not player2):
		return
	local_cars[slot] = wrapi(car,0,Garage.NAMES.size())
	_swap_car(slot,local_cars[slot])

func _ultimate(slot: int):
	if mode!=Mode.FIGHT:
		return
	if racing and not online.hosting:
		online.request_ultimate()
	elif racing or slot==0 or player2:
		trucks[slot].activate()

func is_human(t: Truck) -> bool:
	if racing:
		return online.has_driver(trucks.find(t))
	return t==player or t==player2

func _select_mode(shared: bool):
	if mode==Mode.FIGHT or shared==two_player:
		return
	two_player = shared
	if not shared and not controls.has_pad(0):
		controls.sync(Input.get_connected_joypads(),false)
	if mode!=Mode.READY:
		restart()
		return
	player2 = trucks[1] if shared else null
	if menu.selected not in menu.items():
		menu.focus_default()
	_reset_grid()

func _toggle_lives():
	if mode==Mode.READY and two_player:
		unlimited_lives = not unlimited_lives

func _switch_map(direction: int):
	if mode!=Mode.READY:
		return
	map_id = wrapi(map_id+direction,0,Arena.TITLES.size())
	arena.set_layout(map_id)
	weapons.build(self)
	_reset_grid()

func _reset_grid():
	var grid := arena.grid(two_player)
	for i in trucks.size():
		trucks[i].point = grid[i][0]
		trucks[i].heading = grid[i][1]
		trucks[i].recover()
	_configure_view()

func _notification(what: int):
	if what==NOTIFICATION_APPLICATION_FOCUS_IN:
		_focused = true
	elif what==NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focused = false
		if mode==Mode.FIGHT and not racing:
			pause_match()

func pause_match():
	if mode==Mode.PAUSED:
		disconnected = -1
		mode = paused_from
		get_tree().paused = false
		if mode==Mode.READY:
			controls.enter_setup(two_player)
	elif mode==Mode.FIGHT or mode==Mode.READY:
		paused_from = mode
		mode = Mode.PAUSED
		get_tree().paused = true
	menu.focus_default()

func _pad_changed(_device: int, _connected: bool):
	_sync_pads(Input.get_connected_joypads())

func _sync_pads(connected: Array):
	if racing:
		controls.sync(connected,false)
		return
	if mode==Mode.FIGHT:
		for slot in (2 if two_player else 1):
			if controls.has_pad(slot) and controls.devices[slot] not in connected:
				disconnected = slot
				pause_match()
				break
	controls.sync(connected,two_player)
	if mode==Mode.READY and menu.selected not in menu.items():
		menu.focus_default()
	if disconnected>=0 and controls.has_pad(disconnected):
		disconnected = -1

func open_online():
	online.map_id = map_id
	online.cars[0] = local_cars[0]
	room.refresh()

func _input(event: InputEvent):
	if room.visible or not (event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	var slot := controls.slot_for(event.device)
	if slot<0:
		return
	if not racing and mode!=Mode.FIGHT:
		# The second pad can join with Triangle before it has a truck.
		if slot==0 or player2 or (event is InputEventJoypadButton and event.button_index==JOY_BUTTON_Y):
			get_viewport().set_input_as_handled()
			menu.navigate(event,slot)
		return
	if not event is InputEventJoypadButton or not event.pressed or (slot==1 and not player2):
		return
	match event.button_index:
		JOY_BUTTON_START:
			if racing:
				room.refresh()
			else:
				pause_match()
		JOY_BUTTON_B:
			if racing:
				_online_flip()
			else:
				_flip(slot)
		JOY_BUTTON_Y: _ultimate(slot)
		JOY_BUTTON_A:
			if racing and mode!=Mode.FIGHT and online.hosting:
				online.lobby()

func _online_flip():
	if online.hosting:
		_flip(0)
	else:
		online.request_flip()

func _unhandled_key_input(event: InputEvent):
	if not event.pressed or event.echo:
		return
	if room.visible:
		return
	if racing:
		match event.keycode:
			KEY_ESCAPE, KEY_P: room.refresh()
			KEY_M: audio.muted = not audio.muted
			KEY_F: _ultimate(0)
			KEY_R:
				if mode==Mode.FIGHT:
					_online_flip()
				elif online.hosting:
					online.lobby()
		return
	match event.keycode:
		KEY_C, KEY_PERIOD:
			var slot := int(event.keycode==KEY_PERIOD)
			choose_car(slot,local_cars[slot]+1)
		KEY_F, KEY_COMMA:
			_ultimate(int(event.keycode==KEY_COMMA))
		KEY_O:
			if mode==Mode.READY:
				open_online()
		KEY_L:
			_toggle_lives()
		KEY_Q, KEY_E:
			_switch_map(1 if event.keycode==KEY_E else -1)
		KEY_1, KEY_2:
			_select_mode(event.keycode==KEY_2)
		KEY_ESCAPE, KEY_P:
			pause_match()
		KEY_M:
			audio.muted = not audio.muted
		KEY_R:
			if mode==Mode.FIGHT and player.inverted and player.hp>0:
				player.recover()
			elif mode in [Mode.PAUSED,Mode.LOSS,Mode.WIN]:
				restart()
		KEY_BACKSPACE:
			if player2 and mode==Mode.FIGHT and player2.inverted and player2.hp>0:
				player2.recover()
		KEY_ENTER, KEY_SPACE:
			if mode==Mode.READY:
				mode = Mode.FIGHT
			elif not player2 and mode in [Mode.WIN,Mode.LOSS] and event.keycode==KEY_ENTER:
				restart()

func restart():
	get_tree().paused = false
	get_tree().reload_current_scene()

func _physics_process(dt: float):
	online.poll()
	if mode==Mode.PAUSED or (room.visible and not racing):
		return
	controls.poll(two_player and not racing)
	if racing:
		if room.visible or not _focused:
			controls.drive[0] = Vector2.ZERO
			controls.fire[0] = false
			controls.handbrake[0] = false
		if not online.hosting:
			online.send_controls(controls.drive[0],controls.fire[0],controls.handbrake[0])
			frames.step(self,dt)
			online.flush()
			return
		online.drive[0] = controls.drive[0]
		online.firing[0] = controls.fire[0]
		online.handbrake[0] = controls.handbrake[0]
	if mode==Mode.READY and controls.quick_start(two_player):
		mode = Mode.FIGHT
	if mode==Mode.FIGHT:
		for t in trucks:
			if t.hp>0:
				t.tick_ultimate(dt)
			if t.respawn_time>0:
				t.respawn_time -= dt
				if t.respawn_time<=0:
					_respawn(t)
	fx.step(dt)
	weapons.step(dt,mode==Mode.FIGHT)
	if mode!=Mode.FIGHT:
		return
	elapsed += dt
	notice -= dt
	for t in trucks:
		if t.hp<=0:
			continue
		if is_human(t):
			var slot := trucks.find(t)
			var axes: Vector2 = online.drive[slot] if racing else controls.drive[slot]
			var fire: bool = online.firing[slot] if racing else controls.fire[slot]
			var brake: bool = online.handbrake[slot] if racing else controls.handbrake[slot]
			t.drive(dt,axes.y,axes.x,brake)
			if fire:
				weapons.fire(t)
		else:
			_bot(t,dt)
	_solve_contacts()
	for t in trucks:
		if t.hp>0:
			arena.hit_barrels(t,fx)
			_trail(t)
	if end_delay>0:
		end_delay -= dt
		if end_delay<=0:
			mode = result
			menu.focus_default()
	if racing:
		_send_in -= dt
		if _send_in<=0 or mode!=Mode.FIGHT:
			online.send_frame(frames.pack(self),mode!=Mode.FIGHT)
			online.flush()
			_send_in = 1./Frames.RATE

func _bot(t: Truck, dt: float):
	if t.inverted and t.tumble_time>2.75:
		t.recover()
	t.seek -= dt
	if t.seek<=0 or not t.target or t.target.hp<=0:
		var score := INF
		for rival in trucks:
			if rival==t or rival.hp<=0:
				continue
			var value := t.point.distance_to(rival.point)+randf_range(0,6)
			# Spread the opening charges around the field.
			for peer in trucks:
				if peer!=t and peer.hp>0 and peer.target==rival:
					value += 10.
			if value<score:
				score = value
				t.target = rival
		t.seek = randf_range(1.5,2.95)
	if not t.target or t.target.hp<=0:
		t.drive(dt,0,0)
		return
	var dist := t.point.distance_to(t.target.point)
	var goal: Vector2 = t.target.point+t.target.motion()*clampf(dist/36.,.04,.48)
	if (t.ammo<=0 or t.hp<65) and dist>8:
		var best := dist*.96
		for pad in weapons.pads:
			var repair: bool = pad.kind==Arsenal.REPAIR
			if pad.timer>0 or (t.hp>=65 if repair else t.ammo>0):
				continue
			var value := t.point.distance_to(pad.p)+goal.distance_to(pad.p)*.48
			if repair:
				value *= .77
			if value<best:
				best = value
				goal = pad.p
	var angle := t.front().angle_to(goal-t.point)
	var outward := arena.radial(t.point)
	var wall := outward.length()>31 and t.front().dot(outward.normalized())>.42
	t.stuck = t.stuck+dt if absf(t.speed)<2 and not t.tumble else 0.
	if t.backing<=0 and (wall or t.stuck>.69 or (absf(angle)>1.89 and dist<10)):
		t.backing = randf_range(.73,1.14)
		t.stuck = 0
	if t.backing>0:
		t.backing -= dt
		t.drive(dt,-1,-signf(angle))
	else:
		t.drive(dt,clampf(1.04-absf(angle)*.44,.32,.97),clampf(angle*1.83,-1,1))
	if t.cooldown<=0 and Garage.bot_ready(t,dist,angle):
		t.activate()
	if t.ammo>0 and absf(angle)<.35 and dist<31 and randf()<.22:
		weapons.fire(t)

func _solve_contacts():
	# Separating one pair can push a third truck into a barrier. Stop as
	# soon as the largest correction is below a centimetre.
	for iteration in 32:
		contacts.max_depth = 0
		for i in trucks.size():
			for j in range(i):
				_collide(trucks[i],trucks[j],i*10+j)
		for i in trucks.size():
			contacts.wall(self,trucks[i],-1-i)
		if contacts.max_depth<.003:
			break

func _collide(a: Truck, b: Truck, key: int):
	contacts.pair(self,a,b,key)

func _trail(t: Truck):
	if t.tumble:
		t.last_track.fill(Vector2.INF)
		return
	if t.hp<46 and randf()<.29:
		fx.puff(t.body.to_global(Vector3(0,4.66,-2.15)),"403649" if t.hp<24 else "746574",.73)
	for i in 4:
		var wheel := t.wheels[i].global_position
		var p := Vector2(wheel.x,wheel.z)
		if t.suspension.travel[i]<=-t.Springs.DROOP+.001 or arena.sample(p)>.01 or wheel.y>t.Springs.RADIUS+.24:
			t.last_track[i] = Vector2.INF
			continue
		var before := t.last_track[i]
		var steer := t.steering*.51 if i<2 else 0.
		t.last_track[i] = arena.ruts.mark(before,p,t.heading+steer)
		if i>=2 and before!=t.last_track[i] and absf(t.speed)>5.:
			fx.mud(p,t.motion())
			var spray := smoothstep(.29,.77,absf(t.slip))*smoothstep(5.,12.,t.speed)
			if spray>0.:
				fx.spray(p,t.motion(),spray)

func detach(part: MeshInstance3D, v: Vector2, tire: bool):
	fx.detach(part,v,tire)

func repaired(t: Truck, gain: float):
	if t==player or t==player2:
		message = "%s  +%d HEALTH"%[t.callsign,ceili(gain)]
		notice = 1.35

func _debris_hit(p: Vector2, speed: float, tire: bool):
	var volume := _proximity(p)*clampf(speed*.035,.08,.38)
	audio.effect("land" if tire else "clatter",volume)

func land(t: Truck, descent: float):
	var p := Vector3.ZERO
	var count := 0
	for i in 4:
		if t.suspension.travel[i]<=-t.Springs.DROOP:
			continue
		var pos: Vector3 = t.wheels[i].global_position
		pos.y = arena.sample(Vector2(pos.x,pos.z))+.08
		p += pos
		count += 1
		fx.puff(pos,"94624c",clampf(descent*.12,.38,1.35))
	if count==0:
		return
	p /= count
	var loss := maxf(0,descent*descent-90)*.09
	if loss>0:
		t.damage(loss,null,t.point.direction_to(Vector2(p.x,p.z)),p)
	impact(Vector2(p.x,p.z),descent,"land")

func scrape(at: Vector3, speed: float):
	var p := Vector2(at.x,at.z)
	var volume := _proximity(p)*clampf(speed/19,.16,.84)
	audio.effect("scrape",volume)
	fx.burst(at,clampi(int(speed*.39),2,8))

func crash(at: Vector3, strength: float, surface: String):
	var p := Vector2(at.x,at.z)
	if surface=="land":
		fx.puff(at,"94624c",.82)
	elif strength>4:
		fx.burst(at,clampi(int(strength*1.8),5,44),false,smoothstep(4,19,strength))
	impact(p,strength,surface)

func _proximity(p: Vector2) -> float:
	var distance := player.point.distance_to(p)
	if player2:
		distance = minf(distance,player2.point.distance_to(p))
	return 1.-smoothstep(4,35,distance)

func impact(p: Vector2, strength: float, sound := "metal"):
	var factor := _proximity(p)
	var size := clampf(strength/21.,0.,1.)
	var force := size*factor*factor
	if force>shake:
		var right := Vector2(camera.basis.x.x,camera.basis.x.z)
		var side := right.dot(p.direction_to(player.point))
		jolt = Vector2(side*.58,-.56 if sound=="land" else -.24)*force
		shake = force
	audio.hit(sound,strength,factor)

func _respawn(t: Truck):
	# The outer lane is clear of ramps. Start between crates, away from
	# wrecks and where other trucks are about to drive.
	var best := Vector2.ZERO
	var clearance := -1.
	for spot in arena.starts:
		var nearest := INF
		for other in trucks:
			if other==t:
				continue
			var end := other.point
			if other.hp>0:
				end += other.motion()*.6
			var closest := Geometry2D.get_closest_point_to_segment(spot,other.point,end)
			nearest = minf(nearest,spot.distance_squared_to(closest))
		if nearest>clearance:
			clearance = nearest
			best = spot
	t.respawn(best)
	if t==player and not player2:
		camera_yaw = t.heading
		camera_height = 0
	if t==player or t==player2:
		audio.effect("pickup")

func wreck(t: Truck):
	if not endless:
		t.lives -= 1
	if t.lives>0:
		t.respawn_time = Truck.RESPAWN_DELAY
	else:
		alive -= 1
	impact(t.point,26,"boom")
	fx.burst(t.position+Vector3.UP*2,49,true)
	message = t.callsign+(" WRECKED" if t.lives>0 else " ELIMINATED")
	notice = 1.45
	t.leave_wreck()
	t.speed = 0
	t.wheel_speed = 0
	_check_result()

func _check_result():
	if endless:
		return
	var eliminated := true
	for driver in trucks:
		if is_human(driver) and driver.lives>0:
			eliminated = false
			break
	if eliminated or alive<=1:
		result = Mode.LOSS if eliminated else Mode.WIN
		# Further wrecks during the finish must not restart the timer.
		if end_delay<=0:
			end_delay = 1.34

func _process(dt: float):
	arena.ruts.upload()
	audio.mix(dt,player,mode==Mode.FIGHT,player2)
	if mode!=Mode.PAUSED:
		_follow(dt)
	hud.queue_redraw()

func camera_driver() -> Truck:
	if racing and player.lives<=0:
		for t in trucks:
			if t.lives>0 and is_human(t):
				return t
	return player

func _follow(dt: float):
	shake *= exp(-dt*10)
	jolt = jolt.lerp(Vector2.ZERO,1-exp(-dt*14))
	if player2:
		camera.h_offset = jolt.x*.38
		camera.v_offset = jolt.y*.38
		return
	var driver := camera_driver()
	var combat := mode!=Mode.READY and not (mode==Mode.PAUSED and paused_from==Mode.READY)
	var wide := combat and (Input.is_key_pressed(KEY_TAB) or controls.pressed(0,JOY_BUTTON_LEFT_SHOULDER))
	camera_yaw = lerp_angle(camera_yaw,driver.heading,minf(1,dt*4.3))
	zoom = lerpf(zoom,1.71 if wide else (1. if combat else 0.),minf(1,dt*3))
	camera_height = lerpf(camera_height,maxf(0,driver.position.y),minf(1,dt*5))
	var forward := Vector2(sin(camera_yaw),-cos(camera_yaw))
	var view := forward.rotated(-.67+.24*minf(zoom,1.))
	focus = driver.point+forward*(3.5+zoom*2.65)
	var behind := focus-view*(19.5+zoom*6.0)
	camera.position = Vector3(behind.x,camera_height+13.3+zoom*8.5,behind.y)
	camera.look_at(Vector3(focus.x,camera_height+1.94,focus.y))
	arena.clear_view(behind,driver.point)
	# Trim the nearest rows of seats without clipping the tall cab.
	camera.near = 1.+(8.+7.*zoom)*smoothstep(33.,50.,arena.radial(behind).length())
	camera.h_offset = jolt.x+randf_range(-shake,shake)*.29
	camera.v_offset = jolt.y+randf_range(-shake,shake)*.23
	# Leave clear space for the car selector, easing back as the race starts.
	var preview := maxf(0.,1.-zoom)
	camera.fov = 54.-(10. if in_lobby else 8.)*preview
	camera.h_offset -= preview*(8. if in_lobby else 2.85)
