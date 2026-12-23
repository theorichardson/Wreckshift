extends RefCounted

# Each snapshot stands alone. The host sends the actual chassis rotation
# (including rollovers) and four spring heights instead of re-running physics
# on another machine. Five trucks plus pads fit in a single small datagram.
const Prediction = preload("res://prediction.gd")
var prediction := Prediction.new()
const RATE := 30.
const HEADER := 6
const TRUCK := 34
const SHOT := 6
const INVERTED := 1
const POWERED := 2
const TUMBLING := 4
const ROCKET := 8
var target := PackedFloat32Array()
# The local driver consumes the latest state immediately. Other trucks
# play back host timestamps instead of restarting a tween on every arrival.
const BUFFER := 1./RATE
const COAST := 2./RATE
var samples: Array[PackedFloat32Array] = []
var cursor := 0.
var continuous_since := {}
var projectiles := {}

func pack(game) -> PackedFloat32Array:
	var data := PackedFloat32Array([game.online.round_id,game.elapsed,game.mode,game.alive,game.weapons.shots.size(),game.arena.broken])
	for t in game.trucks:
		var q: Quaternion = t.quaternion
		var cab: Quaternion = t.body.quaternion
		var missing := 0
		for part in t.body.get_children():
			if not part.visible:
				missing |= 1<<part.get_index()
		var flags := (INVERTED if t.inverted else 0) | (POWERED if t.powered else 0) | (TUMBLING if t.tumble else 0) | (ROCKET if t.weapon==game.weapons.ROCKET else 0)
		data.append_array(PackedFloat32Array([
			t.position.x,t.position.y,t.position.z,q.x,q.y,q.z,q.w,
			cab.x,cab.y,cab.z,cab.w,t.point.x,t.point.y,t.heading,
			t.wheels[0].position.y,t.wheels[1].position.y,t.wheels[2].position.y,t.wheels[3].position.y,
			t.steering,t.spin,t.speed,t.wheel_speed,t.hp,t.lives,t.respawn_time,
			t.ammo,t.kos,flags,missing,t.flash,t.hull.high,t.slip,t.cooldown,t.active]))
	for i in [1,2]:
		data.append_array(Prediction.pack(game.trucks[i],game.online.ack[i]))
	for pad in game.weapons.pads:
		data.append(pad.timer)
	for shot in game.weapons.shots:
		var p: Vector3 = shot.node.position
		data.append_array(PackedFloat32Array([shot.id,p.x,p.y,p.z,shot.dir.angle(),int(shot.rocket)]))
	return data

func receive(game, data: PackedFloat32Array):
	var states: int = HEADER+TRUCK*game.trucks.size()
	var pads := states+2*Prediction.FIELDS
	var shots: int = pads+game.weapons.pads.size()
	for value in data:
		if not is_finite(value):
			return
	if data.size()<shots or data[4]<0 or data.size()!=shots+SHOT*data[4]:
		return
	if int(data[2]) not in [game.Mode.FIGHT,game.Mode.WIN,game.Mode.LOSS] or data[1]<game.elapsed:
		return
	for i in game.trucks.size():
		var k: int = HEADER+i*TRUCK
		for j in [k+3,k+7]:
			if absf(Quaternion(data[j],data[j+1],data[j+2],data[j+3]).length_squared()-1.)>.01:
				return
	game.elapsed = data[1]
	game.mode = int(data[2])
	game.alive = int(data[3])
	var first := target.is_empty()
	var gap: bool = not first and data[1]-target[1]>.25
	if first or gap:
		samples.clear()
		cursor = data[1]-BUFFER
	target = data
	samples.append(data)
	if samples.size()>10:
		samples.pop_front()
	for i in game.trucks.size():
		var t = game.trucks[i]
		var k: int = HEADER+i*TRUCK
		var reset: bool = first or (t.hp<=0)!=(data[k+22]<=0)
		if not reset and t!=game.player:
			reset = gap or t.point.distance_squared_to(Vector2(data[k+11],data[k+12]))>36
		var previous: Vector2 = t.point
		var facing: float = t.heading
		var spin: float = t.spin
		var local: bool = t==game.player
		var enabled: bool = game.mode==game.Mode.FIGHT and data[k+22]>0 and not (int(data[k+27]) & (TUMBLING|INVERTED))
		_status(game,t,k)
		if reset or game.mode!=game.Mode.FIGHT or (local and enabled):
			_pose(t,k,data,data,0.)
			continuous_since[i] = data[1]
		if local:
			var start: int = states+(game.online.slot-1)*Prediction.FIELDS
			game.online.measure(int(data[start]))
			prediction.correct(t,data,k,start,previous,facing,reset and not first,enabled)
			# Wheel angle is cosmetic. Don't let the number of replayed
			# inputs make the tread jump backwards under a steady throttle.
			if enabled and not reset:
				t.spin = spin
		if reset or game.mode!=game.Mode.FIGHT:
			t.last_track.fill(Vector2.INF)
	for i in game.weapons.pads.size():
		var pad = game.weapons.pads[i]
		pad.timer = data[pads+i]
		pad.display.visible = pad.timer<=0
	for i in game.arena.barrels.size():
		var bit: int = 1<<i
		if int(data[5]) & bit and not (game.arena.broken & bit):
			game.arena.break_barrel(i,game.fx,Vector2.ZERO)
	_shots(game,shots)

func _status(game,t,k: int):
	var hp := target[k+22]
	var flags := int(target[k+27])
	var missing := int(target[k+28])
	var destroyed: bool = hp<=0 and t.hp>0
	if hp>0 and t.hp<=0:
		t.respawn(Vector2(target[k+11],target[k+12]))
		if t==game.player:
			game.camera_yaw = target[k+13]
			game.audio.effect("pickup")
	if hp<t.hp and not destroyed:
		var strength := clampf(sqrt(t.hp-hp)*2.6,3.,20.)
		game.crash(t.body.global_position+Vector3.UP*3,strength,"metal")
	var repaired: bool = t.hp>0 and hp>t.hp
	if repaired:
		game.repaired(t,hp-t.hp)
	if t==game.player and (target[k+25]>t.ammo or repaired):
		game.audio.effect("pickup")
	t.speed = target[k+20]
	t.wheel_speed = target[k+21]
	t.hp = hp
	t.lives = int(target[k+23])
	t.respawn_time = target[k+24]
	t.ammo = int(target[k+25])
	t.kos = int(target[k+26])
	t.inverted = bool(flags & INVERTED)
	t.powered = bool(flags & POWERED)
	t.weapon = game.weapons.ROCKET if flags & ROCKET else game.weapons.GUN
	t.flash = target[k+29]
	t.cooldown = target[k+32]
	if t.active<=0 and target[k+33]>0:
		t.pulse_center = Vector3(target[k],target[k+1]+2.,target[k+2])
	t.active = target[k+33]
	t.hull.shell.high = target[k+30]
	t.hull.tires.high = target[k+30]
	t.finish.set_shader_parameter("damage",1.-hp/100.)
	for part in t.body.get_children():
		var lost: int = missing & (1<<part.get_index())
		if part.visible and lost:
			game.detach(part,t.motion(),false)
		elif not lost and not part.visible and hp>0:
			t.restore_panel(part)
	if destroyed:
		for i in 4:
			game.detach(t.wheels[i],t.motion(),true)
			t.shocks[i].hide()
		t.point = Vector2(target[k+11],target[k+12])
		t.heading = target[k+13]
		t.leave_wreck()
		game.impact(t.point,26,"boom")
		game.fx.burst(t.position+Vector3.UP*2,49,true)
		game.message = t.callsign+(" WRECKED" if t.lives>0 else " ELIMINATED")
		game.notice = 1.45

func _pose(t,k: int,a: PackedFloat32Array,b: PackedFloat32Array,w: float):
	# Continue horizontal motion for a short gap, at most two metres.
	# Hold the suspension and orientation rather than guessing a landing.
	if w>1.:
		var travel := Vector2(b[k+11]-a[k+11],b[k+12]-a[k+12]).length()
		w = minf(w,1.+2./maxf(.001,travel))
	var blend := minf(w,1.)
	var position := Vector3(a[k],a[k+1],a[k+2]).lerp(Vector3(b[k],b[k+1],b[k+2]),w)
	position.y = lerpf(a[k+1],b[k+1],blend)
	t.position = position
	t.quaternion = _rotation(a,b,k+3,blend)
	t.point = Vector2(a[k+11],a[k+12]).lerp(Vector2(b[k+11],b[k+12]),w)
	t.heading = lerp_angle(a[k+13],b[k+13],blend)
	if t.hp<=0:
		return
	t.body.quaternion = _rotation(a,b,k+7,blend)
	t.body.position = t.SPRUNG_PIVOT-t.body.basis*t.SPRUNG_PIVOT
	t.suspension.heave = 0
	for i in 4:
		t.suspension.wheel_y[i] = lerpf(a[k+14+i],b[k+14+i],blend)
	t.slip = lerpf(a[k+31],b[k+31],blend)
	t.steering = lerpf(a[k+18],b[k+18],blend)
	t.spin = lerp_angle(a[k+19],b[k+19],w)
	t._pose_wheels()
	t.debris_body.transform = t.body.transform.translated_local(t.CENTER)

func _rotation(a: PackedFloat32Array,b: PackedFloat32Array,j: int,w: float) -> Quaternion:
	var q := Quaternion(a[j],a[j+1],a[j+2],a[j+3]).normalized()
	if w==0.:
		return q
	return q.slerp(Quaternion(b[j],b[j+1],b[j+2],b[j+3]).normalized(),w)

func _shots(game,start: int):
	var active := {}
	for k in range(start,target.size(),SHOT):
		var id := int(target[k])
		var p := Vector3(target[k+1],target[k+2],target[k+3])
		var rocket := target[k+5]==1
		var node: Node3D = projectiles.get(id)
		if not node:
			node = game.weapons.projectile(p,Vector2.from_angle(target[k+4]),rocket)
			game.audio.effect("rocket" if rocket else "burst",.6)
			game.fx.burst(p,4)
		node.position = p
		node.rotation.y = -target[k+4]-PI/2
		if rocket:
			game.fx.puff(p,"fff3bf",.44)
		active[id] = node
	for id in projectiles:
		if not active.has(id):
			var node: Node3D = projectiles[id]
			game.fx.burst(node.position,6,node.scale.x>.3)
			node.queue_free()
	projectiles = active

func step(game,dt: float):
	game.notice -= dt
	game.fx.step(dt)
	game.weapons.step(dt,false)
	if game.mode==game.Mode.FIGHT and prediction.active:
		prediction.step(game.player,game.online.sequence,game.controls.drive[0],game.controls.handbrake[0])
		if not prediction.stalled:
			game._trail(game.player)
	if samples.size()<2 or game.mode!=game.Mode.FIGHT:
		return
	# Gently correct clock drift while keeping a steady playback rate.
	var drift := target[1]-cursor-BUFFER-dt
	var before := cursor
	cursor = clampf(cursor+dt*(1.+clampf(drift*2.,-.06,.08)),samples[0][1],target[1]+COAST)
	if cursor==before:
		return
	while samples.size()>2 and samples[1][1]<=cursor:
		samples.pop_front()
	var a := samples[0]
	var b := samples[1]
	var span := b[1]-a[1]
	if span<=0:
		return
	var weight := (cursor-a[1])/span
	for i in game.trucks.size():
		var t = game.trucks[i]
		var k: int = HEADER+i*TRUCK
		if t==game.player and prediction.active:
			continue
		if a[1]<continuous_since.get(i,0.):
			continue
		_pose(t,k,a,b,weight)
		if t.hp>0 and not (int(target[k+27]) & TUMBLING):
			game._trail(t)
