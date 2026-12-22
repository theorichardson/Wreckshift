extends SceneTree

# Play the opening with actual key events, capture the approach and a collision.
func _initialize():
	seed(147)
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	# Let startup focus notifications finish before pressing the gas.
	for i in 15:
		await process_frame
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	Input.flush_buffered_events()
	for i in 182:
		await physics_frame
		if i in [57,80,96,105,117,145,180]:
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("/tmp/ws-charge-%d.png"%i)
	key.pressed = false
	Input.parse_input_event(key)
	print("Drive: ",game.elapsed," s, position ",game.player.point)
	var success: bool = game.elapsed>2 and game.player.point.y<15
	game.queue_free()
	for i in 10:
		await process_frame
	quit(0 if success else 1)
