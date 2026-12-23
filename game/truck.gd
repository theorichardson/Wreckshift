extends Node3D

# Alpine Post's per-corner drive solver in a wider, taller chassis.
const Springs = preload("res://suspension.gd")
const Shock = preload("res://coilover.gd")
const Garage = preload("res://garage.gd")
# Ballast below the axles keeps the tall cab and long spring travel.
const CENTER := Vector3(0,1.18,0)
const SPRUNG_PIVOT := Vector3(0,2.48,0)
const DAMAGE_STEPS := [92,79,65,53,42,32,23,15,8]
const LIVES := 3
const RESPAWN_DELAY := 3.
# Shared by projected contacts, rollover and loose-part collisions.
var car := Garage.Car.OUTLAW
var shell: Array
var cooldown := Garage.RECHARGE*.5
var active := 0.
var shield := 0.
var pulse_center := Vector3.ZERO
const GUARDS := ["Ram","Bumper","DoorL","DoorR"]
var first_tire: int
var guards: Array[MeshInstance3D] = []
var top_speed: float
const WHEELS = [&"FL",&"FR",&"RL",&"RR"]
var game
var debris_body := StaticBody3D.new()
var wreck_body: StaticBody3D
var panel_poses: Array[Transform3D] = []
var hull := preload("res://footprint.gd").new()
var body: Node3D
var finish := ShaderMaterial.new()
var suspension := Springs.new()
var wheels: Array[MeshInstance3D] = []
var shocks: Array[Node3D] = []
var point: Vector2
var heading := 0.0
var speed := 0.0
var steering := 0.0
var slip := 0.0
var wheel_speed := 0.0
var spin := 0.0
var acceleration := 0.0
var reverse_delay := 0.0
var powered := false
var lift_angle := 0.0
var lift_rate := 0.0
var kick := Vector2.ZERO
var yaw_kick := 0.0
const Rollover = preload("res://rollover.gd")
var tumble: Rollover
var hit_delay := 0.
var scrape_delay := 0.
var turning := 0.
var offset: Transform3D
var settled := 0.0
var tumble_time := 0.0
var inverted := false
var hp := 100.0
var lives := LIVES
var respawn_time := 0.
var weapon := ""
var ammo := 0
var reload := 0.0
var hitter
var kos := 0
var callsign: String
var tint: Color
var backing := 0.0
var stuck := 0.0
var target
var seek := 0.0
var last_track: Array[Vector2] = [Vector2.INF,Vector2.INF,Vector2.INF,Vector2.INF]
var flash := 0.0

func setup(owner_game, start: Vector2, yaw: float, nameplate: String, color: Color, model := Garage.Car.OUTLAW):
	game = owner_game
	callsign = nameplate
	tint = color
	point = start
	heading = yaw
	car = model
	shell = Garage.SHELLS[car]
	first_tire = shell.size()+GUARDS.size()
	top_speed = Garage.SPEED[car]
	body = Garage.RIGS[car].instantiate()
	add_child(preload("res://ultimate_fx.gd").new())
	add_child(body)
	finish.shader = preload("res://enamel.gdshader")
	finish.set_shader_parameter("paint",color)
	finish.next_pass = ShaderMaterial.new()
	finish.next_pass.shader = preload("res://ink.gdshader")
	for part in body.get_children():
		part.material_override = finish
	for guard in GUARDS:
		guards.append(body.get_node(guard))
	for i in 4:
		var wheel = body.get_node(NodePath(WHEELS[i]))
		wheel.reparent(self)
		wheels.append(wheel)
		var shock := Shock.new()
		add_child(shock)
		shock.build(game.arena,Springs.CORNERS[i])
		shocks.append(shock)
	for part in body.get_children():
		panel_poses.append(part.transform)
	# The driving solver handles trucks. Loose rigid parts need their own
	# solid surfaces to bounce off as this truck drives through the debris.
	debris_body.collision_layer = 4
	debris_body.collision_mask = 0
	add_child(debris_body)
	_build_shapes(debris_body)
	_pose(1./60,0,true)

func front() -> Vector2:
	return Vector2(sin(heading),-cos(heading))

func motion() -> Vector2:
	if tumble:
		return Vector2(tumble.linear_velocity.x,tumble.linear_velocity.z)
	return front().rotated(slip)*speed+kick

func translate_flat(delta: Vector2):
	point += delta
	position += Vector3(delta.x,0,delta.y)

func contact_velocity(at: Vector3) -> Vector2:
	if tumble:
		var v := tumble.linear_velocity+tumble.angular_velocity.cross(at-tumble.position)
		return Vector2(v.x,v.z)
	var arm := Vector2(at.x,at.z)-point
	return motion()-arm.orthogonal()*(turning+yaw_kick)

func contact_push(delta: Vector2, at: Vector3, inertia: float):
	if tumble:
		# On the release tick Godot hasn't computed the body's inverse
		# mass yet. Use the same mass-normalized impulse as the drive solver.
		var dv := Vector3(delta.x,0,delta.y)
		tumble.linear_velocity += dv
		tumble.angular_velocity += (at-tumble.position).cross(dv)/inertia
		return
	var arm := Vector2(at.x,at.z)-point
	yaw_kick += arm.cross(delta)/inertia
	var forward := front().rotated(slip)
	var drive_delta := forward.dot(delta)
	speed += drive_delta
	kick += delta-forward*drive_delta
	_weight_transfer(front().dot(delta),front().cross(delta))

func drive(dt: float, gas: float, turn: float, handbrake := false, predicting := false, intermediate := false):
	reload = maxf(0,reload-dt)
	flash = maxf(0,flash-dt)
	powered = gas>0 or (gas<0 and speed<0)
	if tumble:
		_tumbling(dt,gas)
		return
	var grip := suspension.contacts*.25
	var before := speed
	if gas>0 and not handbrake and grip==1 and speed>=0 and speed<.1 and acceleration<=0:
		suspension.velocity.y += .62
	if grip==0:
		reverse_delay = 0
	elif handbrake:
		# Lock the rear axle. Throttle can sustain a slide at speed, while
		# pulling the lever at a standstill holds the truck in place.
		reverse_delay = 0
		var carry := maxf(0.,gas)*14.*smoothstep(2.,9.,speed)
		var drag := 18. if gas<0 else (5.5 if carry>0 else 11.)
		speed = move_toward(speed,carry,drag*grip*dt)
	elif gas<0:
		if speed>.05:
			speed = move_toward(speed,0,-gas*22*dt)
			reverse_delay = .22
		elif reverse_delay<=0:
			speed = move_toward(speed,8.*gas,11*dt)
		else:
			reverse_delay -= dt
	elif gas>0:
		reverse_delay = 0
		var ground := suspension.previous
		var uphill := maxf(maxf(0,suspension.pitch-.14),(ground[0]+ground[1]-ground[2]-ground[3])/(4*Springs.HALF_BASE))
		speed = move_toward(speed,top_speed*gas-uphill*5,maxf(0,Garage.ACCEL[car]*grip-uphill*9.6)*dt)
	else:
		reverse_delay = 0
		speed = move_toward(speed,0,5.2*dt)
	steering = move_toward(steering,turn,dt*(4.2 if turn else 6.1))
	var rate: float = lerpf(1.86,1.07,clampf(absf(speed)/top_speed,0,1))*Garage.TURN[car]
	var yaw_rate := steering*rate*clampf(speed/4.2,-1,1)*grip
	var slide := smoothstep(3.,12.,speed) if handbrake and grip>0 else 0.
	yaw_rate *= 1.+slide*.64
	turning = yaw_rate
	heading += (yaw_rate+yaw_kick)*dt
	yaw_kick *= exp(-dt*3.1)
	if grip>0:
		var drift := -steering*.105*speed/10-suspension.roll*.34*signf(speed)
		# The nose pivots faster than the direction of travel. Countersteer
		# or release the lever to bring the rear tires back in line.
		drift = lerpf(drift,-steering*.86,slide)
		slip = lerpf(slip,drift,1-exp(-dt*lerpf(8.,4.3,slide)))
	var lateral := yaw_rate*speed*.59*(1.-slide*.52)
	point += motion()*dt
	kick *= exp(-dt*(2.2 if grip else .3))
	acceleration = clampf((speed-before)/dt,-17,11)
	if grip==0:
		# A little airborne pitch control. Ease off to level out, brake
		# to dip the nose or stay on the throttle for a rear-first landing.
		suspension.velocity.y += (gas*.21-suspension.pitch)*dt*3.
	_spin(dt,gas)
	var descent := -suspension.velocity.x
	var flying := suspension.contacts==0
	# During input replay only the last pose is displayed. A wall test
	# still needs the full hull, even on an intermediate step.
	if predicting and intermediate and game.arena.radial(point).length()<30.:
		suspension.update(game.arena,point,front(),dt,acceleration,lateral,false)
		_balance(dt,lateral)
		suspension.settle_wheels(lift_angle)
		return
	_pose(dt,lateral)
	if predicting:
		return
	if flying and suspension.contacts>0 and descent>3:
		game.land(self,descent)
		if hp<=0:
			return
	if absf(lift_angle)>.49 or (suspension.contacts<2 and absf(atan(suspension.roll)+lift_angle)>.90):
		_release(yaw_rate)

func _spin(dt: float, gas: float):
	if tumble or suspension.contacts==0 or lift_angle!=0:
		wheel_speed = move_toward(wheel_speed,24.0 if gas>0 else 0.0,dt*(45 if gas else 2))
	else:
		wheel_speed = speed
	spin = wrapf(spin-wheel_speed*dt/Springs.RADIUS,-PI,PI)
	if tumble:
		for w in wheels:
			w.rotate_object_local(Vector3.RIGHT,-wheel_speed*dt/Springs.RADIUS)

func _balance(dt: float, lateral: float):
	var angle := atan(suspension.roll)+lift_angle
	var across := suspension.cross_load(lateral,lift_angle)
	var down := Springs.G*cos(angle)-lateral*sin(angle)
	var side := signf(lift_angle) if lift_angle!=0 else signf(across)
	var torque := across*CENTER.y-side*down*Springs.HALF_TRACK
	if lift_angle==0 and torque*side<=0:
		return
	lift_rate += (torque/8.5-1.52*lift_rate)*dt
	lift_angle += lift_rate*dt
	if lift_angle*side<=0:
		lift_rate = 0
		lift_angle = 0

func _pose(dt: float, lateral: float, reset := false):
	suspension.update(game.arena,point,front(),dt,acceleration,lateral,reset)
	position = Vector3(point.x,suspension.heave,point.y)
	basis = Basis(Vector3.UP,-heading)
	body.basis = Basis(Vector3.RIGHT,atan(suspension.pitch))*Basis(Vector3.BACK,atan(suspension.roll))
	# The cab still rocks around its original suspension pivot. Lowering
	# the truck's mass centre shouldn't pull the bumper behind the tires.
	body.position = SPRUNG_PIVOT-body.basis*SPRUNG_PIVOT
	if not reset:
		_balance(dt,lateral)
	suspension.settle_wheels(lift_angle)
	_pose_wheels()
	if lift_angle!=0:
		var side := signf(lift_angle)
		var edge := 0 if side>0 else 1
		var pivot := Vector3(-side*Springs.HALF_TRACK,(wheels[edge].position.y+wheels[edge+2].position.y)*.5-Springs.RADIUS,0)
		var rot := Basis(Vector3.BACK,lift_angle)
		transform *= Transform3D(rot,pivot-rot*pivot)

	hull.update(self)
	# A tilted, wide tire rolls onto its shoulder. Keep the outside
	# tread on the clay when the truck starts balancing on two wheels.
	if hull.low<0:
		position.y -= hull.low
		hull.raise_by(-hull.low)
	debris_body.transform = body.transform.translated_local(CENTER)
	for i in 4:
		var pose := debris_body.transform.affine_inverse()*wheels[i].transform
		debris_body.get_child(i+first_tire).transform = pose.rotated_local(Vector3.BACK,PI*.5)

func _pose_wheels():
	for i in 4:
		var c: Vector2 = Springs.CORNERS[i]
		var hub := Vector3(c.x,suspension.wheel_y[i]-suspension.heave,-c.y)
		wheels[i].position = hub
		var left := i-i%2
		var rise := suspension.wheel_y[left+1]-suspension.wheel_y[left]
		var axle := Basis(Vector3.BACK,atan2(rise,2*Springs.HALF_TRACK))
		wheels[i].basis = axle*Basis(Vector3.UP,-steering*.51 if i<2 else 0)*Basis(Vector3.RIGHT,spin)
		shocks[i].pose(body.transform,hub,axle)

func leave_wreck():
	# Crush the cab cage down below the axles. Use the same low frame for
	# the visible wreck, wheel support and native debris/rollover collisions.
	var frame: MeshInstance3D = body.get_node("Frame")
	frame.material_override = ShaderMaterial.new()
	frame.material_override.shader = preload("res://wreck.gdshader")
	# Rest along the grade if the knockout happened on a ramp.
	var arena = game.arena
	var dx: float = arena.ramp_height(point+Vector2.RIGHT)-arena.ramp_height(point-Vector2.RIGHT)
	var dz: float = arena.ramp_height(point+Vector2.DOWN)-arena.ramp_height(point-Vector2.DOWN)
	var up := Vector3(-dx,2.,-dz).normalized()
	basis = Basis(Quaternion(Vector3.UP,up))*Basis(Vector3.UP,-heading)
	body.transform = Transform3D.IDENTITY
	position = Vector3(point.x,arena.ramp_height(point),point.y)
	frame.scale.y = .39
	frame.position.y = -frame.get_aabb().position.y*frame.scale.y
	hull.update(self)
	debris_body.collision_layer = 0
	wreck_body = StaticBody3D.new()
	add_child(wreck_body)
	var bounds := frame.transform*frame.get_aabb()
	var box := BoxShape3D.new()
	box.size = bounds.size
	_shape(wreck_body,box,Transform3D(Basis.IDENTITY,bounds.get_center()))
	game.arena.wrecks.append(wreck_body.get_child(0))

func respawn(start: Vector2):
	# Keep the same driver and knockout tally, but restore the entire rig.
	game.arena.wrecks.erase(wreck_body.get_child(0))
	wreck_body.collision_layer = 0
	wreck_body.queue_free()
	wreck_body = null
	for i in panel_poses.size():
		var part := body.get_child(i) as MeshInstance3D
		part.transform = panel_poses[i]
		part.material_override = finish
		part.show()
	for i in guards.size():
		debris_body.get_child(shell.size()+i).disabled = false
	for i in 4:
		wheels[i].show()
		shocks[i].show()
	finish.set_shader_parameter("damage",0.)
	hp = 100
	respawn_time = 0
	flash = 0
	hitter = null
	ammo = 0
	weapon = ""
	reload = 0
	powered = false
	reverse_delay = 0
	steering = 0
	spin = 0
	target = null
	seek = 0
	backing = 0
	stuck = 0
	point = start
	heading = Vector2.UP.angle_to(-start)
	recover()

func _shape(parent: PhysicsBody3D, shape: Shape3D, pose: Transform3D):
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = pose
	parent.add_child(node)

func _build_shapes(parent: PhysicsBody3D):
	for bounds: AABB in shell:
		var box := BoxShape3D.new()
		box.size = bounds.size
		_shape(parent,box,Transform3D(Basis.IDENTITY,bounds.get_center()-CENTER))
	for part in guards:
		var bounds := part.get_aabb()
		var box := BoxShape3D.new()
		box.size = bounds.size
		var pose := part.transform.translated_local(bounds.get_center())
		pose.origin -= CENTER
		_shape(parent,box,pose)
		parent.get_child(-1).disabled = not part.visible
	for wheel in wheels:
		var tire := CylinderShape3D.new()
		tire.radius = Springs.RADIUS
		tire.height = Springs.TREAD_WIDTH
		var pose := parent.transform.affine_inverse()*wheel.global_transform
		_shape(parent,tire,pose.rotated_local(Vector3.BACK,PI*.5))

# Transfer the tilted pose, velocity about the contact edge and all four
# wheel positions to a free body until it lands or comes to rest inverted.
func _release(yaw_rate: float):
	var velocity := motion()
	tumble = Rollover.new()
	tumble.transform = body.global_transform.translated_local(CENTER)
	offset = tumble.transform.affine_inverse()*transform
	tumble.first_tire = first_tire
	tumble.mass = 3400
	tumble.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	tumble.center_of_mass = Vector3.ZERO
	tumble.inertia = Vector3(6.,5.55,5.5)*tumble.mass
	tumble.continuous_cd = true
	tumble.max_contacts_reported = 12
	tumble.angular_damp = .26
	tumble.physics_material_override = PhysicsMaterial.new()
	tumble.physics_material_override.bounce = .16
	tumble.physics_material_override.friction = .77
	debris_body.collision_layer = 0
	_build_shapes(tumble)
	# The outer tires catch as the chassis passes the balance point.
	var trip := signf(lift_angle)*absf(yaw_rate*speed)*.082
	var omega := basis*Vector3(suspension.velocity.y,-yaw_rate-yaw_kick,lift_rate+suspension.velocity.z+trip)
	var arc := omega.cross(tumble.basis*Vector3(signf(lift_angle)*Springs.HALF_TRACK,CENTER.y,0))
	tumble.linear_velocity = (Vector3(velocity.x,suspension.velocity.x,velocity.y)+arc).limit_length(26)
	tumble.angular_velocity = omega.limit_length(8)
	game.arena.add_child(tumble)
	point = Vector2(tumble.position.x,tumble.position.z)
	hull.update(self)
	tumble_time = 0
	settled = 0

func _tumbling(dt: float, gas: float):
	transform = tumble.transform*offset
	point = Vector2(tumble.position.x,tumble.position.z)
	hull.update(self)
	tumble_time += dt
	hit_delay -= dt
	scrape_delay -= dt
	var severity := tumble.severity
	tumble.severity = 0
	if severity>1.6 and hit_delay<=0:
		hit_delay = .16
		var p := tumble.contact
		var loss := maxf(0,severity*severity-16)*(.026 if tumble.tire else .076)
		game.crash(p,severity,"land" if tumble.tire else "metal")
		damage(loss,null,point.direction_to(Vector2(p.x,p.z)),p)
		if hp<=0:
			return
	if tumble.sliding>3 and scrape_delay<=0:
		game.scrape(tumble.slide_point,tumble.sliding)
		scrape_delay = .15
	tumble.sliding = 0
	_spin(dt,gas)
	var v := tumble.linear_velocity
	var still := v.length()<.42 and tumble.angular_velocity.length()<.42
	settled = settled+dt if still or tumble.sleeping else 0.0
	var upright := tumble.basis.y.y>.76
	var landed := tumble.basis.y.y>.96 and tumble.get_contact_count()>0 and tumble.angular_velocity.length()<2.5
	if landed or (settled>.45 and upright):
		heading = atan2(-tumble.basis.z.x,tumble.basis.z.z)
		var carry := motion().dot(front())
		recover()
		speed = carry
		suspension.velocity.x = clampf(v.y,-3,0)
	elif settled>.45 or tumble_time>4:
		inverted = true

func recover():
	debris_body.collision_layer = 4
	if tumble:
		tumble.queue_free()
		tumble = null
	hit_delay = 0
	scrape_delay = 0
	turning = 0
	inverted = false
	tumble_time = 0
	lift_angle = 0
	lift_rate = 0
	slip = 0
	speed = 0
	kick = Vector2.ZERO
	yaw_kick = 0
	acceleration = 0
	last_track.fill(Vector2.INF)
	var radial: Vector2 = game.arena.radial(point)
	point += radial.limit_length(game.arena.RADIUS-4)-radial
	_pose(1./60,0,true)

# Only the host (or a local game) advances the clock and applies abilities.
# Keep this separate from drive(), which guests also replay for prediction.
func tick_ultimate(dt: float):
	cooldown = maxf(0.,cooldown-dt)
	active = maxf(0.,active-dt)

func activate():
	if hp<=0 or tumble or inverted or cooldown>0:
		return
	cooldown = Garage.RECHARGE
	active = Garage.DURATION[car]
	match car:
		Garage.Car.OUTLAW:
			pulse_center = position+Vector3.UP*2.
			for other in game.trucks:
				if other==self or other.hp<=0:
					continue
				var force := 1.-smoothstep(7.,Garage.RADIUS,position.distance_to(other.position))
				if force>0:
					var dir := point.direction_to(other.point)
					other.shove(dir*force*8.)
					other.damage(10.*force,self,-dir)
		Garage.Car.STRIKER:
			speed = clampf(speed+16.,21.,28.)
			slip *= .25
		Garage.Car.BASTION:
			shield = Garage.SHIELD

func ram_loss(loss: float, nose: float, attacker, attack_nose: float) -> float:
	var amount := loss*(1.-.86*nose+.65*nose*attack_nose)
	amount *= lerpf(Garage.EXPOSED[car],1.,nose)
	if attacker.car==Garage.Car.STRIKER and attacker.active>0 and attack_nose>.8 and loss>4:
		attacker.active = 0.
		amount += 12.
	return amount

func shove(impulse: Vector2):
	if tumble:
		tumble.linear_velocity += Vector3(impulse.x,1,impulse.y)
		return
	var longitudinal := front().dot(impulse)
	var across := front().cross(impulse)
	speed += longitudinal
	kick += impulse-front()*longitudinal
	yaw_kick += across*.105
	_weight_transfer(longitudinal,across)

func _weight_transfer(longitudinal: float, across: float):
	suspension.velocity.y += longitudinal*.145
	suspension.velocity.z += across*.122
	if absf(across)>9:
		lift_angle += signf(across)*.09
		lift_rate += across*CENTER.y*.085

# Sweep through the visible parts, including exposed tires, to stop a
# fast shot at the first surface it crosses during the physics tick.
func shot_contact(start: Vector3, end: Vector3) -> Vector3:
	var closest := Vector3.INF
	for part: MeshInstance3D in body.get_children()+wheels:
		if not part.visible:
			continue
		var hit = part.get_aabb().intersects_segment(part.to_local(start),part.to_local(end))
		if hit!=null:
			var p := part.to_global(hit)
			if p.distance_squared_to(start)<closest.distance_squared_to(start):
				closest = p
	return closest

func _nearest_panel(at: Vector3) -> MeshInstance3D:
	var best: MeshInstance3D
	var distance := INF
	for part: MeshInstance3D in body.get_children():
		if part.name==&"Frame" or not part.visible:
			continue
		var local := part.to_local(at)
		var bounds := part.get_aabb()
		var d := local.distance_squared_to(local.clamp(bounds.position,bounds.end))
		d += .12*local.distance_squared_to(bounds.get_center())
		if d<distance:
			best = part
			distance = d
	return best

func restore_panel(part: MeshInstance3D):
	part.transform = panel_poses[part.get_index()]
	part.show()
	var guard := guards.find(part)
	if guard>=0:
		debris_body.get_child(shell.size()+guard).disabled = false

func repair(amount: float):
	if hp<=0 or hp>=100:
		return
	var old := hp
	hp = minf(100.,hp+amount)
	finish.set_shader_parameter("damage",1.-hp/100.)
	# Replace one lost panel for each damage threshold crossed upward.
	var restore := 0
	for threshold in DAMAGE_STEPS:
		if old<=threshold and hp>threshold:
			restore += 1
	for part in body.get_children():
		if restore>0 and not part.visible:
			restore_panel(part)
			restore -= 1
		elif hp==100:
			part.transform = panel_poses[part.get_index()]
	game.repaired(self,hp-old)

func damage(amount: float, source, from: Vector2, at := Vector3.INF):
	if hp<=0 or amount<=0:
		return
	if car==Garage.Car.BASTION and active>0:
		var blocked := minf(shield,amount*.75)
		amount -= blocked
		shield -= blocked
		if shield<=0:
			active = 0.
	var old := hp
	hp = maxf(0,hp-amount)
	flash = .15
	if source:
		hitter = source
	finish.set_shader_parameter("damage",1-hp/100)
	if not at.is_finite():
		at = global_position+Vector3(from.x*3,3.95,from.y*3)
	# Off-centre blows tear away the closest skin first. Small impacts
	# buckle it inward even before enough damage accumulates to break it.
	var panel := _nearest_panel(at)
	if panel and amount>2:
		var inward := at.direction_to(body.to_global(CENTER))
		panel.global_position += inward*minf(.16,amount*.009)
		panel.rotate_object_local(Vector3.RIGHT,clampf(inward.z*amount*.008,-.19,.19))
	for threshold in DAMAGE_STEPS:
		if old>threshold and hp<=threshold and panel:
			var guard := guards.find(panel)
			if guard>=0:
				var index := shell.size()+guard
				debris_body.get_child(index).disabled = true
				if tumble:
					tumble.get_child(index).disabled = true
			game.detach(panel,motion(),false)
			panel = _nearest_panel(at)
	if hp<=0:
		active = 0.
		if hitter and hitter!=self:
			hitter.kos += 1
		for part in body.get_children():
			if part.visible and part.name!=&"Frame":
				game.detach(part,motion(),false)
		for i in 4:
			game.detach(wheels[i],motion(),true)
			shocks[i].hide()
		if tumble:
			tumble.queue_free()
			tumble = null
		game.wreck(self)
