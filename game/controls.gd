extends RefCounted

# Device IDs are not necessarily consecutive. Keep each driver's assignment
# across scene reloads, even if the other controller disconnects.
static var devices: Array[int] = [-1,-1]
static var preferred_slot := 0
var drive := [Vector2.ZERO,Vector2.ZERO] # x is steering, y is throttle
var fire := [false,false]

func sync(connected: Array, shared: bool):
	if not shared:
		preferred_slot = 0
	for slot in 2:
		if devices[slot] not in connected:
			devices[slot] = -1
	for id in connected:
		if id not in devices and -1 in devices:
			var slot := preferred_slot if devices[preferred_slot]<0 else 1-preferred_slot
			devices[slot] = id
	if not shared and devices[0]<0:
		devices.reverse()

func slot_for(device: int) -> int:
	return devices.find(device) if device>=0 else -1

func choose(slot: int, device: int):
	if slot_for(device)>=0 and devices[slot]!=device:
		devices.reverse()
	# A lone controller can belong to P2 alongside WASD. Remember that
	# choice if the controller goes to sleep and reconnects under a new ID.
	preferred_slot = slot if -1 in devices else 0

func has_pad(slot: int) -> bool:
	return devices[slot]>=0

func pressed(slot: int, button: JoyButton) -> bool:
	return has_pad(slot) and Input.is_joy_button_pressed(devices[slot],button)

func _axis(slot: int, axis: JoyAxis, deadzone: float) -> float:
	var raw := Input.get_joy_axis(devices[slot],axis)
	return signf(raw)*clampf((absf(raw)-deadzone)/(1.-deadzone),0.,1.)

func poll(shared: bool):
	var up := Input.is_key_pressed(KEY_UP)
	var down := Input.is_key_pressed(KEY_DOWN)
	var right := Input.is_key_pressed(KEY_RIGHT)
	var left := Input.is_key_pressed(KEY_LEFT)
	var forward := Input.is_key_pressed(KEY_W) or (not shared and up)
	var reverse := Input.is_key_pressed(KEY_S) or (not shared and down)
	var turn_right := Input.is_key_pressed(KEY_D) or (not shared and right)
	var turn_left := Input.is_key_pressed(KEY_A) or (not shared and left)
	drive[0] = Vector2(int(turn_right)-int(turn_left),int(forward)-int(reverse))
	drive[1] = Vector2(int(right)-int(left),int(up)-int(down)) if shared else Vector2.ZERO
	fire[0] = Input.is_key_pressed(KEY_SPACE)
	fire[1] = shared and Input.is_key_pressed(KEY_ENTER)
	for slot in (2 if shared else 1):
		if not has_pad(slot):
			continue
		if drive[slot].x==0:
			drive[slot].x = _axis(slot,JOY_AXIS_LEFT_X,.16)
		if drive[slot].y==0:
			var throttle := maxf(0.,_axis(slot,JOY_AXIS_TRIGGER_RIGHT,.06))
			var brake := maxf(0.,_axis(slot,JOY_AXIS_TRIGGER_LEFT,.06))
			drive[slot].y = throttle-brake
		fire[slot] = fire[slot] or pressed(slot,JOY_BUTTON_A) or pressed(slot,JOY_BUTTON_RIGHT_SHOULDER)
