extends RefCounted

enum Car { OUTLAW, STRIKER, BASTION }
const NAMES := ["Outlaw","Striker","Bastion"]
const RIGS := [preload("res://Brawler.glb"),preload("res://Striker.glb"),preload("res://Bastion.glb")]
const STYLE := ["Pickup   /   Balanced handling","Wedge   /   Fast, light armor","Hauler   /   Tough, wide turns"]
const ULT := ["Shockwave","Afterburn","Fortify"]
const SHIELD := 16.
const TIP := ["Damage and push back nearby rivals","Dash and boost your first ram","Block up to 16 damage for 2s"]
const SPEED := [18.5,20.,17.3]
const ACCEL := [12.8,13.7,11.9]
const TURN := [1.,1.06,.94]
# Scale damage to exposed sides and rear. Equal nose armor keeps head-ons risky.
const EXPOSED := [1.,1.07,.94]
const RECHARGE := 16.
const DURATION := [.55,.9,2.]
const RADIUS := 12.
# Permanent lower body and cabin. Breakable contact rails use their mesh bounds.
const SHELLS := [
	[AABB(Vector3(-1.32,3.48,-3.81),Vector3(2.64,1.12,7.62)),
	 AABB(Vector3(-1.11,4.56,-1.18),Vector3(2.22,1.06,2.02))],
	[AABB(Vector3(-1.16,3.49,-3.69),Vector3(2.32,.86,7.24)),
	 AABB(Vector3(-.86,4.32,-1.32),Vector3(1.72,.79,2.84))],
	[AABB(Vector3(-1.66,3.49,-3.56),Vector3(3.32,1.88,7.03)),
	 AABB(Vector3(-1.51,5.31,-3.23),Vector3(3.02,.98,3.01))]
]

static func bot_ready(t, distance: float, angle: float) -> bool:
	match t.car:
		Car.OUTLAW:
			return distance<9.5
		Car.STRIKER:
			return distance>9 and distance<21 and absf(angle)<.19 and t.speed>4
		Car.BASTION:
			return distance<12 and t.motion().distance_to(t.target.motion())>9
	return false
