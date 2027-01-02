extends AnimatableBody3D

## Slides back and forth between where it stands and this far from it.
@export var travel := Vector3(0, -1, 0)
@export var period := 2.0 ## Seconds for down and up.
@export_range(0.0, 1.0) var phase := 0.0

@onready var _start := position
var _time := 0.0

func _physics_process(delta: float) -> void:
	_time += delta
	position = _start + travel * (0.5 - 0.5 * cos(TAU * (_time / period + phase)))
