extends RefCounted

# Test the high shell and the running gear separately. A bumper can pass
# above a tire, without the empty space between them becoming a solid wall.
class Band:
	var outline := PackedVector2Array()
	var low := INF
	var high := -INF
	var origin: Vector2

	func reset(p: Vector2):
		origin = p
		outline.clear()
		low = INF
		high = -INF

	func include(p: Vector3):
		low = minf(low,p.y)
		high = maxf(high,p.y)
		outline.append(Vector2(p.x,p.z)-origin)

	func box(pose: Transform3D, bounds: AABB):
		for i in 8:
			include(pose*bounds.get_endpoint(i))

	func finish():
		outline = Geometry2D.convex_hull(outline)
		outline.resize(outline.size()-1)

	func extent(n: Vector2) -> float:
		var furthest := -INF
		for v in outline:
			furthest = maxf(furthest,v.dot(n))
		return furthest

	func face(n: Vector2, tangent: Vector2) -> Vector2:
		var limit := extent(n)-.045
		var span := Vector2(INF,-INF)
		for v in outline:
			if v.dot(n)>=limit:
				span.x = minf(span.x,v.dot(tangent))
				span.y = maxf(span.y,v.dot(tangent))
		return span

var shell := Band.new()
var tires := Band.new()
var bands := [shell,tires]
var low: float:
	get: return minf(shell.low,tires.low)
var high: float:
	get: return maxf(shell.high,tires.high)

func raise_by(height: float):
	for band in bands:
		band.low += height
		band.high += height

func extent(n: Vector2) -> float:
	return maxf(shell.extent(n),tires.extent(n))

func face(n: Vector2, tangent: Vector2) -> Vector2:
	var band := shell if shell.extent(n)>tires.extent(n) else tires
	return band.face(n,tangent)

func update(t):
	shell.reset(t.point)
	tires.reset(t.point)
	if t.hp<=0:
		var frame: MeshInstance3D = t.body.get_node("Frame")
		shell.box(frame.global_transform,frame.get_aabb())
		shell.finish()
		return
	for bounds in t.SHELL:
		shell.box(t.body.global_transform,bounds)
	for part in t.guards:
		if part.visible:
			shell.box(part.global_transform,part.get_aabb())
	shell.finish()
	# Axle direction follows steer, travel and roll independently of spin.
	for wheel in t.wheels:
		var axle: Vector3 = wheel.global_basis.x
		var along := Vector3.UP.cross(axle).normalized()
		if along.is_zero_approx():
			along = Vector3.FORWARD
		var radial := axle.cross(along)
		for side in [-1,1]:
			var hub: Vector3 = wheel.global_position+axle*side*t.Springs.TREAD_WIDTH*.5
			tires.include(wheel.global_position+axle*side*t.Springs.HUB_EXTENT)
			for i in 8:
				var angle := i*TAU/8
				tires.include(hub+t.Springs.RADIUS*(along*cos(angle)+radial*sin(angle)))
	tires.finish()
