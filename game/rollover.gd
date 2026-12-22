extends RigidBody3D

# Capture the strongest contact on a step. Let the truck handle effects
# outside the physics callback, where it can safely spawn debris.
var severity := 0.
var contact := Vector3.ZERO
var tire := false
var first_tire: int
var sliding := 0.
var slide_point := Vector3.ZERO

func _integrate_forces(state: PhysicsDirectBodyState3D):
	for i in state.get_contact_count():
		var normal := state.get_contact_local_normal(i)
		var p := state.get_contact_local_position(i)
		var speed := absf(state.get_contact_impulse(i).dot(normal))/mass
		var rubber := state.get_contact_local_shape(i)>=first_tire
		if speed>severity:
			severity = speed
			contact = p
			tire = rubber
		if not rubber:
			var slip := state.get_contact_local_velocity_at_position(i).slide(normal).length()
			if slip>sliding:
				sliding = slip
				slide_point = p
