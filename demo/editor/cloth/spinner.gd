extends AnimatableBody3D

## Turns about its own Z axis, degrees per second.
@export var speed := 45.0

func _physics_process(delta: float) -> void:
	rotate_object_local(Vector3.BACK, deg_to_rad(speed) * delta)
