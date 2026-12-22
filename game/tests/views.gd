extends SceneTree

func capture(title: String):
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var result := root.get_texture().get_image().save_png("/tmp/ws-"+title+".png")
	assert(result==OK)

func _initialize():
	seed(89)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await capture("ready")
	game.mode = game.Mode.FIGHT
	for i in 112:
		await physics_frame
	await capture("fight")
	game.set_physics_process(false)
	var player = game.player
	player.ammo = 3
	player.weapon = game.weapons.ROCKET
	player.hp = 58
	await capture("armed")
	player.inverted = true
	game.notice = 1.
	game.message = "VIPER WRECKED"
	game.audio.muted = true
	player.ammo = 24
	player.weapon = game.weapons.GUN
	player.hp = 21
	await capture("recover")
	player.inverted = false
	game.notice = 0
	game.audio.muted = false
	player.hp = 100
	player.point = Vector2(0,32.8)
	player.heading = 0
	player.recover()
	game._follow(1)
	await capture("edge")
	player.point = Vector2(0,10)
	player.heading = PI
	player.recover()
	player.damage(60,null,Vector2.LEFT)
	game._follow(1)
	await capture("damage")
	game.pause_match()
	await capture("paused")
	game.pause_match()
	game.mode = game.Mode.WIN
	game.player.kos = 2
	await capture("won")
	game.mode = game.Mode.LOSS
	await capture("lost")
	game.audio._exit_tree()
	quit()
