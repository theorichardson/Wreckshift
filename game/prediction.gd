extends RefCounted

# Only the local guest replays inputs. Keep the host in charge of damage,
# pickups, contact impulses, rollovers and the outcome of the round.
const DT := 1./60
const LIMIT := 15 # Bound speculative driving to a quarter second.
const FIELDS := 20
var history: Array[Vector2] = []
var latest := 0
var active := true
var offset := Vector2.ZERO
var yaw := 0.
var stalled := false

static func pack(t, ack: int) -> PackedFloat32Array:
	var s = t.suspension
	return PackedFloat32Array([ack,t.slip,t.kick.x,t.kick.y,t.yaw_kick,t.reverse_delay,
		t.lift_angle,t.lift_rate,t.acceleration,s.heave,s.pitch,s.roll,s.contacts,
		s.velocity.x,s.velocity.y,s.velocity.z,s.previous[0],s.previous[1],s.previous[2],s.previous[3]])

func _advance(t, axes: Vector2):
	t.drive(DT,axes.y,axes.x,true)
	t.game.contacts.wall(t.game,t,0,true)

# Remove the presentation offset before the next simulation tick. Neither
# the error nor any interpolated remote state feeds back into the solver.
func _shift(t, delta: Vector2, angle: float):
	t.translate_flat(delta)
	t.heading += angle
	t.basis = Basis(Vector3.UP,-angle)*t.basis

func step(t, seq: int, axes: Vector2):
	latest = seq
	if not active or stalled:
		return
	if history.size()>=LIMIT:
		stalled = true
		return
	history.append(axes)
	_shift(t,-offset,-yaw)
	_advance(t,axes)
	offset *= .72
	yaw *= .72
	_shift(t,offset,yaw)

func correct(t, data: PackedFloat32Array, k: int, start: int, previous: Vector2, facing: float, snap: bool, enabled: bool):
	var was_active := active
	active = enabled
	offset = Vector2.ZERO
	yaw = 0
	var pending := maxi(0,latest-int(data[start]))
	if not active or snap or not was_active:
		history.clear()
	while history.size()>pending:
		history.pop_front()
	stalled = pending>=LIMIT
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
	for axes in history:
		_advance(t,axes)
	if not snap and was_active and previous.distance_to(t.point)<2.5:
		offset = previous-t.point
		yaw = angle_difference(t.heading,facing)
		_shift(t,offset,yaw)
