extends SceneTree
func _initialize():
	seed(812)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	game.mode=game.Mode.FIGHT
	for i in 5400:
		await physics_frame
		if i%240==0:
			var row := []
			for t in game.trucks:
				row.append([int(t.hp),int(t.speed),Vector2i(t.point),t.ammo,int(t.tumble_time)])
			print(i/60," ",row)
		if game.mode!=game.Mode.FIGHT:
			print(game.mode," end ",game.elapsed)
			break
	quit()
