extends SceneTree

# Constant-speed run down a flat lane. Any changes in displayed speed come
# from packet timing, not the truck. Each direction has independent jitter.
const DT := 1./60
const SPEED := 15.
const DELAYS := [3,4,6,3,4,5,4,7,5,4,3,4,4,5,4,6,4,3,5,7,4,5,4]
var failed := false

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func _initialize():
	await process_frame
	var games = []
	for slot in 2:
		var g = load("res://main.tscn").instantiate()
		g.viewport.own_world_3d = true
		root.add_child(g)
		g.set_physics_process(false)
		g.set_process(false)
		g.audio.muted = true
		g.online.phase = g.online.Phase.RACING
		g.online.slot = slot
		g.online.roster = 3
		g.online.map_id = g.Arena.Map.SWITCHYARD
		g.online.round_id = 1
		g._room_changed()
		g.arena.ramps.clear()
		for i in 2:
			var t = g.trucks[i]
			t.point = Vector2(-40,i*8)
			t.heading = PI/2
			t.recover()
			t.speed = SPEED
		games.append(g)
	var host = games[0]
	var guest = games[1]
	var gas: float = SPEED/host.player.top_speed
	var queue := []
	var error := Vector3.ZERO
	var worst := Vector3.ZERO
	var prev := Vector3.ZERO
	var stops := Vector3.ZERO
	var samples := 0
	var lag := 0.
	var last_spin: float = guest.player.spin
	var reverse_spin := 0
	for tick in 300:
		host.elapsed += DT
		host.online.ack[1] = maxi(host.online.ack[1],tick+1-DELAYS[tick%DELAYS.size()])
		for i in 2:
			host.trucks[i].drive(DT,gas,0.)
		# Drop one in 19 updates and leave a 100 ms gap halfway through.
		if tick%2==0 and tick%38!=12 and (tick<140 or tick>144):
			queue.append([tick+DELAYS[(tick/2+9)%DELAYS.size()],host.frames.pack(host)])
		for j in range(queue.size()-1,-1,-1):
			if queue[j][0]<=tick:
				guest.frames.receive(guest,queue.pop_at(j)[1])
		guest.controls.drive[0] = Vector2(0,gas)
		guest.online.sequence = tick+1
		guest.frames.step(guest,DT)
		guest._follow(DT)
		var pos := Vector3(guest.player.point.x,guest.trucks[0].point.x,guest.focus.x)
		if tick>=48:
			if angle_difference(last_spin,guest.player.spin)>0.:
				reverse_spin += 1
			var speed := (pos-prev)/DT
			var delta := (speed-Vector3.ONE*SPEED).abs()
			worst = worst.max(delta)
			error += delta*delta
			for axis in 3:
				if speed[axis]<.1:
					stops[axis] += 1
			lag = maxf(lag,host.player.point.x-pos.y)
			samples += 1
		last_spin = guest.player.spin
		prev = pos
		if tick%20==0:
			await process_frame
	var rms := Vector3(sqrt(error.x),sqrt(error.y),sqrt(error.z))/sqrt(samples)
	print("Guest, remote, camera | RMS speed error ",rms," m/s | worst ",worst," | stops ",stops," | max remote lag ",lag," m")
	check(rms.x<1. and rms.z<1. and stops.x==0,"Guest and camera keep moving through late acknowledgements")
	check(rms.y<2. and stops.y<=2 and lag<3.6,"Other trucks keep moving between uneven snapshots")
	check(reverse_spin==0,"Forward travel never reverses the guest's wheel spin")
	var remote = guest.trucks[0]
	var latest: float = guest.frames.target[guest.frames.HEADER+11]
	for tick in 40:
		guest.online.sequence += 1
		guest.frames.step(guest,DT)
	var stopped: Vector2 = remote.point
	guest.frames.step(guest,DT)
	check(remote.point==stopped and stopped.x-latest<=2.01,"Remote motion is bounded during an outage")
	host.elapsed += 41.*DT
	host.online.ack[1] = guest.online.sequence
	host.player.translate_flat(Vector2(-12,0))
	guest.frames.receive(guest,host.frames.pack(host))
	check(remote.point.is_equal_approx(host.player.point) and not guest.frames.prediction.stalled,"An outage resets the playback clock and prediction recovers")
	# Model sustained latency beyond the replay window. A slow but
	# advancing stream of acknowledgements must not freeze the driver.
	var moving := 0
	host.trucks[1].point = Vector2(-30,8)
	host.trucks[1].recover()
	host.trucks[1].speed = SPEED
	for tick in 125:
		host.elapsed += DT
		if tick>=26:
			host.trucks[1].drive(DT,gas,0.)
			host.online.ack[1] = guest.online.sequence-25
			if tick%2==0:
				guest.frames.receive(guest,host.frames.pack(host))
		guest.online.sequence += 1
		var previous: Vector2 = guest.player.point
		guest.frames.step(guest,DT)
		if tick>=65 and guest.player.point.x>previous.x:
			moving += 1
	check(moving==60 and guest.frames.prediction.history.size()<=21,"Steady high latency keeps moving with bounded input history")
	for g in games:
		g.queue_free()
	await process_frame
	quit(int(failed))
