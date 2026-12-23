extends SceneTree
const DT := 1./60.
var failed := false

func check(ok: bool, label: String):
	if ok:
		print("PASS   ",label)
	else:
		push_error(label)
		failed = true

func _initialize():
	var game = load("res://main.tscn").instantiate()
	game.map_id = game.Arena.Map.BOWL # Fixed coordinates use the circular track.
	root.add_child(game)
	await process_frame
	game.set_physics_process(false)
	var t = game.player
	var mud = game.arena.ruts
	var blank: PackedByteArray = mud.map.get_data()
	var print_center: Vector2i = Vector2i.ONE*(mud.SIZE/2)
	for i in 73:
		t.drive(DT,1,0)
		game._trail(t)
	check(mud.dirty and mud.map.get_data()!=blank,"Driving stamps the dirt")
	for x in [-t.Springs.HALF_TRACK,0.,t.Springs.HALF_TRACK]:
		var pos: Vector2i = print_center+Vector2i(Vector2(x,17)*mud.SCALE)
		var value: float = mud.map.get_pixelv(pos).r
		check(value==0 if x==0 else value>.15,"Tread and clear center x = %.2f"%x)
	mud.upload()
	check(not mud.dirty,"Track texture uploaded")
	var tracks: PackedByteArray = mud.map.get_data()
	t.suspension.travel.fill(-t.Springs.DROOP)
	t.position.z -= 1
	game._trail(t)
	check(tracks==mud.map.get_data(),"No tire stamps during airtime")
	t.point = Vector2.ZERO
	t.recover()
	game._trail(t)
	check(tracks==mud.map.get_data(),"Recovery keeps old ruts without drawing across the arena")
	var fresh = load("res://ruts.gd").new()
	check(blank==fresh.map.get_data(),"New round has clean dirt")
	quit(1 if failed else 0)
