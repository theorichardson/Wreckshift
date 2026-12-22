extends RefCounted

# Each snapshot stands alone. The host sends the actual chassis rotation
# (including rollovers) and four spring heights instead of re-running physics
# on another machine. Five trucks plus pads fit in a single small datagram.
const Prediction = preload("res://prediction.gd")
var prediction := Prediction.new()
const RATE := 30.
const HEADER := 5
const TRUCK := 31
const SHOT := 6
const INVERTED := 1
const POWERED := 2
const TUMBLING := 4
const ROCKET := 8
var target := PackedFloat32Array()
var remaining := 0.
var projectiles := {}

func pack(game) -> PackedFloat32Array:
	var data := PackedFloat32Array([game.online.round_id,game.elapsed,game.mode,game.alive,game.weapons.shots.size()])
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
			t.ammo,t.kos,flags,missing,t.flash,t.hull.high]))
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
	target = data
	remaining = 1./RATE
	for i in game.trucks.size():
		var t = game.trucks[i]
		var k: int = HEADER+i*TRUCK
		var reset: bool = first or (t.hp<=0)!=(data[k+22]<=0) or t.point.distance_squared_to(Vector2(data[k+11],data[k+12]))>36
		var previous: Vector2 = t.point
		var facing: float = t.heading
		var local: bool = t==game.player
		var enabled: bool = game.mode==game.Mode.FIGHT and data[k+22]>0 and not (int(data[k+27]) & (TUMBLING|INVERTED))
		_status(game,t,k)
		if reset or game.mode!=game.Mode.FIGHT or (local and enabled):
			_pose(t,k,1.)
		if local:
			var start: int = states+(game.online.slot-1)*Prediction.FIELDS
			game.online.measure(int(data[start]))
			prediction.correct(t,data,k,start,previous,facing,reset and not first,enabled)
		if reset or game.mode!=game.Mode.FIGHT:
			t.last_track.fill(Vector2.INF)
	for i in game.weapons.pads.size():
		var pad = game.weapons.pads[i]
		pad.timer = data[pads+i]
		pad.display.visible = pad.timer<=0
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
	if t==game.player and target[k+25]>t.ammo:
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
	t.hull.shell.high = target[k+30]
	t.hull.tires.high = target[k+30]
	t.finish.set_shader_parameter("damage",1.-hp/100.)
	for part in t.body.get_children():
		if part.visible and missing & (1<<part.get_index()):
			game.detach(part,t.motion(),false)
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

func _pose(t,k: int,weight: float):
	var d := target
	t.position = t.position.lerp(Vector3(d[k],d[k+1],d[k+2]),weight)
	t.quaternion = t.quaternion.slerp(Quaternion(d[k+3],d[k+4],d[k+5],d[k+6]).normalized(),weight)
	t.point = t.point.lerp(Vector2(d[k+11],d[k+12]),weight)
	t.heading = lerp_angle(t.heading,d[k+13],weight)
	if t.hp<=0:
		return
	t.body.quaternion = t.body.quaternion.slerp(Quaternion(d[k+7],d[k+8],d[k+9],d[k+10]).normalized(),weight)
	t.body.position = t.SPRUNG_PIVOT-t.body.basis*t.SPRUNG_PIVOT
	t.suspension.heave = 0
	for i in 4:
		t.suspension.wheel_y[i] = lerpf(t.wheels[i].position.y,d[k+14+i],weight)
	t.steering = lerpf(t.steering,d[k+18],weight)
	t.spin = lerp_angle(t.spin,d[k+19],weight)
	t._pose_wheels()
	t.debris_body.transform = t.body.transform.translated_local(t.CENTER)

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
		prediction.step(game.player,game.online.sequence,game.controls.drive[0])
		if not prediction.stalled:
			game._trail(game.player)
	if remaining<=0:
		return
	var weight := minf(1.,dt/remaining)
	remaining -= dt
	for i in game.trucks.size():
		var t = game.trucks[i]
		var k: int = HEADER+i*TRUCK
		if t==game.player and prediction.active:
			continue
		_pose(t,k,weight)
		if t.hp>0 and not (int(target[k+27]) & TUMBLING):
			game._trail(t)
