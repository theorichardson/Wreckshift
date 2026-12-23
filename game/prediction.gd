extends RefCounted

# Only the local guest replays inputs. Keep the host in charge of damage,
# pickups, contact impulses, rollovers and the outcome of the round.
const DT := 1./60
const LIMIT := 21 # Allow 350 ms for a burst of late acknowledgements.
const FIELDS := 20
var history: Array[Vector3] = [] # steer, throttle, handbrake
var latest := 0
var active := true
var offset := Vector2.ZERO
var yaw := 0.
var stalled := false
var last_ack := 0
var last_progress := 0
var correction_speed := Vector2.ZERO
var turn_speed := 0.

static func pack(t, ack: int) -> PackedFloat32Array:
	var s = t.suspension
	return PackedFloat32Array([ack,t.slip,t.kick.x,t.kick.y,t.yaw_kick,t.reverse_delay,
		t.lift_angle,t.lift_rate,t.acceleration,s.heave,s.pitch,s.roll,s.contacts,
		s.velocity.x,s.velocity.y,s.velocity.z,s.previous[0],s.previous[1],s.previous[2],s.previous[3]])

func _advance(t, command: Vector3, intermediate := false):
	t.drive(DT,command.y,command.x,command.z>0,true,intermediate)
	t.game.contacts.wall(t.game,t,0,true)

# Remove the presentation offset before the next simulation tick. Neither
# the error nor any interpolated remote state feeds back into the solver.
func _shift(t, delta: Vector2, angle: float):
	t.translate_flat(delta)
	t.heading += angle
	t.basis = Basis(Vector3.UP,-angle)*t.basis

func step(t, seq: int, axes: Vector2, handbrake: bool):
	latest = seq
	if not active:
		return
	var command := Vector3(axes.x,axes.y,int(handbrake))
	history.append(command)
	if history.size()>LIMIT:
		history.pop_front()
	stalled = latest-last_progress>LIMIT
	if stalled:
		return
	_shift(t,-offset,-yaw)
	_advance(t,command)
	# Filter the rate of correction, not the steering or throttle. A burst
	# of acknowledgements shouldn't move the chase camera back and forth.
	# Critically damped spring with a faster response for large impacts.
	var rate := lerpf(12.,29.,smoothstep(.45,1.8,offset.length()))
	var decay := exp(-rate*DT)
	var shift := (correction_speed+offset*rate)*DT
	var turn := (turn_speed+yaw*rate)*DT
	correction_speed = (correction_speed-shift*rate)*decay
	turn_speed = (turn_speed-turn*rate)*decay
	offset = (offset+shift)*decay
	yaw = (yaw+turn)*decay
	_shift(t,offset,yaw)

func correct(t, data: PackedFloat32Array, k: int, start: int, previous: Vector2, facing: float, snap: bool, enabled: bool):
	var was_active := active
	active = enabled
	offset = Vector2.ZERO
	yaw = 0
	# A steady but long round trip is different from an outage. Keep a
	# bounded window of inputs while the host is still acknowledging them.
	var ack := int(data[start])
	if ack>last_ack:
		last_progress = latest
		last_ack = ack
		stalled = false
	var pending := maxi(0,latest-ack)
	if not active or snap or not was_active:
		history.clear()
		correction_speed = Vector2.ZERO
		turn_speed = 0.
	while history.size()>pending:
		history.pop_front()
	if not active:
		return
	t.slip = data[start+1]
	t.kick = Vector2(data[start+2],data[start+3])
	t.yaw_kick = data[start+4]
	t.reverse_delay = data[start+5]
	t.lift_angle = data[start+6]
	t.lift_rate = data[start+7]
	t.acceleration = data[start+8]
	var s = t.suspension
	s.heave = data[start+9]
	s.pitch = data[start+10]
	s.roll = data[start+11]
	s.contacts = int(data[start+12])
	s.velocity = Vector3(data[start+13],data[start+14],data[start+15])
	s.previous = data.slice(start+16,start+20)
	for i in 4:
		s.wheel_y[i] = data[k+14+i]+s.heave
	# Rebuild from the last acknowledged state, even if an input packet
	# was dropped. Never simulate any pending input twice on that state.
	for i in history.size():
		_advance(t,history[i],i+1<history.size())
	if not snap and was_active and previous.distance_to(t.point)<4.:
		offset = previous-t.point
		yaw = angle_difference(t.heading,facing)
		_shift(t,offset,yaw)
	else:
		correction_speed = Vector2.ZERO
		turn_speed = 0.
