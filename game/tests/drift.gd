extends SceneTree

const DT := 1./60
var failed := false

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func _initialize():
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	game._switch_map(game.Arena.Map.DUSTWORKS-game.map_id)
	var t = game.player
	var fx = game.fx
	var normal := 0.
	for brake in [false,true]:
		t.point = Vector2(-16,25)
		t.heading = PI/2
		t.steering = 0
		t.recover()
		t.speed = 18.
		for i in 44:
			t.drive(DT,1.,-1.,brake)
			game._trail(t)
			fx.step(DT)
		if not brake:
			normal = t.slip
			check(fx.clouds.is_empty(),"Ordinary cornering leaves tread without a drift cloud")
	check(t.slip>.65 and t.slip>normal*2 and t.speed>12 and t.speed<18 and not t.tumble,"Rear breaks loose at speed without rolling the truck")
	check(fx.dust.visible_instance_count>12,"Grounded rear wheels throw sustained dirt")
	var count: int = fx.clouds.size()
	t.suspension.travel.fill(-t.Springs.DROOP)
	t.last_track.fill(Vector2.INF)
	game._trail(t)
	check(fx.clouds.size()==count,"No spray from tires off the ground")
	t.suspension.settle_wheels(0.)
	for i in 24:
		t.drive(DT,1,0)
	check(absf(t.slip)<.1 and t.speed>17,"Release restores grip and acceleration")
	for i in 70:
		fx.step(DT)
	check(fx.clouds.is_empty() and fx.dust.visible_instance_count==0,"Dust clears after the slide")
	t.point = Vector2.ZERO
	t.heading = 0
	t.recover()
	t.speed = 12.
	for i in 80:
		t.drive(DT,0,0,true)
	check(t.speed==0 and t.slip==0,"Handbrake stops without entering reverse")
	var pad = game.weapons.pads[-1]
	t.point = pad.p
	t.recover()
	t.ammo = 7
	t.weapon = game.weapons.GUN
	t.reload = .6
	game.weapons.step(DT,true)
	check(pad.timer==0 and pad.display.visible,"A full-health truck leaves repairs for others")
	t.damage(59,null,Vector2.LEFT)
	game.weapons.step(DT,true)
	check(t.hp==76 and pad.timer==18 and not pad.display.visible,"First repair restores 35 and starts cooldown")
	check(t.ammo==7 and t.weapon==game.weapons.GUN and t.reload==.6,"Repair preserves weapon, ammo and reload")
	game.weapons.step(17.9,true)
	check(t.hp==76 and pad.timer>0,"No second pickup during cooldown")
	game.weapons.step(.11,true)
	var intact := true
	for part in t.body.get_children():
		intact = intact and part.visible
	for i in t.guards.size():
		intact = intact and not t.debris_body.get_child(t.shell.size()+i).disabled
	check(t.hp==100 and intact and pad.timer==18,"Respawned repair caps health, restores panels and re-enables guards")
	quit(int(failed))
