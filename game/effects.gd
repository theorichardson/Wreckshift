extends Node3D

const Springs = preload("res://suspension.gd")

signal debris_hit(p: Vector2, speed: float, tire: bool)
var clatter_delay := 0.
var arena
var bits: Array = []
var scraps: Array = []

func detach(part: MeshInstance3D, velocity: Vector2, tire: bool):
	part.hide()
	var debris := RigidBody3D.new()
	debris.transform = part.global_transform
	# Give panels a physics tick to clear the overlapping rig before
	# resolving them against each other. Keep terrain contact throughout.
	debris.collision_layer = 2 if tire else 0
	debris.collision_mask = (1|2|4) if tire else 1
	debris.continuous_cd = true
	debris.max_contacts_reported = 3
	debris.mass = 115 if tire else 14
	debris.physics_material_override = PhysicsMaterial.new()
	debris.physics_material_override.bounce = .61 if tire else .31
	debris.physics_material_override.friction = .71
	var shape := CollisionShape3D.new()
	if tire:
		var cylinder := CylinderShape3D.new()
		cylinder.radius = Springs.RADIUS
		cylinder.height = Springs.TREAD_WIDTH
		shape.shape = cylinder
		shape.rotation.z = PI/2
	else:
		var collider := BoxShape3D.new()
		collider.size = part.get_aabb().size.max(Vector3.ONE*.13)
		shape.shape = collider
		shape.position = part.get_aabb().get_center()
	debris.add_child(shape)
	var skin := MeshInstance3D.new()
	skin.mesh = part.mesh
	skin.material_override = part.material_override
	debris.add_child(skin)
	# Eject out of the damaged side, retaining the parent truck's motion.
	var outward := part.global_position-part.get_parent_node_3d().global_position
	var direction := Vector2(outward.x,outward.z).normalized().rotated(randf_range(-.64,.64))
	var scatter := direction*randf_range(3,8)+velocity*.72
	debris.linear_velocity = Vector3(scatter.x,randf_range(4,10),scatter.y)
	debris.angular_velocity = Vector3(randf_range(-7,7),randf_range(-9,9),randf_range(-7,7))
	add_child(debris)
	var lifetime := randf_range(1.6,2.1) if tire else randf_range(6,10)
	scraps.append([debris,lifetime,tire,false,0.])

func burst(p: Vector3, count: int, explosive := false, force := 0.):
	for i in count:
		var d := Vector3(randf_range(-1,1),randf_range(.1,1.4),randf_range(-1,1)).normalized()
		var r := randf_range(.039,.104)*(2. if explosive else 1.)
		r *= 1.+force*.55
		var node: MeshInstance3D = arena.prop(self,p,Vector3(r,r,r*5.5),["ff8049","ffc570","fff4d0"][i%3],false,true)
		node.look_at(p+d)
		bits.append([node,d*(randf_range(5,16)+force*10),randf_range(.22,.55),true])
	if explosive:
		for i in 12:
			puff(p+Vector3(randf_range(-1,1),randf(),randf_range(-1,1)),["ed6831","ffb74d","393043"][i%3],1.29)

func puff(p: Vector3, col: String, radius: float):
	var node: MeshInstance3D = arena.prop(self,p,Vector3.ONE*randf_range(.39,.93)*radius,col,false,true)
	node.rotation = Vector3(randf(),randf(),randf())*PI
	bits.append([node,Vector3(randf_range(-1,1),randf_range(1,3),randf_range(-1,1)),randf_range(.32,.77),false])

func step(dt: float):
	_dust_step(dt)
	clatter_delay -= dt
	for i in range(scraps.size()-1,-1,-1):
		var s = scraps[i]
		var part: RigidBody3D = s[0]
		if part.collision_layer==0:
			part.collision_layer = 2
			part.collision_mask = 1|2|4
		var touching := part.get_contact_count()>0
		if touching and not s[3] and s[4]>3 and clatter_delay<=0:
			debris_hit.emit(Vector2(part.position.x,part.position.z),s[4],s[2])
			clatter_delay = .09
		s[3] = touching
		s[4] = part.linear_velocity.length()
		s[1] -= dt
		if s[1]<=0:
			s[0].queue_free()
			scraps.remove_at(i)
	for i in range(bits.size()-1,-1,-1):
		var b = bits[i]
		b[2] -= dt
		if b[2]<=0:
			b[0].queue_free()
			bits.remove_at(i)
			continue
		b[0].position += b[1]*dt
		if b[3]:
			b[1].y -= dt*23
		if b[2]<.24:
			b[0].scale *= exp(-dt*8)

func mud(p: Vector2, velocity: Vector2):
	var fling := -velocity*.23
	for i in 2:
		var r := randf_range(.057,.169)
		var start := p+fling*.14
		var node: MeshInstance3D = arena.prop(self,Vector3(start.x,.21,start.y),Vector3(r,r*.86,r*1.33),["513439","805044","a06951"][randi()%3])
		node.rotation = Vector3(randf(),randf(),randf())*PI
		var speed := Vector3(fling.x+randf_range(-2,2),randf_range(2,5),fling.y+randf_range(-2,2))
		bits.append([node,speed,.28+speed.y*.03,true])

func toss_barrel(node: Node3D, velocity: Vector2):
	var debris := RigidBody3D.new()
	debris.position = node.position
	debris.collision_layer = 2
	debris.collision_mask = 1
	debris.max_contacts_reported = 1
	debris.physics_material_override = PhysicsMaterial.new()
	debris.physics_material_override.bounce = .48
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.height = 2.
	cylinder.radius = .76
	shape.shape = cylinder
	debris.add_child(shape)
	add_child(debris)
	node.reparent(debris)
	var fling := velocity*.65+Vector2.RIGHT.rotated(randf()*TAU)*3.
	debris.linear_velocity = Vector3(fling.x,6.,fling.y)
	debris.angular_velocity = Vector3(4.,3.,-5.)
	scraps.append([debris,3.,false,false,0.])
	burst(debris.position,7)

# One draw call for all trucks. Reuse the slots even in unlimited rounds.
const CLOUD_LIMIT := 160
var dust := MultiMesh.new()
var clouds := []

func _ready():
	dust.transform_format = MultiMesh.TRANSFORM_3D
	dust.use_custom_data = true
	dust.mesh = QuadMesh.new()
	dust.instance_count = CLOUD_LIMIT
	dust.visible_instance_count = 0
	var plume := MultiMeshInstance3D.new()
	plume.multimesh = dust
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.extra_cull_margin = 4.
	var clay := ShaderMaterial.new()
	clay.shader = preload("res://dust.gdshader")
	plume.material_override = clay
	add_child(plume)

func spray(p: Vector2, motion: Vector2, force: float):
	if clouds.size()>=CLOUD_LIMIT:
		return
	var drift := motion*-.16+Vector2.RIGHT.rotated(randf()*TAU)*randf_range(1.,3.)
	var v := Vector3(drift.x,randf_range(1.55,3.1),drift.y)
	clouds.append([Vector3(p.x,.38,p.y),v,0.,randf_range(.72,1.05),randf()*TAU,force])

func _dust_step(dt: float):
	for i in range(clouds.size()-1,-1,-1):
		var c = clouds[i]
		c[2] += dt/c[3]
		if c[2]>=1.:
			clouds.remove_at(i)
			continue
		c[0] += c[1]*dt
	for i in clouds.size():
		var c = clouds[i]
		dust.set_instance_transform(i,Transform3D(Basis.IDENTITY,c[0]))
		dust.set_instance_custom_data(i,Color(c[2],c[4],c[5]))
	dust.visible_instance_count = clouds.size()
