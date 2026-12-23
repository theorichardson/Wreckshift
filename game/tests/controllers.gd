extends SceneTree

# Inject standard Godot joypad events using nonconsecutive device IDs.
const PAD_A := 5
const PAD_B := 8
const DT := 1./60
var failed := false

func check(ok: bool, description: String):
	if ok:
		print("PASS   ",description)
	else:
		failed = true
		push_error(description)

func axis(id: int, code: JoyAxis, value: float):
	var event := InputEventJoypadMotion.new()
	event.device = id
	event.axis = code
	event.axis_value = value
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func button(id: int, code: JoyButton, pressed: bool):
	var event := InputEventJoypadButton.new()
	event.device = id
	event.button_index = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func tap(id: int, code: JoyButton):
	button(id,code,true)
	button(id,code,false)

func _initialize():
	seed(17)
	change_scene_to_file("res://main.tscn")
	await scene_changed
	var game = current_scene
	game.set_physics_process(false)
	game._sync_pads([PAD_A,PAD_B])
	var menu = game.menu
	check(game.map_id==game.Arena.Map.DUSTWORKS and not game.player2 and menu.selected==menu.PLAY,"First launch is one press from solo Dustworks")
	axis(PAD_A,JOY_AXIS_LEFT_Y,.7)
	axis(PAD_A,JOY_AXIS_LEFT_Y,.99)
	axis(PAD_A,JOY_AXIS_LEFT_X,.8)
	check(menu.selected==menu.MODE and not game.player2,"One tilt moves one row without diagonal changes")
	axis(PAD_A,JOY_AXIS_LEFT_Y,0)
	axis(PAD_A,JOY_AXIS_LEFT_X,0)
	axis(PAD_A,JOY_AXIS_LEFT_X,-1)
	check(game.player2 and menu.selected==menu.MODE,"Stick changes mode and keeps focus")
	axis(PAD_A,JOY_AXIS_LEFT_X,0)
	tap(PAD_A,JOY_BUTTON_A)
	check(not game.player2 and game.mode==game.Mode.READY,"Confirm on an option changes it without starting")
	tap(PAD_A,JOY_BUTTON_DPAD_DOWN)
	tap(PAD_A,JOY_BUTTON_DPAD_RIGHT)
	check(game.map_id==game.Arena.Map.BOWL and game.weapons.pads.size()==14,"Map wraps with live preview")
	tap(PAD_A,JOY_BUTTON_DPAD_LEFT)
	tap(PAD_A,JOY_BUTTON_DPAD_DOWN)
	tap(PAD_A,JOY_BUTTON_DPAD_LEFT)
	check(game.player.car==2 and game.map_id==game.Arena.Map.DUSTWORKS,"Vehicle row cycles backwards")
	tap(PAD_A,JOY_BUTTON_RIGHT_SHOULDER)
	tap(PAD_A,JOY_BUTTON_B)
	check(game.player.car==0 and menu.selected==menu.PLAY,"R1 wraps to Outlaw and Back focuses Start")
	tap(PAD_A,JOY_BUTTON_DPAD_UP)
	tap(PAD_A,JOY_BUTTON_A)
	check(game.room.visible and game.online.map_id==game.Arena.Map.DUSTWORKS and game.online.phase==game.Session.Phase.OFF,"Open online with focus and no automatic connection")
	tap(PAD_A,JOY_BUTTON_DPAD_UP)
	var focus = root.gui_get_focus_owner()
	check(focus is Button and focus.text=="Back to title","Online navigation wraps to Back")
	tap(PAD_A,JOY_BUTTON_A)
	check(not game.room.visible and game.mode==game.Mode.READY,"Confirm exits online without starting the offline round")
	tap(PAD_A,JOY_BUTTON_A)
	# Exercise the real lobby UI without connecting to an external service.
	game.online.host("127.0.0.1")
	tap(PAD_A,JOY_BUTTON_DPAD_DOWN)
	tap(PAD_A,JOY_BUTTON_DPAD_RIGHT)
	tap(PAD_A,JOY_BUTTON_A)
	check(game.in_lobby and game.player.car==1 and root.gui_get_focus_owner().text=="Striker","Lobby refresh preserves the chosen vehicle button")
	tap(PAD_A,JOY_BUTTON_LEFT_SHOULDER)
	tap(PAD_A,JOY_BUTTON_DPAD_DOWN)
	tap(PAD_A,JOY_BUTTON_A)
	check(game.player.car==0 and game.map_id==game.Arena.Map.BOWL and root.gui_get_focus_owner().text=="Change map","Host changes vehicles and map without losing focus")
	tap(PAD_A,JOY_BUTTON_DPAD_DOWN)
	check(root.gui_get_focus_owner().text=="Close room","Skip disabled Start when waiting for a guest")
	tap(PAD_A,JOY_BUTTON_DPAD_UP)
	tap(PAD_A,JOY_BUTTON_A)
	tap(PAD_A,JOY_BUTTON_A)
	tap(PAD_A,JOY_BUTTON_B)
	axis(PAD_A,JOY_AXIS_TRIGGER_RIGHT,1)
	tap(PAD_A,JOY_BUTTON_B)
	game._physics_process(DT)
	check(not game.room.visible and game.mode==game.Mode.READY and game.map_id==game.Arena.Map.DUSTWORKS,"Holding the trigger while leaving online does not skip setup")
	axis(PAD_A,JOY_AXIS_TRIGGER_RIGHT,.04)
	axis(PAD_A,JOY_AXIS_LEFT_X,-.12)
	axis(PAD_B,JOY_AXIS_TRIGGER_RIGHT,1)
	game._physics_process(DT)
	check(game.mode==game.Mode.READY and game.controls.drive[0]==Vector2.ZERO,"Solo ignores stick drift, trigger noise and the second pad")
	axis(PAD_A,JOY_AXIS_TRIGGER_RIGHT,.53)
	axis(PAD_A,JOY_AXIS_LEFT_X,-.58)
	game._physics_process(DT)
	check(game.player.speed>0 and game.controls.drive[0].is_equal_approx(Vector2(-.5,.5)),"Partial R2 and stick deflection give proportional input")
	button(PAD_A,JOY_BUTTON_LEFT_SHOULDER,true)
	game._follow(1.)
	check(game.zoom>1.5,"L1 selects wide chase view")
	button(PAD_A,JOY_BUTTON_LEFT_SHOULDER,false)
	axis(PAD_A,JOY_AXIS_TRIGGER_RIGHT,0)
	axis(PAD_A,JOY_AXIS_LEFT_X,0)
	axis(PAD_B,JOY_AXIS_TRIGGER_RIGHT,0)
	tap(PAD_A,JOY_BUTTON_START)
	check(paused,"Options pauses")
	tap(PAD_A,JOY_BUTTON_DPAD_DOWN)
	tap(PAD_A,JOY_BUTTON_A)
	check(game.audio.muted and paused,"Sound row toggles audio while paused")
	tap(PAD_A,JOY_BUTTON_B)
	check(not paused and game.mode==game.Mode.FIGHT,"Back resumes without restarting")
	tap(PAD_A,JOY_BUTTON_START)
	tap(PAD_A,JOY_BUTTON_X)
	await scene_changed
	game = current_scene
	game.set_physics_process(false)
	game._sync_pads([PAD_A])
	tap(PAD_A,JOY_BUTTON_Y)
	check(game.player2 and not paused and game.mode==game.Mode.READY,"Square restarts and Triangle selects two players")
	tap(PAD_A,JOY_BUTTON_DPAD_UP)
	tap(PAD_A,JOY_BUTTON_DPAD_UP)
	tap(PAD_A,JOY_BUTTON_DPAD_RIGHT)
	tap(PAD_A,JOY_BUTTON_LEFT_SHOULDER)
	check(game.player.car==0 and game.player2.car==2,"P2 bumper changes only P2 even with the seat row selected")
	tap(PAD_A,JOY_BUTTON_RIGHT_SHOULDER)
	game._sync_pads([])
	game._sync_pads([PAD_B])
	check(game.controls.slot_for(PAD_B)==1 and not game.controls.has_pad(0),"A lone controller can select P2 and reconnect in that slot")
	var key := InputEventKey.new()
	key.keycode = KEY_W
	key.pressed = true
	Input.parse_input_event(key)
	axis(PAD_B,JOY_AXIS_TRIGGER_LEFT,1)
	game.controls.poll(true)
	check(game.controls.drive[0].y==1 and game.controls.drive[1].y==-1,"Keyboard P1 and controller P2 can drive in opposite directions")
	key = key.duplicate()
	key.pressed = false
	Input.parse_input_event(key)
	axis(PAD_B,JOY_AXIS_TRIGGER_LEFT,0)
	game._sync_pads([PAD_B,PAD_A])
	tap(PAD_B,JOY_BUTTON_DPAD_UP)
	tap(PAD_B,JOY_BUTTON_DPAD_UP)
	tap(PAD_B,JOY_BUTTON_DPAD_LEFT)
	check(game.controls.slot_for(PAD_B)==0 and game.controls.slot_for(PAD_A)==1,"D-pad swaps trucks without sharing input")
	tap(PAD_A,JOY_BUTTON_X)
	check(not game.endless and game.mode==game.Mode.READY,"P2 selects three lives with Square")
	tap(PAD_B,JOY_BUTTON_X)
	check(game.endless,"P1 selects unlimited lives with Square")
	tap(PAD_A,JOY_BUTTON_B)
	tap(PAD_A,JOY_BUTTON_DPAD_DOWN)
	tap(PAD_A,JOY_BUTTON_DPAD_DOWN)
	tap(PAD_A,JOY_BUTTON_DPAD_LEFT)
	check(game.map_id==game.Arena.Map.SWITCHYARD and game.player2 and game.controls.slot_for(PAD_A)==1 and game.mode==game.Mode.READY,"P2 previews Switchyard without changing trucks")
	tap(PAD_B,JOY_BUTTON_DPAD_LEFT)
	check(game.map_id==game.Arena.Map.BOWL and game.weapons.pads.size()==14,"P1 returns to Cinder Bowl")
	tap(PAD_B,JOY_BUTTON_DPAD_RIGHT)
	var a = game.player
	var b = game.player2
	axis(PAD_A,JOY_AXIS_TRIGGER_RIGHT,1)
	game._physics_process(DT)
	check(b.speed>0 and a.speed==0,"P2 starts independently")
	tap(PAD_A,JOY_BUTTON_DPAD_UP)
	check(game.map_id==game.Arena.Map.SWITCHYARD and game.mode==game.Mode.FIGHT,"Arena is locked during play")
	axis(PAD_B,JOY_AXIS_TRIGGER_RIGHT,1)
	axis(PAD_B,JOY_AXIS_LEFT_X,-1)
	axis(PAD_A,JOY_AXIS_LEFT_X,1)
	for i in 12:
		game._physics_process(DT)
	check(a.heading<0 and b.heading>0 and a.speed>0 and b.speed>0,"Two controllers accelerate and steer in opposite directions")
	for pad in [PAD_A,PAD_B]:
		axis(pad,JOY_AXIS_TRIGGER_RIGHT,0)
		axis(pad,JOY_AXIS_LEFT_X,0)
	for truck in [a,b]:
		truck.ammo = 3
		truck.weapon = game.weapons.ROCKET
	button(PAD_A,JOY_BUTTON_X,true)
	game.controls.poll(true)
	check(game.controls.handbrake==[false,true] and game.mode==game.Mode.FIGHT,"Square pulls only P2's handbrake during a round")
	button(PAD_A,JOY_BUTTON_X,false)
	button(PAD_A,JOY_BUTTON_RIGHT_SHOULDER,true)
	game._physics_process(DT)
	button(PAD_A,JOY_BUTTON_RIGHT_SHOULDER,false)
	check(a.ammo==3 and b.ammo==2,"R1 fires only P2")
	button(PAD_B,JOY_BUTTON_A,true)
	game._physics_process(DT)
	button(PAD_B,JOY_BUTTON_A,false)
	check(a.ammo==2 and b.ammo==2,"Cross fires only P1")
	a.inverted = true
	b.inverted = true
	tap(PAD_A,JOY_BUTTON_B)
	check(a.inverted and not b.inverted,"Circle flips only the assigned truck")
	tap(PAD_B,JOY_BUTTON_B)
	axis(PAD_A,JOY_AXIS_TRIGGER_LEFT,.53)
	for i in 34:
		game._physics_process(DT)
	check(a.speed==0 and b.speed<0 and b.speed>=-4.01,"L2 reverses P2 at partial speed")
	axis(PAD_A,JOY_AXIS_TRIGGER_LEFT,0)
	game._sync_pads([PAD_A])
	check(paused and game.disconnected==0 and game.controls.slot_for(PAD_A)==1,"Disconnect pauses without taking P2's pad")
	game._sync_pads([PAD_A,PAD_B])
	tap(PAD_A,JOY_BUTTON_START)
	check(not paused and game.controls.slot_for(PAD_B)==0 and game.disconnected<0,"Replacement controller fills vacant slot and Options resumes")
	tap(PAD_A,JOY_BUTTON_START)
	tap(PAD_B,JOY_BUTTON_X)
	await scene_changed
	game = current_scene
	game.set_physics_process(false)
	check(game.mode==game.Mode.READY and game.player2 and game.map_id==game.Arena.Map.SWITCHYARD and game.endless and game.arena.ramps.size()==6,"Square restarts unlimited Switchyard from pause")
	game._sync_pads([PAD_A])
	tap(PAD_A,JOY_BUTTON_Y)
	check(not game.endless and not game.player2 and game.controls.slot_for(PAD_A)==0,"Triangle returns to solo with the selecting controller")
	tap(PAD_A,JOY_BUTTON_A)
	check(game.mode==game.Mode.FIGHT,"Confirm starts the selected round")
	quit(1 if failed else 0)
