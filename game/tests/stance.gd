extends SceneTree

const DT := 1./60
var failed := false

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func _initialize():
	var game = load("res://main.tscn").instantiate()
	game.map_id = game.Arena.Map.BOWL # Fixed coordinates use the circular track.
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	var t = game.player
	var tire: AABB = t.wheels[0].get_aabb()
	check(tire.size.y>3.2 and absf(tire.size.y*.5-t.Springs.RADIUS)<.02,"Visible tire matches enlarged rolling radius")
	check(t.hull.high>5.5 and t.body.get_node("Roof").get_aabb().size.x<2.3,"Compact cab rides high above the tires")
	var grounded := true
	for i in 4:
		var wheel: Vector3 = t.wheels[i].position
		var shape = t.debris_body.get_child(i+t.first_tire)
		grounded = grounded and absf(wheel.y-t.Springs.RADIUS)<.01 and shape.global_position.distance_to(t.wheels[i].global_position)<.001
	check(grounded,"All four hubs and collision cylinders align on level dirt")
	game.mode = game.Mode.FIGHT
	game._follow(1.)
	check(game.camera.position.distance_to(t.position)>28 and game.camera.fov>=54,"Race camera pulls back for a wider field of view")
	t.point = Vector2(0,31.6)
	t.recover()
	game._follow(1.)
	var clear := true
	for wheel in t.wheels:
		clear = clear and -game.camera.to_local(wheel.global_position).z>game.camera.near+t.Springs.RADIUS
	check(clear and not game.arena.gates.values()[4].visible,"Near gate clears the view while the whole truck stays in frame")
	t.point = Vector2.ZERO
	t.recover()
	t.speed = 18
	for i in 54:
		t.drive(DT,1,1)
	check(t.suspension.contacts==4 and t.suspension.roll>.07,"Tall shell leans at full lock without losing tire contact")
	t.steering = 0
	t.point = Vector2.ZERO
	t.heading = 0
	t.recover()
	t.shove(Vector2.RIGHT*11)
	for i in 24:
		t.drive(DT,0,0)
	check(t.suspension.contacts==2 and absf(t.hull.low)<.01,"Outside tire shoulders stay on the clay during a two-wheel save")
	for i in 90:
		t.drive(DT,0,0)
	check(not t.tumble and t.lift_angle==0 and t.suspension.contacts==4,"A glancing blow rocks back onto all four wheels")
	var pitch := []
	for gas in [-1,0,1]:
		t.point = Vector2(18,12).rotated(-PI*.25)
		t.heading = -PI*.25
		t.recover()
		t.speed = 18.
		for i in 105:
			t.drive(DT,gas if i>55 else 1,0)
		pitch.append(t.suspension.pitch)
	check(pitch[0]+.07<pitch[1] and pitch[1]+.07<pitch[2],"Brake, coast and throttle give distinct airborne attitudes")
	var compression := 0.
	var rebound := 0.
	for i in 52:
		t.drive(DT,1,0)
		compression = minf(compression,t.suspension.heave)
		if compression<-.15:
			rebound = maxf(rebound,t.suspension.heave)
	check(compression<-.15 and rebound>.12,"Long springs compress on landing and visibly rebound")
	quit(1 if failed else 0)
