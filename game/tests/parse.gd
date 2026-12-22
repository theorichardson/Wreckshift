extends SceneTree
func _initialize():
	var a = load("res://arena.gd").new()
	root.add_child(a)
	a.build()
	var t = load("res://truck.gd")
	var b = load("res://Brawler.glb").instantiate()
	b.print_tree()
	b.free()
	quit()
