extends SceneTree

const DT := 1./60
var failed := false
var game

func check(ok: bool, description: String):
	if ok:
		print("PASS   ",description)
	else:
		failed = true
		push_error(description)

func step(frames: int):
	for i in frames:
		game._physics_process(DT)

func _initialize():
	seed(713)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	game._select_mode(true)
	game.mode = game.Mode.FIGHT
	for wave in 5:
		for t in game.trucks:
			t.damage(100,game.player if t!=game.player else game.player2,Vector2.UP)
		step(175)
		check(game.mode==game.Mode.FIGHT and game.end_delay==0 and game.alive==5 and game.arena.wrecks.size()==5,"All five trucks can be wrecked together in unlimited round %d"%(wave+1))
		step(7)
		await process_frame
		var restored: bool = game.arena.wrecks.is_empty()
		for t in game.trucks:
			restored = restored and t.hp==100 and t.respawn_time==0
		check(restored and game.player.kos==4*(wave+1) and game.player2.kos==wave+1,"All five return with scores intact after wreck %d"%(wave+1))
	game.queue_free()
	await process_frame
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game._toggle_lives()
	game.mode = game.Mode.FIGHT
	var a = game.player
	var b = game.player2
	var bot = game.trucks[2]
	a.weapon = game.weapons.ROCKET
	a.ammo = 3
	a.damage(100,b,Vector2.LEFT)
	b.damage(100,a,Vector2.RIGHT)
	bot.damage(100,a,Vector2.UP)
	check(a.lives==2 and b.lives==2 and bot.lives==2 and game.alive==5 and game.end_delay==0,"Simultaneous wrecks do not eliminate drivers with lives left")
	game.pause_match()
	step(100)
	check(a.respawn_time==a.RESPAWN_DELAY,"Pause freezes the countdown")
	game.pause_match()
	step(175)
	check(a.hp==0 and a.wreck_body and a.respawn_time>0 and game.mode==game.Mode.FIGHT,"Wreck stays until countdown finishes")
	step(6)
	await process_frame
	check(a.hp==100 and b.hp==100 and bot.hp==100 and not a.wreck_body and a.respawn_time==0,"Humans and AI return at full health")
	check(a.kos==2 and b.kos==1 and a.ammo==0 and not a.hitter and not a.inverted,"Keep scores, clear equipment and previous attacker")
	var intact := true
	for part in a.body.get_children():
		intact = intact and part.visible and part.material_override==a.finish
	for i in 4:
		intact = intact and a.wheels[i].visible and a.shocks[i].visible and not a.debris_body.get_child(i+a.SHELL.size()).disabled
	check(intact and a.debris_body.collision_layer==4,"Panels, guards, wheels and suspension restored")
	var clear := true
	for t in [a,b,bot]:
		for other in game.trucks:
			if t!=other and t.point.distance_to(other.point)<10:
				clear = false
		clear = clear and t.front().dot(-t.point.normalized())>.98 and t.suspension.contacts==4
	check(clear,"Separate flat starts facing into the arena")
	a.damage(100,null,Vector2.UP)
	b.damage(100,null,Vector2.UP)
	step(182)
	check(a.lives==1 and b.lives==1 and a.hp==100 and b.hp==100 and a.kos==2 and b.kos==1,"Both drivers return for the third life without stale KO credit")
	a.damage(100,b,Vector2.UP)
	check(a.lives==0 and a.respawn_time==0 and game.alive==4 and game.end_delay==0,"Third wreck eliminates only P1")
	b.damage(100,null,Vector2.UP)
	step(90)
	check(game.mode==game.Mode.LOSS and game.alive==3,"Both players exhausted their lives")
	game.queue_free()
	await process_frame
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	game.set_physics_process(false)
	game._select_mode(false)
	game.mode = game.Mode.FIGHT
	for life in [2,1,0]:
		for opponent in game.trucks:
			if opponent!=game.player and opponent.hp>0:
				opponent.damage(100,game.player,Vector2.LEFT)
		if life>0:
			step(182)
			check(game.mode==game.Mode.FIGHT and game.alive==5,"Round continues after rival knockout %d"%(3-life))
	step(90)
	check(game.mode==game.Mode.WIN and game.player.kos==12,"Solo victory requires eliminating all four rivals")
	quit(1 if failed else 0)
