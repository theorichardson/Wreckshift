extends Node3D

# Render from the host clock on every machine. These meshes stay outside the
# breakable panel list and never participate in collisions or aim assist.
const Garage = preload("res://garage.gd")

func _mesh(shape: PrimitiveMesh, color: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.material_override = get_parent().game.arena.tinted(Color(color),true)
	add_child(node)
	return node

func _ready():
	hide()
	var t = get_parent()
	match t.car:
		Garage.Car.OUTLAW:
			top_level = true
			for i in 2:
				var ring := TorusMesh.new()
				ring.inner_radius = .95 if i==0 else .98
				ring.outer_radius = 1.
				ring.ring_segments = 6
				ring.rings = 48
				_mesh(ring,"ffb45d" if i==0 else "fff5cb")
		Garage.Car.STRIKER:
			for side in [-1,1]:
				for core in [false,true]:
					var jet := CylinderMesh.new()
					jet.bottom_radius = .19 if core else .32
					jet.top_radius = .012
					jet.radial_segments = 7
					jet.height = 1.
					var flame := _mesh(jet,"fff4c0" if core else "ff6630")
					if not core:
						var outer := flame.material_override.duplicate() as StandardMaterial3D
						outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
						outer.albedo_color.a = .56
						flame.material_override = outer
					flame.rotation.x = PI/2
					flame.position = Vector3(side*.95,4.02,0.)
		Garage.Car.BASTION:
			var dome := _mesh(SphereMesh.new(),"88eaff")
			dome.scale = Vector3(8.6,8.8,11.)
			dome.position.y = 2.8
			var field := ShaderMaterial.new()
			field.shader = preload("res://fortify.gdshader")
			dome.material_override = field

func _process(_dt: float):
	var t = get_parent()
	if t.active<=0:
		hide()
		return
	if not visible:
		show()
		t.game.audio.effect(["thump","rocket","pickup"][t.car],.8*t.game._proximity(t.point))
	var left: float = t.active/Garage.DURATION[t.car]
	match t.car:
		Garage.Car.OUTLAW:
			position = t.pulse_center
			var radius := lerpf(Garage.RADIUS,2.8,left*left)
			for i in 2:
				var ring := get_child(i)
				var r := radius*(1.-i*.12)
				ring.scale = Vector3(r,18.*left,r)
				ring.position.y = i*.55-left*.7
		Garage.Car.STRIKER:
			transform = t.body.transform
			for i in 4:
				var flame := get_child(i)
				var length := (3.1+.54*sin(left*79.))*minf(1.,left*5.)
				if i%2==1:
					length *= .64
				flame.scale.y = length
				flame.position.z = 3.82+length*.5
		Garage.Car.BASTION:
			get_child(0).material_override.set_shader_parameter("remaining",left)
