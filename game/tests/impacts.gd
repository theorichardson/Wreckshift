extends SceneTree

const DT := 1./60
var game
var failed := false

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func place(t, p: Vector2, yaw := 0., speed := 0.):
	game.elapsed += .3
	t.hp = 100
	t.point = p
	t.heading = yaw
	t.steering = 0
	t.recover()
	t.speed = speed

func _initialize():
	seed(20)
	game = load("res://main.tscn").instantiate()
	game.map_id = game.Arena.Map.BOWL # Fixed coordinates use the circular track.
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	var a = game.player
	var b = game.trucks[1]
	var c = game.trucks[2]
	place(a,Vector2(0,7.1),0,18)
	place(b,Vector2.ZERO,0,17)
	game._collide(a,b,10)
	check(a.hp==100 and b.hp==100 and a.speed<=b.speed,"Nearly matched speeds don't do ramming damage")
	check(a.point.y-b.point.y>=2*(a.Springs.HALF_BASE+a.Springs.RADIUS)-.001 and is_equal_approx(a.position.z,a.point.y),"Bumpers separate visibly on the contact tick")
	place(a,Vector2(0,7.1),0,16)
	place(b,Vector2.ZERO,PI,16)
	game._collide(a,b,10)
	check(a.hp<75 and absf(a.hp-b.hp)<.01 and a.speed<0 and b.speed<0,"Head-on collision crushes both noses and rebounds")
	check(not a.body.get_node("Ram").visible and a.body.get_node("Bumper").visible,"Front panel breaks before the rear")
	check(game.shake>.6 and game.jolt.length()>.1 and game.audio.duck>.5,"A heavy local impact kicks the camera and ducks the engine")
	var hp: float = a.hp
	game._collide(a,b,10)
	check(hp==a.hp,"Separating trucks don't take another hit")
	place(a,Vector2(2.45,6.5),0,16)
	place(b,Vector2.ZERO,PI*.5)
	var before: Vector2 = a.motion()+b.motion()
	game._collide(a,b,10)
	check(absf(b.yaw_kick)>1 and before.distance_to(a.motion()+b.motion())<.001,"Offset strike imparts spin and preserves linear momentum")
	place(a,Vector2(5.92,0),0,16)
	place(b,Vector2.ZERO)
	a.kick = Vector2(-1,0)
	game._collide(a,b,10)
	check(a.hp==100 and b.hp==100 and a.speed>15 and game.contacts.scrapes.has(10),"Fast sideswipe scrapes without full-speed damage")
	place(a,Vector2(6.4,0))
	a.steering = 1
	a._pose(DT,0,true)
	game._collide(a,b,10)
	check(a.point.x-b.point.x>6.40,"Steered front tread catches an adjacent truck")
	place(a,Vector2.ZERO)
	place(b,Vector2.ZERO)
	a.position.y = b.hull.high+.5
	a.hull.update(a)
	game._collide(a,b,10)
	check(a.point==b.point and b.hp==100,"A clear jump has no horizontal impact")
	a.suspension.contacts = 0
	a.suspension.velocity.x = -9
	a.position.y = b.hull.high-.12
	a.hull.update(a)
	game._collide(a,b,10)
	check(a.hull.low>=b.hull.high-.001 and b.hp<90 and a.suspension.velocity.x>0,"A falling truck hits the roof and rebounds")
	place(a,Vector2(0,-32),0,18)
	a.translate_flat(Vector2(0,-1.1))
	game.contacts.wall(game,a,-1)
	check(a.speed<0 and a.hp<90 and a.point.dot(Vector2.UP)+a.hull.extent(Vector2.UP)<=game.arena.WALL_FACE+.001,"Wall collision stops the bumper, recoils and damages")
	place(a,Vector2(0,-32))
	a.translate_flat(Vector2(0,-.8))
	place(b,Vector2(0,-25.2),0,15)
	place(c,Vector2(0,-18.3),0,18)
	game._solve_contacts()
	var gap_ab: float = b.point.y-a.point.y-b.hull.extent(Vector2.UP)-a.hull.extent(Vector2.DOWN)
	var gap_bc: float = c.point.y-b.point.y-c.hull.extent(Vector2.UP)-b.hull.extent(Vector2.DOWN)
	print("Pileup gaps in metres ",gap_ab," ",gap_bc)
	check(minf(gap_ab,gap_bc)>-.01 and -a.point.y+a.hull.extent(Vector2.UP)<game.arena.WALL_FACE+.001,"Pinned three-truck pileup clears to within one centimetre")
	place(a,Vector2(18,12).rotated(-PI*.25),-PI*.25,18)
	var bottom := INF
	for i in 145:
		a.drive(DT,1,0)
		if i>100:
			for wheel in a.wheels:
				bottom = minf(bottom,wheel.global_position.y-a.Springs.RADIUS)
	check(bottom>-.04 and a.hp<100 and a.hp>95,"Landing compresses suspension without burying tires or excessive damage")
	place(a,Vector2.ZERO)
	a.damage(100,null,Vector2.UP)
	check(game.arena.sample(a.point)>.7 and game.arena.sample(a.point)<a.Springs.RADIUS,"Crushed frame sits below the axles")
	for angle in [0.,PI/4,PI/2]:
		var forward := Vector2.UP.rotated(angle)
		place(b,-forward*9.,angle,11)
		var climb := 0.
		for i in 85:
			b.drive(DT,1,0)
			game._collide(a,b,10)
			climb = maxf(climb,b.suspension.previous[0])
		check(climb>.4 and b.point.dot(forward)>8. and b.hp==100 and not b.tumble,"Tires climb and clear a wreck at %d degrees"%roundi(rad_to_deg(angle)))
	for i in 130:
		game.fx.step(DT)
	var tires := 0
	for part in game.fx.scraps:
		tires += int(part[2])
	check(tires==0 and game.fx.scraps.size()>0,"Detached tires clear before respawn while panels linger")
	game._respawn(a)
	check(game.arena.sample(Vector2.ZERO)==0 and game.arena.wrecks.is_empty(),"Respawn clears frame support")
	var farthest := 0.
	for i in 40:
		var seam := Vector2.UP.rotated((i+.5)*TAU/40)
		place(c,seam*32,i*.29)
		c.translate_flat(seam*2.5)
		game.contacts.wall(game,c,-3)
		for offset in 2:
			var normal := Vector2.UP.rotated((i+offset)*TAU/40)
			farthest = maxf(farthest,c.point.dot(normal)+c.hull.extent(normal))
	check(farthest<=game.arena.WALL_FACE+.001,"Steep and shallow approaches stay inside all 40 wall seams")
	place(c,Vector2(10,0))
	c._release(0.)
	var start: Vector3 = c.tumble.position
	c.contact_push(Vector2(0,2),start,game.contacts.YAW_INERTIA)
	await physics_frame
	await physics_frame
	check(c.tumble.position.distance_to(start)<.3 and c.motion().length()<3,"Contact on the first rollover tick cannot launch the body across the arena")
	c.recover()
	var unique := {}
	for key in ["metal","land","crush","wall","scrape","thump","clatter"]:
		var samples: PackedByteArray = game.audio.clips[key].data
		var peak := 0
		for i in range(0,samples.size(),2):
			peak = maxi(peak,absi(samples.decode_s16(i)))
		if peak>3000:
			unique[hash(samples)] = true
	check(unique.size()==7,"Seven distinct non-silent contact layers")
	quit(1 if failed else 0)
