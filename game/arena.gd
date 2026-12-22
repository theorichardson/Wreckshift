extends Node3D

const RADIUS := 36.0
const WALL_FACE := RADIUS-.10
const INK := "292737"
const RED := "bf553e"
const CYAN := "4b978f"
const GOLD := "e6a545"
const BONE := "ffebc5"
const STEEL := "4c5664"
# A stadium adds eight flat wall panels between the two half-bowls.
const PANEL := 5.66
const RUN := PANEL*4.
const RAMP_BASE := 7.
const RAMP_TOP := 2.3
const RAMP_HEIGHT := 2.38
const GRADE := RAMP_HEIGHT/(RAMP_BASE-RAMP_TOP)
const SOLO_GRID := [
	[Vector2(0,21),0.], [Vector2(-15,1),2.56], [Vector2(15,1),-2.56],
	[Vector2(-8,-21),2.68], [Vector2(8,-21),-2.68]]
const SHARED_GRID := [
	[Vector2(-4,21),0.], [Vector2(4,21),0.], [Vector2(15,1),-2.56],
	[Vector2(-15,1),2.56], [Vector2(0,-21),PI]]
const YARD_SOLO := [
	[Vector2(0,24),0.], [Vector2(-30,0),2.18], [Vector2(30,0),-2.18],
	[Vector2(-7,-24),2.95], [Vector2(7,-24),-2.95]]
const YARD_SHARED := [
	[Vector2(-6,24),0.], [Vector2(6,24),0.], [Vector2(30,0),-2.18],
	[Vector2(-30,0),2.18], [Vector2(0,-24),PI]]
const BOWL_PADS := [Vector2(-4,12),Vector2(4,12),Vector2(4,-12),Vector2(-4,-12),
	Vector2(12,4),Vector2(-12,4),Vector2(-12,-4),Vector2(12,-4),
	Vector2(0,27),Vector2(27,0),Vector2(0,-27),Vector2(-27,0)]
const YARD_PADS := [Vector2(-6,11),Vector2(6,11),Vector2(6,-11),Vector2(-6,-11),
	Vector2(-19,0),Vector2(19,0),Vector2(-34,15),Vector2(34,15),
	Vector2(34,-15),Vector2(-34,-15),Vector2(-51,0),Vector2(51,0),
	Vector2(-21,26),Vector2(21,26),Vector2(21,-26),Vector2(-21,-26)]
var run := 0.
var title: String:
	get: return "Switchyard" if run else "Cinder Bowl"
var ramps: Array[Vector2] = []
var starts: Array[Vector2] = []
var wrecks: Array[CollisionShape3D] = []
var scenery: Node3D
var batches := {}
var gates := {}
var materials := {}
var cube := BoxMesh.new()
var drum := CylinderMesh.new()
var rng := RandomNumberGenerator.new()
var floor_body: StaticBody3D
const Ruts = preload("res://ruts.gd")
var ruts: Ruts
var font := SystemFont.new()

func tinted(c: Color, flat := false) -> StandardMaterial3D:
	var key := c.to_html()+str(flat)
	if not materials.has(key):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = c
		mat.roughness = 1
		if flat:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		materials[key] = mat
	return materials[key]

func prop(parent: Node3D, p: Vector3, dims: Vector3, col: String, round_shape := false, flat := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = drum if round_shape else cube
	node.material_override = tinted(Color(col),flat)
	node.position = p
	node.scale = dims
	parent.add_child(node)
	return node

# Static scenery is batched by mesh and color.
func block(p: Vector3, dims: Vector3, col: String, rot := Basis.IDENTITY, cyl := false):
	var key := ("o" if cyl else "b")+col
	if not batches.has(key):
		batches[key] = []
	batches[key].append(Transform3D(rot.scaled_local(dims),p))

func flush(parent: Node3D):
	for key in batches:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = drum if key.begins_with("o") else cube
		mm.instance_count = batches[key].size()
		for i in mm.instance_count:
			mm.set_instance_transform(i,batches[key][i])
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = tinted(Color(key.substr(1)),key.substr(1)==BONE)
		parent.add_child(node)
	batches.clear()

func collider(shape: Shape3D, pose: Transform3D):
	var node := CollisionShape3D.new()
	node.shape = shape
	node.transform = pose
	floor_body.add_child(node)

func signboard(p: Vector3, rot: Basis, words: String, col: String, size: float, parent: Node3D = scenery):
	var text := Label3D.new()
	text.font = font
	text.text = words
	text.font_size = 96
	text.pixel_size = size/96
	text.outline_size = 0
	text.modulate = Color(col)
	text.transform = Transform3D(rot,p)
	parent.add_child(text)

func build(large := false):
	font.font_names = ["Impact","Arial Black","DejaVu Sans"]
	font.font_weight = 900
	font.font_italic = true
	drum.height = 1
	drum.top_radius = .5
	drum.bottom_radius = .5
	drum.radial_segments = 12
	drum.rings = 0
	set_layout(large)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("d99b83")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b7cbf0")
	env.ambient_light_energy = .69
	var sky := WorldEnvironment.new()
	sky.environment = env
	add_child(sky)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-38,-46,0)
	sun.light_color = Color("ffe1b8")
	sun.light_energy = 1.25
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 110
	sun.shadow_bias = .034
	sun.shadow_normal_bias = 1.25

func grid(shared: bool) -> Array:
	if run:
		return YARD_SHARED if shared else YARD_SOLO
	return SHARED_GRID if shared else SOLO_GRID

func pad_positions() -> Array:
	return YARD_PADS if run else BOWL_PADS

# Coordinates relative to the closest point on the stadium centerline.
func radial(p: Vector2) -> Vector2:
	return p-Vector2(clampf(p.x,-run,run),0)

func set_layout(large: bool):
	if scenery:
		remove_child(scenery)
		scenery.queue_free()
		gates.clear()
		ramps.clear()
		starts.clear()
	run = RUN if large else 0.
	scenery = Node3D.new()
	add_child(scenery)
	rng.seed = 701
	floor_body = StaticBody3D.new()
	scenery.add_child(floor_body)
	ruts = Ruts.new(run)
	var ground := prop(scenery,Vector3(0,-.5,0),Vector3(108+2*run,1,108),INK)
	ground.material_override = ShaderMaterial.new()
	ground.material_override.shader = preload("res://clay.gdshader")
	var shape := BoxShape3D.new()
	shape.size = ground.scale
	collider(shape,Transform3D(Basis.IDENTITY,ground.position))
	ground.material_override.set_shader_parameter("impressions",ruts.texture)
	ground.material_override.set_shader_parameter("run",run)
	var panel := 0
	for i in 40:
		var rot := Basis(Vector3.UP,TAU*i/40)
		if large and i%20==0:
			for j in range(-4,5):
				_section(panel,rot,rot*Vector3(-PANEL*j,0,0),abs(j)<4)
				panel += 1
		else:
			_section(panel,rot,Vector3.RIGHT*(-run if i<20 else run),false)
			panel += 1
	for i in 16:
		var n := Vector2.UP.rotated((i+.5)*TAU/16)
		starts.append(n*(29.5 if large else 28.)+Vector2.RIGHT*signf(n.x)*run)
	if large:
		for side in [-1,1]:
			ramps.append(Vector2(42*side,0))
			for end in [-1,1]:
				ramps.append(Vector2(19*side,13*end))
			for x in [-12,0,12]:
				starts.append(Vector2(x,28*side))
	else:
		for i in 4:
			ramps.append(Vector2.RIGHT.rotated(PI*.25+i*PI*.5)*18.)
	for center in ramps:
		_ramp(center)
	flush(scenery)

func _section(i: int, rot: Basis, offset: Vector3, straight: bool):
	var tone: String = [RED,"753e40",INK,INK,CYAN,"3d646c",INK,INK][i%8]
	if run:
		tone = [CYAN,"365869",INK,INK,GOLD,"b76436",INK,INK][i%8]
	# Reinforced impact wall with a steel lip, seams, rivets and scuffed base.
	for side in [-1,1]:
		block(offset+rot*Vector3(side*2.713,1.1,-35.91),Vector3(.11,1.44,.046),"594744",rot)
		for h in [.56,1.65]:
			block(offset+rot*Vector3(side*2.713,h,-35.881),Vector3(.08,.08,.06),"b6a595",rot)
		block(offset+rot*Vector3(side*1.418,.182,-36.18),Vector3(2.81,.365,.59),"806258",rot)
	for j in 4:
		var pole := rot*Basis(Vector3.BACK,.72 if j%2==0 else -.72)
		block(offset+rot*Vector3(-2.19+1.46*j,2.63,-37.25),Vector3(.072,1.9,.072),STEEL,pole)
	block(offset+rot*Vector3(0,.95,-36.5),Vector3(5.81,1.9,1),INK,rot)
	block(offset+rot*Vector3(0,1.1,-36.01),Vector3(5.56,1.38,.195),tone,rot)
	block(offset+rot*Vector3(0,1.88,-36.49),Vector3(5.68,.13,1.05),"bdab92" if i%2==0 else "995243",rot)
	var wall := BoxShape3D.new()
	wall.size = Vector3(5.84,5,1)
	collider(wall,Transform3D(rot,offset+rot*Vector3(0,2,-WALL_FACE-.5)))
	if i%4==3:
		for j in 8:
			block(offset+rot*Vector3(-2.32+j*.666,1.1,-35.88),Vector3(.34,1.39,.064),GOLD,rot*Basis(Vector3.BACK,-.43))
	else:
		var message: String = ["OVERDRIVE","AXLE  //  07","WRECKSHIFT","", "NITRO","FULL TILT","REDLINE",""][i%8]
		if run and i%8==2:
			message = "SWITCHYARD"
		signboard(offset+rot*Vector3(0,1.09,-35.87),rot,message,INK if tone==CYAN else BONE,.835)
	for h in [2.24,3.31]:
		block(offset+rot*Vector3(0,h,-37.25),Vector3(5.91,.085,.085),STEEL,rot)
	for x in [-2.87,0]:
		block(offset+rot*Vector3(x,2.63,-37.25),Vector3(.129,2.3,.129),INK,rot)
	var spacing := 7 if run else 5
	if i%spacing==0:
		# Keep each floodlight and its gate together so they can leave
		# the chase view without slicing through the tower or truck.
		var gate := Node3D.new()
		scenery.add_child(gate)
		var center := offset+rot*Vector3(0,0,-39.5)
		gates[Vector2(center.x,center.z)] = gate
		var stands := batches
		batches = {}
		block(offset+rot*Vector3(0,2.71,-39.5),Vector3(6.6,5.42,3),INK,rot)
		block(offset+rot*Vector3(0,5.42,-39.5),Vector3(6.81,.34,3.45),RED,rot)
		for x in [-2.72,2.72]:
			block(offset+rot*Vector3(x,2.62,-37.94),Vector3(.31,5.15,.24),GOLD,rot)
		signboard(offset+rot*Vector3(0,3.83,-37.82),rot,"GATE  0"+str(1+i/spacing),BONE,1.19,gate)
		for x in [-1.94,1.94]:
			block(offset+rot*Vector3(x,8.7,-40),Vector3(.21,7.5,.21),STEEL,rot)
		for j in 5:
			block(offset+rot*Vector3(0,6.2+j*1.26,-40),Vector3(4.13,.112,.115),STEEL,rot*Basis(Vector3.BACK,.293 if j%2==0 else -.293))
		block(offset+rot*Vector3(0,12,-40),Vector3(5.83,2.1,.56),INK,rot)
		for j in 12:
			block(offset+rot*Vector3(-2.25+(j%6)*.9,11.54+(j/6)*.91,-39.66),Vector3(.727,.696,.21),BONE,rot)
		flush(gate)
		batches = stands
	else:
		for row in 7:
			var z := -39.4-row*1.39
			var y := 2.15+row*.92
			block(offset+rot*Vector3(0,y-1,z),Vector3(PANEL if straight else -z*.16,2,1.48),STEEL if row%2 else INK,rot)
			for j in 9:
				var x := rng.randf_range(-.146,.146)+(j-4)*(.62 if straight else -z*.0172)
				var h := rng.randf_range(.48,.94)
				var shirt: String = [INK,"394565",RED,INK,"768099",CYAN,GOLD,"d2c1ba","524966"].pick_random()
				block(offset+rot*Vector3(x,y+.33,z),Vector3(.58,h,.48),shirt,rot)
				block(offset+rot*Vector3(x,y+h*.5+.52,z),Vector3(.374,.397,.39),INK if j%3 else "cf855e",rot)
		if i%2==0:
			block(offset+rot*Vector3(-2.5,9.92,-48),Vector3(.12,5,.12),INK,rot)
			block(offset+rot*Vector3(-1,11.61,-48),Vector3(3,1.61,.094),tone,rot)
			signboard(offset+rot*Vector3(-1,11.61,-47.9),rot,"///",BONE,1.4)

func clear_view(eye: Vector2, target: Vector2):
	for p: Vector2 in gates:
		var nearest := Geometry2D.get_closest_point_to_segment(p,eye,target)
		gates[p].visible = p.distance_squared_to(nearest)>8.*8.

# Eight equal faces. The largest projection onto a face normal determines
# the height, including on the seams between cardinal and diagonal slopes.
func ramp_height(p: Vector2) -> float:
	for center in ramps:
		var d := (p-center).abs()
		var radius := maxf(maxf(d.x,d.y),(d.x+d.y)*sqrt(.5))
		if radius<RAMP_BASE:
			return minf(RAMP_HEIGHT,(RAMP_BASE-radius)*GRADE)
	return 0.

func sample(p: Vector2) -> float:
	var ground := ramp_height(p)
	var height := ground
	for shape in wrecks:
		var pos := shape.global_position
		if p.distance_squared_to(Vector2(pos.x,pos.z))>36.:
			continue
		var half: Vector3 = shape.shape.size*.5
		# Project vertically onto the top face, even on a sloped jump.
		var normal := shape.global_basis.y
		var top := pos.y+(half.y-normal.x*(p.x-pos.x)-normal.z*(p.y-pos.z))/normal.y
		var local := shape.to_local(Vector3(p.x,top,p.y)).abs()
		# Round the step under the tire shoulder as the hub passes the frame.
		var gap := Vector2(local.x-half.x,local.z-half.z).max(Vector2.ZERO).length()
		var rise := minf(top-ground,half.y*2.2)
		height = maxf(height,ground+rise*(1.-smoothstep(.35,1.65,gap)))
	return height

func _ramp(p: Vector2):
	var center := Vector3(p.x,0,p.y)
	var hull := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(-1)
	var corner := tan(PI/8)
	for i in 8:
		var rot := Basis(Vector3.UP,i*PI/4)
		var left := rot*Vector3(-corner,0,1)
		var right := rot*Vector3(corner,0,1)
		var a := left*RAMP_BASE
		var b := right*RAMP_BASE
		var c := left*RAMP_TOP+Vector3.UP*RAMP_HEIGHT
		var d := right*RAMP_TOP+Vector3.UP*RAMP_HEIGHT
		pts.append(a)
		pts.append(c)
		for v in [a,c,b,b,c,d,c,Vector3.UP*RAMP_HEIGHT,d]:
			surface.add_vertex(v)
		var slope := rot*Basis(Vector3.RIGHT,atan(GRADE))
		var mid := center+rot*Vector3(0,RAMP_HEIGHT*.5,(RAMP_BASE+RAMP_TOP)*.5)
		# Inward chevrons and dashed hazard paint follow the actual incline.
		for side in [-1,1]:
			for j in 2:
				block(mid+slope*Vector3(.49*side,.033,j*1.18-.26),Vector3(1.23,.05,.24),BONE,slope*Basis(Vector3.UP,-side*.55))
		var seam := (a-c).normalized()
		var edge := Basis(slope.y.cross(seam).normalized(),slope.y,seam)
		block(center+(a+c)*.5+slope.y*.033,Vector3(.24,.06,a.distance_to(c)),GOLD,edge)
		for j in 6:
			block(center+a.lerp(c,(j+.5)/6.)+slope.y*.07,Vector3(.25,.028,.42),INK,edge)
		block(center+rot*Vector3(0,RAMP_HEIGHT+.02,RAMP_TOP),Vector3(2*RAMP_TOP*corner,.06,.18),GOLD,rot)
	hull.points = pts
	collider(hull,Transform3D(Basis.IDENTITY,center))
	var mesh := MeshInstance3D.new()
	surface.generate_normals()
	mesh.mesh = surface.commit()
	mesh.material_override = ShaderMaterial.new()
	mesh.material_override.shader = preload("res://steel.gdshader")
	mesh.material_override.set_shader_parameter("top_height",RAMP_HEIGHT)
	mesh.position = center
	scenery.add_child(mesh)
