extends RefCounted

# Corner coordinates: lateral position and distance forward of the chassis.
# Rest geometry of the rig in art/make_wreckshift.py, in metres.
const RADIUS := 1.67
const TREAD_WIDTH := 1.70
const HUB_EXTENT := 1.10
const HALF_TRACK := 1.90
const HALF_BASE := 1.89
const CORNERS = [Vector2(-HALF_TRACK,HALF_BASE), Vector2(HALF_TRACK,HALF_BASE),
	Vector2(-HALF_TRACK,-HALF_BASE), Vector2(HALF_TRACK,-HALF_BASE)]
const DROOP := .79
const BUMP := .64
const GRAVITY := 13.8
const G := 9.81
const RATE := 71.0
const DAMPING := 6.8
var heave := 0.0
var pitch := 0.0
var roll := 0.0
var velocity := Vector3.ZERO
var wheel_y := PackedFloat32Array([0,0,0,0])
var travel := PackedFloat32Array([0,0,0,0])
var previous := PackedFloat32Array([0,0,0,0])
var contacts := 4

func cross_load(lateral: float, lift := 0.0) -> float:
	var angle := atan(roll)+lift
	return G*sin(angle)+lateral*cos(angle)

func update(terrain, p: Vector2, f: Vector2, dt: float, acceleration: float, lateral: float, reset: bool):
	var side := -f.orthogonal()
	var ground := PackedFloat32Array()
	var height_sum := Vector3.ZERO
	for c: Vector2 in CORNERS:
		var axle := p+f*c.y+side*c.x
		# A rolling tire meets a step before the center of the hub reaches it.
		var y: float = terrain.sample(axle)
		y = maxf(y, maxf(terrain.sample(axle+f*.73),terrain.sample(axle-f*.73))-.168)
		ground.append(y)
		height_sum += Vector3(y,y/c.y,y/c.x)
	if reset:
		velocity = Vector3.ZERO
		heave = height_sum.x*.25
		pitch = height_sum.y*.25
		roll = height_sum.z*.25
		previous = ground.duplicate()
	var supported := false
	# Cap sustained weight transfer just below single-axle support.
	# Transient impulses can still pop the nose or unload an inside tire.
	var force := Vector3(-GRAVITY, clampf(acceleration*.46,-6.,5.85), 0)
	for i in 4:
		var c: Vector2 = CORNERS[i]
		var compression := ground[i]-(heave+pitch*c.y+roll*c.x)
		var corner_speed := velocity.x+velocity.y*c.y+velocity.z*c.x
		var closing := (ground[i]-previous[i])/dt-corner_speed
		if compression > -DROOP:
			supported = true
			var spring := GRAVITY+compression*RATE
			var damper := clampf(closing,-3.8,3.8)*DAMPING
			var stop := maxf(0,compression-BUMP)*465
			var load := clampf(spring+damper+stop,0,135)
			force += Vector3(1,c.y*.235,c.x*.22)*load*.25
	# The downhill springs carry more weight even when driving straight.
	# Limit the sprung moment below single-side support; excess tips the truck.
	if supported:
		force.z += clampf(cross_load(lateral)*.94,-5.25,5.25)
		# The anti-roll bar resists sustained lean once the inside springs extend.
		force.z -= (roll-clampf(roll,-.27,.27))*8.
	velocity += force*dt
	velocity.y *= exp(-dt*1.6)
	velocity.z *= exp(-dt*1.6)
	heave += velocity.x*dt
	pitch = clampf(pitch+velocity.y*dt,-1.05,1.05)
	roll = clampf(roll+velocity.z*dt,-1.05,1.05)
	# Once the shocks bottom out, the chassis has to carry the remaining
	# travel. Don't integrate the downward speed through the ground.
	var stop_height := -INF
	for i in 4:
		var c: Vector2 = CORNERS[i]
		stop_height = maxf(stop_height,ground[i]-pitch*c.y-roll*c.x-BUMP)
	if heave<stop_height:
		heave = stop_height
		# Let the big tires return part of the landing energy.
		if velocity.x<0:
			velocity.x = minf(3.6,-velocity.x*.36)
	# Do not store angular momentum against a travel stop.
	if absf(pitch)>=1.05:
		velocity.y = 0
	if absf(roll)>=1.05:
		velocity.z = 0
	previous = ground

func settle_wheels(lift: float):
	# The unloaded wheels follow the ground until the shocks top out.
	var rise := 2*HALF_TRACK*absf(sin(lift))
	contacts = 0
	for i in 4:
		var c: Vector2 = CORNERS[i]
		var anchor := heave+pitch*c.y+roll*c.x
		var compression := previous[i]-anchor-(rise if c.x*lift>0 else 0.0)
		if compression > -DROOP:
			contacts += 1
		travel[i] = clampf(compression,-DROOP,BUMP)
		wheel_y[i] = anchor+travel[i]+RADIUS
