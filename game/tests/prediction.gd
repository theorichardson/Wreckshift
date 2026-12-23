extends SceneTree

const DT := 1./60
var failed := false

func check(ok: bool, description: String):
	if not ok:
		failed = true
		push_error(description)
	else:
		print("PASS   ",description)

func _initialize():
	await process_frame
	var games = []
	for i in 2:
		var g = load("res://main.tscn").instantiate()
		g.viewport.own_world_3d = true
		root.add_child(g)
		g.set_physics_process(false)
		g.audio.muted = true
		g.hud.hide()
		g.online.phase = g.online.Phase.RACING
		g.online.slot = i
		g.online.roster = 3
		g.online.map_id = g.Arena.Map.BOWL # Keep the drift path clear of jumps.
		games.append(g)
	var host = games[0]
	var guest = games[1]
	for ticks in [0,5,7,10]:
		for phase in 2:
			for g in games:
				g.online.round_id += 1
				g.online._clear_input()
				g._room_changed()
			var driver = host.trucks[1]
			driver.speed = 12.
			var start: float = driver.heading
			var queue = []
			var delay = -1
			var path_error := 0.
			for step in 48:
				var i := step-24
				host.elapsed += DT
				host.online.ack[1] = maxi(0,step+1-ticks/2)
				driver.drive(DT,1.,1. if i>=ticks/2 else 0.,phase==1 and i>=ticks/2)
				if (step+phase)%2==0:
					queue.append([step+ticks-ticks/2,host.frames.pack(host)])
				guest.controls.drive[0] = Vector2(1 if i>=0 else 0,1)
				guest.controls.handbrake[0] = phase==1 and i>=0
				guest.online.sequence = step+1
				while not queue.is_empty() and queue.front()[0]<=step:
					guest.frames.receive(guest,queue.pop_front()[1])
				guest.frames.step(guest,DT)
				if i>=0 and delay<0 and absf(guest.player.heading-start)>.0002:
					delay = i
				if i>=0:
					path_error = maxf(path_error,driver.point.distance_to(guest.player.point))
			check(delay==0 and path_error<2., "Steering response %d ms with %d ms RTT, phase %d, max separation %.2f m"%[roundi(delay*DT*1000),roundi(ticks*DT*1000),phase,path_error])
			if phase==1:
				check(guest.player.slip<-.5 and not guest.fx.clouds.is_empty(),"Handbrake stays engaged through input replay")
			await process_frame
	for i in 40:
		guest.online.sequence += 1
		guest.frames.step(guest,DT)
	var last: Vector2 = guest.player.point
	guest.frames.step(guest,DT)
	check(guest.frames.prediction.stalled and guest.player.point==last,"Prediction freezes on a sustained outage")
	host.online.ack[1] = guest.online.sequence
	guest.frames.receive(guest,host.frames.pack(host))
	check(not guest.frames.prediction.stalled and guest.frames.prediction.history.is_empty(),"Host acknowledgements clear the backlog")
	for g in games:
		g.queue_free()
	await process_frame
	quit(int(failed))
