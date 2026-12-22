extends Node3D

# All four shocks share one low-poly winding between the spring seats.
static var winding: ArrayMesh
var spring: MeshInstance3D
var rod: MeshInstance3D
var upper: Node3D
var lower: Node3D
var arm: MeshInstance3D
var mount: Vector3
var pivot: Vector3
var axle_bar: MeshInstance3D
var brace: MeshInstance3D
var bracket: MeshInstance3D

static func _winding() -> ArrayMesh:
	var tube := SurfaceTool.new()
	tube.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 84
	const SIDES := 6
	for i in STEPS+1:
		var t := float(i)/STEPS
		var radial := Vector3(cos(t*TAU*7),0,sin(t*TAU*7))
		for j in SIDES:
			var a := j*TAU/SIDES
			tube.set_normal(radial*cos(a)+Vector3.UP*sin(a))
			tube.add_vertex(radial*(.165+.048*cos(a))+Vector3.UP*(t+.026*sin(a)))
			if i==0:
				continue
			var k := i*SIDES+j
			var next := i*SIDES+(j+1)%SIDES
			for index in [k-SIDES,k,next,next,next-SIDES,k-SIDES]:
				tube.add_index(index)
	return tube.commit()

func _part(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	part.position = pos
	parent.add_child(part)
	return part

func _cylinder(parent: Node3D, radius: float, length: float, material: Material, y: float) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 10
	mesh.rings = 0
	return _part(parent,mesh,material,Vector3.UP*y)

func build(world, corner: Vector2):
	var side := signf(corner.x)
	var end := -signf(corner.y)
	var frame: Material = world.tinted(Color("344359"))
	var steel: Material = world.tinted(Color("849bad"))
	var chrome: Material = world.tinted(Color("e1edf1"))
	mount = Vector3(side*.97,3.94,end*.74)
	pivot = Vector3(side*.64,3.09,0)
	bracket = _part(self,BoxMesh.new(),frame)
	arm = _part(self,BoxMesh.new(),frame)
	brace = _part(self,BoxMesh.new(),steel)
	axle_bar = _part(self,BoxMesh.new(),frame)
	upper = Node3D.new()
	add_child(upper)
	lower = Node3D.new()
	add_child(lower)
	for eye in [upper,lower]:
		_cylinder(eye,.115,.36,steel,0).rotation.z = PI*.5
		_cylinder(eye,.067,.41,chrome,0).rotation.z = PI*.5
	_cylinder(upper,.097,.48,frame,-.26)
	_cylinder(upper,.21,.084,steel,-.14)
	_cylinder(lower,.21,.084,steel,.14)
	rod = _cylinder(self,.069,1,chrome,0)
	if not winding:
		winding = _winding()
	spring = _part(self,winding,world.tinted(Color("ff5b25")))

func _link(part: MeshInstance3D, a: Vector3, b: Vector3, thickness: float):
	part.position = (a+b)*.5
	part.basis = Basis.looking_at(b-a).scaled_local(Vector3(thickness,thickness,a.distance_to(b)))

func pose(chassis: Transform3D, hub: Vector3, axle: Basis):
	var top := chassis*mount
	var base := hub-axle.x*(hub.x-mount.x)
	var axis := top-base
	var length := axis.length()
	var tilt := Basis(Quaternion(Vector3.UP,axis.normalized()))
	bracket.transform = Transform3D(chassis.basis.scaled_local(Vector3(.44,.19,.21)),top)
	upper.transform = Transform3D(tilt,top)
	lower.transform = Transform3D(tilt,base)
	rod.transform = Transform3D(tilt.scaled_local(Vector3(1,length,1)),(base+top)*.5)
	spring.transform = Transform3D(tilt.scaled_local(Vector3(1,length-.30,1)),base+tilt.y*.15)
	# Both half shafts meet in the middle, even with one wheel at full droop.
	var middle := hub-axle.x*(hub.x/axle.x.x)
	_link(axle_bar,middle,hub,.28)
	_link(arm,chassis*pivot,base,.19)
	_link(brace,chassis*Vector3(-pivot.x,3.56,hub.z*.78),base,.13)
