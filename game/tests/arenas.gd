extends SceneTree

const DT := 1./60
var failed := false
var game

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func tap(code: Key):
	for pressed in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _initialize():
	seed(517)
	change_scene_to_file("res://main.tscn")
	await scene_changed
	game = current_scene
	game.set_physics_process(false)
	check(game.map_id==game.Arena.Map.DUSTWORKS and game.arena.title=="Dustworks" and not game.player2,"Launch solo on Dustworks")
	tap(KEY_Q)
	check(game.map_id==game.Arena.Map.SWITCHYARD and not game.player2 and game.weapons.pads.size()==18,"Choose Switchyard in solo")
	tap(KEY_2)
	check(game.map_id==game.Arena.Map.SWITCHYARD and game.player2 and game.player.point==Vector2(-6,24),"Changing modes keeps the map")
	var arena = game.arena
	var t = game.player
	t.point = Vector2(46,9)
	t.heading = PI/2
	t.recover()
	check(t.point.is_equal_approx(Vector2(46,9)),"Recovery preserves position beyond the old bowl")
	t.weapon = game.weapons.GUN
	t.ammo = 1
	game.weapons.fire(t)
	game.weapons.step(DT,true)
	check(game.weapons.shots.size()==1,"Shots travel beyond the old boundary")
	for i in 15:
		game.weapons.step(DT,true)
	check(game.weapons.shots.is_empty(),"Shots stop at the new wall")
	for id in [arena.Map.SWITCHYARD,arena.Map.BOWL,arena.Map.DUSTWORKS]:
		if id!=arena.Map.SWITCHYARD:
			tap(KEY_Q)
		check(game.map_id==id and game.player2 and arena.ramps.size()==[4,6,10][id],"Layout and jumps on "+arena.title)
		await check_bounds(arena,t)
		var flat := true
		for spot in arena.starts:
			t.point = spot
			t.heading = Vector2.UP.angle_to(-spot)
			t.recover()
			for height in t.suspension.previous:
				flat = flat and height==0.
			for pad in game.weapons.pads:
				flat = flat and spot.distance_to(pad.p)>2.8 and arena.sample(pad.p)==0.
		check(flat,"All respawns and pickups clear the jumps on "+arena.title)
		var center: Vector2 = arena.ramps[1]
		var launches := 0
		for i in 32:
			t.heading = i*TAU/32
			t.point = center-t.front()*12.
			t.recover()
			t.speed = 18.
			var air := 0
			for j in 90:
				t.drive(DT,1,0)
				if t.suspension.contacts==0:
					air += 1
			if air>10 and (t.point-center).dot(t.front())>6 and not t.tumble:
				launches += 1
		check(launches==32,"Launch from all 32 approach angles on "+arena.title)
	check(arena.run>arena.PANEL*8 and arena.barrels.size()==16 and game.weapons.pads.size()==24,"Dustworks has extended straights, breakaway drums and extra pads")
	tap(KEY_E)
	check(game.map_id==arena.Map.BOWL and not arena.run and arena.barrels.is_empty(),"Forward wraps to Cinder Bowl and clears props")
	quit(1 if failed else 0)

func check_bounds(arena,t):
	for window in [Vector2i(1280,720),Vector2i(680,900)]:
		root.size = window
		await process_frame
		var bounds := Rect2(Vector2.ZERO,Vector2(game.viewport.size)).grow(-3)
		var visible := true
		for i in 80:
			var n := Vector2.UP.rotated(i*TAU/80)
			var edge: Vector2 = n*arena.RADIUS+Vector2.RIGHT*signf(n.x)*arena.run
			for y in [0.,6.]:
				visible = visible and bounds.has_point(game.camera.unproject_position(Vector3(edge.x,y,edge.y)))
		check(visible,"Both ends and roofs fit the shared view on %s at %s"%[arena.title,window])
	var worst := 0.
	for i in 80:
		var n := Vector2.UP.rotated(i*TAU/80)
		var origin: Vector2 = Vector2.RIGHT*signf(n.x)*arena.run
		t.point = origin+n*31.
		t.heading = i*.37
		t.recover()
		t.translate_flat(n*3.)
		game.contacts.wall(game,t,-1)
		for j in 40:
			var normal := Vector2.UP.rotated(j*TAU/40)
			var gap: float = t.point.dot(normal)+t.hull.extent(normal)-arena.WALL_FACE-absf(normal.x)*arena.run
			worst = maxf(worst,gap)
	check(worst<.001,"Straights and curved walls contain the whole truck on "+arena.title)
