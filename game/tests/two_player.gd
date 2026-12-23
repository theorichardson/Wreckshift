extends SceneTree

const DT := 1./60
var failed := false

func check(ok: bool, description: String):
	if not ok:
		push_error(description)
		failed = true
	else:
		print("PASS   ",description)

func key(code: Key, pressed := true):
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(code: Key):
	key(code)
	key(code,false)

func _initialize():
	seed(49)
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	var a = game.player
	var b = game.trucks[1]
	check(not game.player2 and game.camera.projection==Camera3D.PROJECTION_PERSPECTIVE,"Default solo chase view")
	tap(KEY_2)
	check(game.player2==b and game.mode==game.Mode.READY and game.alive==5,"Select a second driver in the five-truck field")
	tap(KEY_1)
	check(not game.player2 and a.point==Vector2(0,25) and b.point==Vector2(-48,0),"Return to the original grid")
	tap(KEY_2)
	check(game.endless,"Two players default to unlimited lives")
	tap(KEY_L)
	check(not game.endless,"Select a three-life round")
	var view: Camera3D = game.camera
	check(view.projection==Camera3D.PROJECTION_ORTHOGONAL,"Shared arena camera")
	for window in [Vector2i(1280,720),Vector2i(680,900)]:
		root.size = window
		await process_frame
		var bounds := Rect2(Vector2.ZERO,Vector2(game.viewport.size)).grow(-3)
		var visible := true
		for i in 36:
			var edge: Vector2 = Vector2.UP.rotated(i*TAU/36)*game.arena.RADIUS
			for y in [0.,6.]:
				visible = visible and bounds.has_point(view.unproject_position(Vector3(edge.x,y,edge.y)))
		check(visible,"Entire bowl and truck roofs visible at %s"%window)
	key(KEY_SHIFT)
	game.controls.poll(true)
	check(game.controls.handbrake==[true,false],"Shift pulls P1's handbrake")
	key(KEY_SHIFT,false)
	key(KEY_SLASH)
	game.controls.poll(true)
	check(game.controls.handbrake==[false,true],"Slash pulls P2's handbrake independently")
	key(KEY_SLASH,false)
	key(KEY_UP)
	game._physics_process(DT)
	check(game.mode==game.Mode.FIGHT and b.speed>0 and a.speed==0,"Arrows start play without moving P1")
	tap(KEY_1)
	tap(KEY_L)
	check(not game.endless,"Life limit is locked during play")
	key(KEY_W)
	key(KEY_A)
	key(KEY_RIGHT)
	for i in 14:
		game._physics_process(DT)
	check(a.speed>0 and b.speed>0 and a.heading<0 and b.heading>0,"Simultaneous throttle and opposite steering")
	for code in [KEY_W,KEY_A,KEY_UP,KEY_RIGHT]:
		key(code,false)
	a.point = game.weapons.pads[0].p
	b.point = game.weapons.pads[1].p
	a.recover()
	b.recover()
	for i in 11:
		game._physics_process(DT)
	check(a.ammo==3 and b.ammo==24 and b.reload==0,"Both drivers can immediately use pickups")
	key(KEY_ENTER)
	game._physics_process(DT)
	key(KEY_ENTER,false)
	check(a.ammo==3 and b.ammo==23,"Enter fires only P2")
	key(KEY_SPACE)
	game._physics_process(DT)
	key(KEY_SPACE,false)
	check(a.ammo==2 and b.ammo==23,"Space fires only P1")
	a.inverted = true
	b.inverted = true
	tap(KEY_BACKSPACE)
	check(a.inverted and not b.inverted,"Backspace rights only P2")
	tap(KEY_R)
	check(not a.inverted,"R rights P1")
	for t in game.trucks:
		t.lives = 1
	a.damage(100,b,Vector2.RIGHT)
	game._physics_process(DT)
	check(game.end_delay==0 and b.kos==1,"P2 stays in the fight after wrecking P1")
	for t in game.trucks:
		if t.hp>0 and t!=b:
			t.damage(100,b,Vector2.RIGHT)
	for i in 90:
		game._physics_process(DT)
	check(game.mode==game.Mode.WIN and b.hp>0 and b.kos==4,"P2 wins as the last truck")
	tap(KEY_R)
	await scene_changed
	game = current_scene
	game.set_physics_process(false)
	check(game.player2 and game.alive==5 and game.mode==game.Mode.READY and game.player.lives==3 and game.player2.lives==3,"Rematch keeps two players and restores three lives")
	key(KEY_W)
	game._physics_process(DT)
	key(KEY_W,false)
	check(game.player.speed>0 and game.player2.speed==0,"W starts without AI or throttle on P2")
	game.player2.lives = 1
	game.player.lives = 1
	game.player2.damage(100,null,Vector2.UP)
	check(game.end_delay==0,"P1 stays in the fight after P2 is wrecked")
	game.player.damage(100,null,Vector2.UP)
	for i in 90:
		game._physics_process(DT)
	check(game.mode==game.Mode.LOSS,"Match ends when both drivers are wrecked")
	tap(KEY_1)
	await scene_changed
	game = current_scene
	game.set_physics_process(false)
	key(KEY_UP)
	game._physics_process(DT)
	key(KEY_UP,false)
	check(not game.player2 and game.player.speed>0,"Solo arrows still control P1 after mode change")
	quit(1 if failed else 0)
