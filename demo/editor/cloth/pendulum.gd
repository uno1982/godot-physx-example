extends AnimatableBody3D

## Swings about its own Z axis, this many degrees to each side.
@export var swing := 45.0
@export var period := 2.5
@export_range(0.0, 1.0) var phase := 0.0

var _time := 0.0

func _physics_process(delta: float) -> void:
	_time += delta
	rotation.z = deg_to_rad(swing) * sin(TAU * (_time / period + phase))
