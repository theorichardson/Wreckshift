extends RefCounted

# Stable IDs keep focus on the same option when adding a second driver.
enum { PLAY, MODE, MAP, CAR_ONE, CAR_TWO, LIVES, SEAT, ONLINE, RESUME, SOUND, SETUP }
var game
var selected := PLAY
var device := -1
var _stick_held := {}

func items() -> Array:
	if game.mode==game.Mode.PAUSED:
		return [RESUME,SOUND,SETUP] if game.paused_from==game.Mode.FIGHT else [RESUME,SOUND]
	if game.mode!=game.Mode.READY:
		return [SETUP]
	var options := [PLAY,MODE,MAP,CAR_ONE]
	if game.player2:
		options.append_array([CAR_TWO,LIVES])
		if game.controls.has_pad(0) or game.controls.has_pad(1):
			options.append(SEAT)
	options.append(ONLINE)
	return options

func pad() -> int:
	if game.controls.slot_for(device)>=0:
		return device
	return game.controls.devices[0] if game.controls.has_pad(0) else game.controls.devices[1]

func focus_default():
	selected = items()[0]

func adjust(item: int, step: int):
	match item:
		MODE:
			if game.player2 and pad()>=0:
				game.controls.choose(0,pad())
			game._select_mode(not game.two_player)
		MAP:
			game._switch_map(step)
		CAR_ONE,CAR_TWO:
			var slot := item-CAR_ONE
			game.choose_car(slot,game.local_cars[slot]+step)
		LIVES:
			game._toggle_lives()
		SEAT:
			game.controls.choose(1-game.controls.slot_for(pad()),pad())
		SOUND:
			game.audio.muted = not game.audio.muted

func activate(item: int):
	match item:
		PLAY: game.mode = game.Mode.FIGHT
		RESUME: game.pause_match()
		SETUP: game.restart()
		ONLINE: game.open_online()
		_: adjust(item,1)

# One step per stick tilt, including diagonal input. Re-arm near center
# so jitter around the activation threshold can't skip options.
func direction(event: InputEvent) -> Vector2i:
	if event is InputEventJoypadMotion:
		if event.axis not in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
			return Vector2i.ZERO
		var stick := Vector2(Input.get_joy_axis(event.device,JOY_AXIS_LEFT_X),Input.get_joy_axis(event.device,JOY_AXIS_LEFT_Y))
		if stick.length()<.32:
			_stick_held.erase(event.device)
		elif stick.length()>.62 and not _stick_held.has(event.device):
			_stick_held[event.device] = true
			if absf(stick.x)>absf(stick.y):
				return Vector2i(int(signf(stick.x)),0)
			return Vector2i(0,int(signf(stick.y)))
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_UP: return Vector2i.UP
			JOY_BUTTON_DPAD_DOWN: return Vector2i.DOWN
			JOY_BUTTON_DPAD_LEFT: return Vector2i.LEFT
			JOY_BUTTON_DPAD_RIGHT: return Vector2i.RIGHT
	return Vector2i.ZERO

func navigate(event: InputEvent, slot: int):
	var dir := direction(event)
	if dir==Vector2i.ZERO and not (event is InputEventJoypadButton and event.pressed):
		return
	device = event.device
	if dir.y:
		var options := items()
		selected = options[wrapi(options.find(selected)+dir.y,0,options.size())]
	elif dir.x:
		adjust(selected,dir.x)
	else:
		match event.button_index:
			JOY_BUTTON_A: activate(selected)
			JOY_BUTTON_B:
				if game.mode==game.Mode.PAUSED:
					game.pause_match()
				else:
					focus_default()
			JOY_BUTTON_START: game.pause_match()
			JOY_BUTTON_Y: adjust(MODE,1)
			JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER:
				adjust(CAR_ONE+slot,1 if event.button_index==JOY_BUTTON_RIGHT_SHOULDER else -1)
			JOY_BUTTON_X:
				if game.mode==game.Mode.READY:
					adjust(LIVES,1)
				else:
					game.restart()
