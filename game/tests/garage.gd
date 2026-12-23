extends SceneTree

var failed := false

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func tap(key: Key):
	for down in [true,false]:
		var event := InputEventKey.new()
		event.pressed = down
		event.keycode = key
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func _initialize():
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var g = current_scene
	g.set_physics_process(false)
	g.audio.muted = true
	tap(KEY_C)
	tap(KEY_2)
	tap(KEY_PERIOD)
	tap(KEY_PERIOD)
	var racer = g.player
	var tank = g.player2
	var pickup = g.trucks[4]
	check(racer.car==1 and tank.car==2 and pickup.car==0,"Independent car selection")
	for t in [racer,tank,pickup]:
		t.heading = 0
		t.recover()
		check(t.hull.shell.extent(Vector2.UP)>t.hull.tires.extent(Vector2.UP) and t.hull.shell.extent(Vector2.UP)<4.35,"Bumper leads tires within reach limit on "+g.Garage.NAMES[t.car])
		check(t.debris_body.get_child_count()==t.first_tire+4 and t.body.get_child_count()<=24,"Collider count and snapshot panel mask fit "+g.Garage.NAMES[t.car])
	check(racer.hull.high<pickup.hull.high and pickup.hull.high<tank.hull.high,"Canopy, cab and armored roof have distinct contact heights")
	check(racer.guards[0].get_aabb().size.x<pickup.guards[0].get_aabb().size.x and tank.guards[0].get_aabb().size.x>pickup.guards[0].get_aabb().size.x,"Wider ram comes with slower chassis")
	check(racer.top_speed>pickup.top_speed and pickup.top_speed>tank.top_speed,"Top speeds reflect chassis")
	check(racer.ram_loss(20.,0.,pickup,1.)>20 and tank.ram_loss(20.,0.,pickup,1.)<20,"Side armor offsets pace")
	tap(KEY_SPACE)
	tap(KEY_C)
	tap(KEY_PERIOD)
	tap(KEY_F)
	check(racer==g.player and tank==g.player2 and racer.active==0,"Round locks choices and starts with charging ultimates")
	for t in [racer,tank,pickup]:
		t.tick_ultimate(8.)
	tap(KEY_COMMA)
	tank.damage(12.,racer,Vector2.RIGHT)
	check(tank.hp==97 and tank.active>0 and racer.active==0,"P2 shield blocks three quarters of initial hit")
	tank.damage(20.,racer,Vector2.RIGHT)
	check(tank.hp==84 and tank.active==0,"Shield breaks at its total absorption limit")
	tap(KEY_F)
	check(racer.speed>racer.top_speed and racer.active>0,"Afterburn launches from rest")
	var first: float = pickup.ram_loss(20.,0.,racer,1.)
	var second: float = pickup.ram_loss(20.,0.,racer,1.)
	check(first==second+12. and racer.active==0,"Only one frontal ram per dash earns bonus damage")
	racer.speed = 0
	tap(KEY_F)
	check(racer.speed==0,"Cannot repeat on cooldown")
	racer.point = Vector2(7,0)
	tank.point = Vector2(21,0)
	pickup.point = Vector2.ZERO
	for t in [racer,tank,pickup]:
		t.recover()
	pickup.activate()
	check(racer.hp==90 and racer.motion().x>7 and tank.hp==84,"Shockwave damages and pushes only nearby opponents")
	racer.damage(100.,pickup,Vector2.LEFT)
	g._respawn(racer)
	check(racer.car==1 and racer.hp==100 and racer.cooldown>0 and racer.active==0,"Respawn preserves car and cooldown")
	tank.tick_ultimate(16.)
	tank.inverted = true
	tap(KEY_COMMA)
	check(tank.cooldown==0 and tank.active==0,"Overturned truck cannot spend charge")
	tank.inverted = false
	g.controls.sync([8,9],true)
	var button := InputEventJoypadButton.new()
	button.device = g.controls.devices[1]
	button.button_index = JOY_BUTTON_Y
	button.pressed = true
	g._input(button)
	check(tank.active>0 and racer.active==0,"Triangle activates assigned driver's ultimate")
	tank.tick_ultimate(2.)
	tank.damage(10.,pickup,Vector2.UP)
	check(tank.hp==74,"Unused protection expires")
	g.restart()
	await scene_changed
	g = current_scene
	check(g.player.car==1 and g.player2.car==2 and g.player.cooldown==8.,"Rematch restores chassis choices and resets timers")
	quit(int(failed))
