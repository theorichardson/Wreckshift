extends "res://main.gd"
func is_human(_driver: Truck) -> bool:
	return false

func _check_result():
	if alive<=1:
		mode = Mode.WIN
