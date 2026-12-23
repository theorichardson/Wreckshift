extends Node3D

const ROCKET := "ROCKETS"
const GUN := "AUTOCANNON"
const REPAIR := 2
const HEAL := 35.
const REPAIR_DELAY := 18.
const COLORS := ["ff9463","7ae0cc","80f36b"]
var game
var pads := []
var shots := []
var sequence := 0

func build(host):
	game = host
	for pad in pads:
		pad.display.get_parent().queue_free()
	pads.clear()
	for p in game.arena.pad_positions():
		_pad(p,pads.size()%2)
	for p in game.arena.REPAIRS[game.arena.map_id]:
		_pad(p,REPAIR)

func _pad(p: Vector2, kind: int):
	var a = game.arena
	var col: String = COLORS[kind]
	var base := Node3D.new()
	base.position = Vector3(p.x,0,p.y)
	add_child(base)
	a.prop(base,Vector3.UP*.052,Vector3(2.79,.104,2.79),a.INK,true)
	# Spent pads show a metal grate until the next crate arrives.
	for i in range(-3,4):
		var width := sqrt(1.37-i*i*.098)*2.
		a.prop(base,Vector3(0,.111,i*.31),Vector3(width,.013,.128),"615656")
	var display := Node3D.new()
	base.add_child(display)
	a.prop(display,Vector3.UP*.118,Vector3(2.68,.058,2.68),col,true,true)
	a.prop(display,Vector3.UP*.166,Vector3(2.466,.064,2.466),a.INK,true)
	# Steel-banded supply cases, with a colored stripe on each side.
	a.prop(display,Vector3.UP*.475,Vector3(1.666,.554,1.07),"473939")
	a.prop(display,Vector3.UP*.77,Vector3(1.707,.115,1.13),"76584a")
	for s in [-1,1]:
		a.prop(display,Vector3(.61*s,.495,0),Vector3(.141,.728,1.187),"302c35")
		a.prop(display,Vector3(0,.517,.544*s),Vector3(1.058,.157,.045),col,false,true)
		a.prop(display,Vector3(.841*s,.517,0),Vector3(.044,.157,.941),col,false,true)
	for i in 4:
		var angle := TAU*i/4
		var stripe = a.prop(display,Vector3(sin(angle)*1.61,.044,cos(angle)*1.61),Vector3(.58,.066,.138),col,false,true)
		stripe.rotation.y = angle
	var model := Node3D.new()
	display.add_child(model)
	model.scale = Vector3.ONE*.866
	if kind==REPAIR:
		# Each bar runs through to the opposite face. The cross stays
		# readable as the case turns, including in the overhead camera.
		a.prop(model,Vector3.ZERO,Vector3.ONE*1.97,"214c38")
		for axis in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
			a.prop(model,Vector3.ZERO,Vector3.ONE*1.8+axis*.23,"43b951",false,true)
			for bar in [Vector3.RIGHT,Vector3.UP,Vector3.BACK]:
				if bar!=axis:
					a.prop(model,Vector3.ZERO,Vector3.ONE*.44+axis*1.63+bar*.94,"f4ffe3",false,true)
	elif kind==0:
		a.prop(model,Vector3.ZERO,Vector3(.66,1.28,.66),"ffdaaa",true,false)
		a.prop(model,Vector3.UP*.51,Vector3(.704,.23,.704),a.INK,true)
		var cap = a.prop(model,Vector3.UP*.92,Vector3(.708,.63,.708),col,true,true)
		cap.mesh = cap.mesh.duplicate()
		cap.mesh.top_radius = .04
		a.prop(model,Vector3.DOWN*.61,Vector3(.67,.22,.67),a.INK,true)
		for s in [-1,1]:
			a.prop(model,Vector3(.435*s,-.504,0),Vector3(.27,.613,.224),col,false,true).rotation.z = s*.38
		model.rotation.z = -.52
	else:
		for x in [-.48,0,.48]:
			a.prop(model,Vector3(x,0,0),Vector3(.437,1.24,.437),"53ada0",true,false)
			a.prop(model,Vector3(x,-.497,0),Vector3(.474,.16,.474),a.INK,true)
			var tip = a.prop(model,Vector3(x,.854,0),Vector3(.4,.55,.4),"f7d28b",true,true)
			tip.mesh = tip.mesh.duplicate()
			tip.mesh.top_radius = .134
		model.rotation.z = -.32
	pads.append({"p":p,"kind":kind,"display":display,"model":model,"timer":0.})

func step(dt: float, active: bool):
	for pad in pads:
		pad.timer = maxf(0,pad.timer-dt)
		pad.display.visible = pad.timer<=0
		pad.model.rotation.y += dt*1.87
		pad.model.position.y = 1.88+.14*sin(pad.model.rotation.y*1.74)
		if not active or pad.timer>0:
			continue
		for t in game.trucks:
			if t.hp<=0 or t.tumble or t.point.distance_to(pad.p)>2.8 or t.position.y>2.5:
				continue
			if pad.kind==REPAIR:
				if t.hp>=100.:
					continue
				t.repair(HEAL)
				pad.timer = REPAIR_DELAY
			else:
				t.weapon = ROCKET if pad.kind==0 else GUN
				t.ammo = 3 if pad.kind==0 else 24
				t.reload = .14 if game.is_human(t) else .87
				pad.timer = 11.
			pad.display.hide()
			if t==game.player or t==game.player2:
				game.audio.effect("pickup")
			break
	if not active:
		return
	for i in range(shots.size()-1,-1,-1):
		var shot = shots[i]
		var node: Node3D = shot.node
		var p := Vector2(node.position.x,node.position.z)
		if shot.rocket and shot.target and shot.target.hp>0:
			var turn: float = shot.dir.angle_to(p.direction_to(shot.target.point))
			shot.dir = shot.dir.rotated(clampf(turn,-dt*1.6,dt*1.6))
			node.rotation.y = -shot.dir.angle()-PI/2
		var previous := node.position
		var next: Vector2 = p+shot.dir*dt*(35 if shot.rocket else 62)
		node.position.x = next.x
		node.position.z = next.y
		node.position.y = move_toward(node.position.y,3.97,dt*5)
		if shot.rocket:
			game.fx.puff(node.position,"fff3bf",.44)
		var hit: bool = game.arena.radial(next).length()>=game.arena.WALL_FACE or game.arena.sample(next)>node.position.y
		var target
		var closest := INF
		var contact := node.position
		for t in game.trucks:
			if t==shot.owner or t.point.distance_squared_to(next)>36:
				continue
			var at: Vector3 = t.shot_contact(previous,node.position)
			var distance := previous.distance_squared_to(at)
			if distance<closest:
				closest = distance
				target = t
				contact = at
		if target and target.hp>0:
			target.shove(shot.dir*(10.8 if shot.rocket else 1.7))
			target.damage(32 if shot.rocket else 4.25,shot.owner,-shot.dir,contact)
		if hit or target:
			game.fx.burst(contact,22 if shot.rocket else 5,shot.rocket)
			var surface := "boom" if shot.rocket else ("metal" if target else "wall")
			game.impact(Vector2(contact.x,contact.z),12 if shot.rocket else 3.4,surface)
			node.queue_free()
			shots.remove_at(i)

func aim(t):
	var best
	var cost := INF
	for other in game.trucks:
		if other==t or other.hp<=0:
			continue
		var diff: Vector2 = other.point-t.point
		var angle := absf(t.front().angle_to(diff))
		var score := angle*25+diff.length()
		if angle<.54 and score<cost:
			best = other
			cost = score
	return best

func fire(t):
	if t.hp<=0 or t.tumble or t.ammo<=0 or t.reload>0:
		return
	var rocket: bool = t.weapon==ROCKET
	t.reload = .72 if rocket else .103
	t.ammo -= 1
	var target = aim(t)
	var dir: Vector2 = t.front()
	if target:
		var lead: Vector2 = target.motion()*t.point.distance_to(target.point)/(35 if rocket else 62)
		dir = t.point.direction_to(target.point+lead.limit_length(5))
	var start: Vector2 = t.point+dir*4.14
	var p := Vector3(start.x,t.body.to_global(Vector3(0,4.54,-4.1)).y,start.y)
	var node = projectile(p,dir,rocket)
	sequence += 1
	shots.append({"id":sequence,"node":node,"dir":dir,"rocket":rocket,"owner":t,"target":target})
	game.fx.burst(p,4)
	game.audio.effect("rocket" if rocket else "burst",1. if game.is_human(t) else .32)


func projectile(p: Vector3, dir: Vector2, rocket: bool) -> Node3D:
	var node = game.arena.prop(self,p,Vector3(.42,.42,1.32) if rocket else Vector3(.129,.129,1.41),"f68d48" if rocket else "ffe6a3",false,true)
	node.rotation.y = -dir.angle()-PI/2
	return node
