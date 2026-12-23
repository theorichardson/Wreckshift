extends SceneTree

const DT := 1./60
var failed := false

func check(condition: bool, description: String):
	if not condition:
		push_error(description)
		failed = true
	else:
		print("PASS   ",description)

func _initialize():
	seed(43)
	var game = load("res://main.tscn").instantiate()
	game.map_id = game.Arena.Map.BOWL # Fixed coordinates use the circular track.
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	var t = game.player
	var b = game.trucks[1]
	check(t.wheels.size()==4 and t.body.get_child_count()==14,"Blender rig and four independent wheels")
	t.point = Vector2(0,21)
	t.recover()
	for i in 70:
		t.drive(DT,1,0)
	check(t.speed>12 and t.suspension.pitch>.02,"Acceleration and rearward weight transfer")
	for i in 22:
		t.drive(DT,1,1)
	check(t.heading>.24 and t.suspension.roll>.04,"Right steer and outside spring load")
	for i in 100:
		t.drive(DT,-1,0)
	check(t.speed<0,"Brake through the reverse delay")
	t.heading = -PI*.25
	t.point = Vector2(18,12).rotated(-PI*.25)
	t.recover()
	t.speed = 18
	var peak := 0.
	var lifted := false
	for i in 132:
		t.drive(DT,1,0)
		lifted = lifted or t.suspension.contacts==0
		peak = maxf(peak,t.position.y)
	check(peak>2.25 and lifted and t.suspension.contacts>0,"Ramp launch, airborne phase and landing")
	t.point = Vector2.ZERO
	t.heading = 0
	t.recover()
	t.speed = 18
	for i in 105:
		t.drive(DT,1,1)
		if t.tumble:
			break
	check(not t.tumble,"Full throttle at full lock stays upright on level ground")
	t.point = Vector2.ZERO
	t.heading = 0
	t.steering = 0
	t.recover()
	t.speed = 18.5
	t.steering = 1
	t.shove(Vector2.RIGHT*16)
	for i in 60:
		t.drive(DT,1,1)
		if t.tumble:
			break
	check(t.tumble!=null,"A violent broadside still releases the rigid body")
	var rolled := false
	for i in 310:
		await physics_frame
		if not t.tumble:
			break
		t.drive(DT,0,0)
		if t.tumble and t.tumble.basis.y.y<0:
			rolled = true
	check(rolled and (t.inverted or not t.tumble),"Rolls past vertical and settles or lands")
	t.point = Vector2(0,7.5)
	t.heading = 0
	t.recover()
	check(t.suspension.contacts==4 and not t.tumble and not t.inverted,"Recovery returns to tire support")
	b.point = Vector2(0,1)
	b.heading = PI/2
	b.recover()
	var pre_ram: float = t.hp
	t.speed = 17
	game._collide(t,b,10)
	check(b.hp<70 and t.hp>pre_ram-10 and game.fx.scraps.size()>=2,"Bumper ram, asymmetric damage and detached panels")
	t.point = game.weapons.pads[0].p
	t.heading = 0
	t.recover()
	b.point = t.point+Vector2(0,-10)
	b.recover()
	game.weapons.step(DT,true)
	check(t.ammo==3 and t.weapon=="ROCKETS" and game.weapons.pads[0].timer>0,"Rocket pickup and respawn timer")
	var prior: float = b.hp
	t.reload = 0
	game.weapons.fire(t)
	for i in 20:
		game.weapons.step(DT,true)
	check(t.ammo==2 and b.hp<prior-30,"Rocket hits target")
	t.point = game.weapons.pads[1].p
	t.recover()
	b.point = t.point+Vector2(0,-10)
	b.recover()
	game.weapons.step(DT,true)
	check(t.ammo==24 and t.weapon=="AUTOCANNON","Autocannon pickup replaces rockets")
	for i in 90:
		t.drive(DT,0,0)
		game.weapons.fire(t)
		game.weapons.step(DT,true)
	check(b.hp==0 and t.kos==1 and not b.wheels[0].visible and b.lives==2 and game.alive==5,"Knockout costs a life and awards credit without eliminating the driver")
	game.mode = game.Mode.FIGHT
	game.pause_match()
	check(paused and game.mode==game.Mode.PAUSED,"Pause freezes physics")
	game.pause_match()
	# Set up the last life of every remaining opponent.
	game._respawn(b)
	for other in game.trucks:
		if other!=t and other.hp>0:
			other.lives = 1
			other.damage(100,t,Vector2.RIGHT)
	for i in 90:
		game._physics_process(DT)
	check(game.mode==game.Mode.WIN and t.kos==5,"Last truck standing")
	quit(1 if failed else 0)
