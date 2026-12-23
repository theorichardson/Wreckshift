extends RefCounted

const Band = preload("res://footprint.gd").Band
const YAW_INERTIA := 5.55 # moment of inertia divided by mass, in m²
var hits := {}
var scrapes := {}
var max_depth := 0.

func wall(game, t, key: int, predicting := false):
	if t.hp<=0:
		return
	var radial: Vector2 = game.arena.radial(t.point)
	if t.tumble:
		if radial.length()>38 or t.position.y< -3:
			t.recover()
		return
	if radial.length()<30:
		return
	# Test the actual planes of the nearest arena sections, including the
	# adjoining panels when the front and rear wheels straddle a seam.
	var angle := TAU/40
	var section := roundi(Vector2.UP.angle_to(radial)/angle)
	# Resolve the facing panel before a tire at an adjacent seam
	# so a square impact does not get an artificial sideways kick.
	for offset in [0,-1,1]:
		var n := Vector2.UP.rotated((section+offset)*angle)
		var limit: float = game.arena.WALL_FACE+game.arena.run*absf(n.x)
		var depth: float = t.point.dot(n)+t.hull.extent(n)-limit
		if depth<=.0001:
			continue
		max_depth = maxf(max_depth,depth)
		t.translate_flat(-n*depth)
		if predicting:
			continue
		var span: Vector2 = t.hull.face(n,n.orthogonal())
		var p: Vector2 = t.point+n*t.hull.extent(n)+n.orthogonal()*(span.x+span.y)*.5
		_resolve(game,t,null,key,n,p,minf(1.62,t.position.y+1.54))

func pair(game, a, b, key: int):
	# Wrecks support tires through terrain sampling. Godot handles loose bodies.
	if a.hp<=0 or b.hp<=0 or (a.tumble and b.tumble):
		return
	var delta: Vector2 = b.point-a.point
	if delta.length_squared()>121 or a.hull.low>=b.hull.high or b.hull.low>=a.hull.high:
		return
	var shape_a: Band
	var shape_b: Band
	var depth := 0.
	var n := Vector2.ZERO
	# A single contact drives impulse, damage, sound and particles, even
	# when both sets of tires and the two bumpers are touching at once.
	for first: Band in a.hull.bands:
		for second: Band in b.hull.bands:
			if first.low>=second.high or second.low>=first.high:
				continue
			var hit := _penetration(first,second,delta)
			if hit.z<=depth:
				continue
			var axis := Vector2(hit.x,hit.y)
			# When accelerating the back of the shell dips into tire height.
			# Test clearance at the actual contact, not at the lowest corner.
			if (first==a.hull.tires)!=(second==b.hull.tires):
				var truck = b if first==a.hull.tires else a
				var tires := first if first==a.hull.tires else second
				var at := _point(first,second,a.point,b.point,axis)
				var local: Vector3 = truck.body.to_local(Vector3(at.x,tires.high,at.y))
				if truck.hp>0 and not truck.tumble and local.y<truck.shell[0].position.y:
					continue
			depth = hit.z
			n = axis
			shape_a = first
			shape_b = second
	if depth<=0:
		return
	var top = a if a.hull.low>b.hull.low else b
	var base = b if top==a else a
	var vertical: float = base.hull.high-top.hull.low
	if not top.tumble and top.hp>0 and vertical<depth and vertical<.6 and top.suspension.contacts==0:
		_roof(game,top,base,vertical)
		return
	max_depth = maxf(max_depth,depth)
	var fixed_a: bool = a.tumble!=null
	var fixed_b: bool = b.tumble!=null
	if not fixed_a:
		a.translate_flat(-n*depth*(1. if fixed_b else .5))
	if not fixed_b:
		b.translate_flat(n*depth*(1. if fixed_a else .5))
	var p := _point(shape_a,shape_b,a.point,b.point,n)
	var bottom := maxf(shape_a.low,shape_b.low)
	var ceiling := minf(shape_a.high,shape_b.high)
	var height := (bottom+ceiling)*.5
	if shape_a==a.hull.shell and shape_b==b.hull.shell:
		# Strike at the bumper rails, below the windows.
		height = clampf((a.body.global_position.y+b.body.global_position.y)*.5+4.1,bottom,ceiling)
	_resolve(game,a,b,key,n,p,height)

func _point(shape_a: Band, shape_b: Band, pa: Vector2, pb: Vector2, n: Vector2) -> Vector2:
	var tangent := n.orthogonal()
	var sa: Vector2 = shape_a.face(n,tangent)+Vector2.ONE*pa.dot(tangent)
	var sb: Vector2 = shape_b.face(-n,tangent)+Vector2.ONE*pb.dot(tangent)
	var across := .5*(maxf(sa.x,sb.x)+minf(sa.y,sb.y))
	return n*(pa.dot(n)+shape_a.extent(n))+tangent*across

# Separating axis test. XY is the contact normal and Z is overlap.
func _penetration(a: Band, b: Band, delta: Vector2) -> Vector3:
	var normal := Vector2.ZERO
	var depth := INF
	for band in [a,b]:
		var poly: PackedVector2Array = band.outline
		for i in poly.size():
			var edge := poly[i]-poly[i-1]
			if edge.length_squared()<.000001:
				continue
			var axis := edge.orthogonal().normalized()
			if band==b:
				axis = -axis
			var overlap := a.extent(axis)+b.extent(-axis)-delta.dot(axis)
			if overlap<=.0001:
				return Vector3.ZERO
			if overlap<depth:
				depth = overlap
				normal = axis
	return Vector3(normal.x,normal.y,depth)

func _roof(game, top, base, depth: float):
	var speed: float = -top.suspension.velocity.x
	top.suspension.heave += depth
	top.position.y += depth
	top.hull.raise_by(depth)
	top.suspension.velocity.x = maxf(0,speed*.24)
	if speed<2:
		return
	var p := Vector3(top.point.x,base.hull.high,top.point.y)
	var direction: Vector2 = base.point.direction_to(top.point)
	if base.hp>0:
		base.damage(maxf(0,speed*speed-9)*.26,top,direction,p)
		base.suspension.velocity.x -= speed*.32
	top.kick += direction*speed*.24
	game.crash(p,speed,"metal")

func _resolve(game, a, b, key: int, n: Vector2, p: Vector2, height: float):
	var at := Vector3(p.x,height,p.y)
	var ra: Vector2 = p-a.point
	var rb: Vector2 = p-b.point if b else Vector2.ZERO
	var relative: Vector2 = a.contact_velocity(at)
	if b:
		relative -= b.contact_velocity(at)
	var closing := relative.dot(n)
	var tangent := n.orthogonal()
	var slide := relative.dot(tangent)
	if closing<0:
		return
	# Equal masses. Contact leverage diverts some energy into spin. The
	# barrier has zero inverse mass and can't take momentum away by moving.
	var inverse_mass := 2. if b else 1.
	var k := inverse_mass+(ra.cross(n)**2+rb.cross(n)**2)/YAW_INERTIA
	var kt := inverse_mass+(ra.cross(tangent)**2+rb.cross(tangent)**2)/YAW_INERTIA
	var bounce := (.39 if b else .32)*smoothstep(.8,5,closing)
	var impulse := closing*(1+bounce)/k
	var friction := clampf(slide/kt,-.28*impulse,.28*impulse)
	var push := n*impulse+tangent*friction
	a.contact_push(-push,at,YAW_INERTIA)
	if b:
		b.contact_push(push,at,YAW_INERTIA)
	var strength := closing*sqrt(inverse_mass/k)
	if absf(slide)>3 and strength<5 and game.elapsed>=scrapes.get(key,0.):
		scrapes[key] = game.elapsed+.145
		game.scrape(at,absf(slide))
	if strength<1.3 or game.elapsed<hits.get(key,0.):
		return
	hits[key] = game.elapsed+.16
	# Only normal kinetic energy left after the bumper's soft travel
	# crushes panels. A square frontal ram protects the attacking truck.
	var energy := maxf(0,strength*strength-3.6*3.6)
	if b:
		var nose_a := _armor(a,n)
		var nose_b := _armor(b,-n)
		var loss := minf(42,energy*.121)
		var damage_a: float = a.ram_loss(loss,nose_a,b,nose_b)
		var damage_b: float = b.ram_loss(loss,nose_b,a,nose_a)
		a.damage(damage_a,b,n,at)
		b.damage(damage_b,a,-n,at)
		if not game.is_human(a) and nose_a>.5 and strength>4:
			a.backing = .92
		if not game.is_human(b) and nose_b>.5 and strength>4:
			b.backing = .92
	else:
		a.damage(maxf(0,energy-23)*.055,null,n,at)
	game.crash(at,strength,"wall" if key<0 else "metal")

func _armor(t, direction: Vector2) -> float:
	return 0. if t.tumble else smoothstep(.54,.94,t.front().dot(direction))
