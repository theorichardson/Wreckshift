extends SceneTree

# Rotate the chassis through all five grid positions on each map. Every driver
# uses the same bot logic, pickup delay and live physics as in a normal match.
func _initialize():
	await process_frame
	var args := OS.get_cmdline_user_args()
	var start := int(args[0]) if args.size() else 0
	var count := int(args[1]) if args.size()>1 else 9
	for match_id in range(start,start+count):
		var g = load("res://tests/bot_match.gd").new()
		g.map_id = (match_id/3)%g.Arena.TITLES.size()
		root.add_child(g)
		g.set_process(false)
		g.audio.muted = true
		for i in 5:
			g._swap_car(i,(i+match_id)%3)
		seed(78+match_id/3)
		g.mode = g.Mode.FIGHT
		while g.mode==g.Mode.FIGHT and g.elapsed<120:
			await physics_frame
		for t in g.trucks:
			var health := maxf(0,(t.lives-1)*100.+(t.hp if t.hp>0 else 100.))
			print("SCORE ",match_id," ",t.car," ",t.kos," ",roundi(health)," ",int(t.lives>0))
		g.queue_free()
		await process_frame
	quit()
