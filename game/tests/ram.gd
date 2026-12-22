extends SceneTree

# Run each strike with intact bodywork. A nose-up launch must not collide
# early just because the rear of the pickup is squatting over its tires.
const DT := 1./60
var failed := false

func _initialize():
	for heading in [PI,0.,PI/2]:
		for speed in [0.,18.5]:
			var game = load("res://main.tscn").instantiate()
			root.add_child(game)
			await process_frame
			game.set_physics_process(false)
			_strike(game,heading,speed)
			game.queue_free()
			await process_frame
	quit(1 if failed else 0)

func _strike(game, heading: float, speed: float):
	var a = game.player
	var b = game.trucks[1]
	b.point = Vector2.ZERO
	b.heading = heading
	b.recover()
	a.speed = speed
	var part := "Ram" if heading==PI else ("Bumper" if heading==0 else "DoorR")
	var label := "Body contact with %s from %.1f m/s" % [part,speed]
	for i in 155:
		a.drive(DT,1,0)
		game.elapsed += DT
		game._collide(a,b,10)
		if b.hp==100:
			continue
		var distance: float = a.point.y-b.point.y
		var gap: float = distance-a.hull.shell.extent(Vector2.UP)-b.hull.shell.extent(Vector2.DOWN)
		var clearance: float = distance-a.hull.tires.extent(Vector2.UP)-b.hull.tires.extent(Vector2.DOWN)
		var hit_high: bool = game.fx.bits.size()>0 and game.fx.bits[0][0].position.y>3.7
		if absf(gap)<.01 and clearance>.1 and hit_high and not b.body.get_node(part).visible:
			print("PASS   ",label," (tire clearance %.2f m)" % clearance)
			return
		push_error("%s, shell gap %.3f, tire gap %.3f" % [label,gap,clearance])
		failed = true
		return
	push_error(label+" never touched")
	failed = true
