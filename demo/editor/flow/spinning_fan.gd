extends AnimatableBody3D
# A fan for the Flow demos: turns about its local Y axis, spinning up and down smoothly. Space switches it on and off.
# Moved in _physics_process, so Flow sees each blade move and the gas it touches is carried round with it.

@export_range(0.0, 600.0, 1.0, "suffix:rpm") var rpm := 90.0
@export var running := true
@export_range(0.1, 10.0, 0.1, "suffix:s") var spin_up := 1.5

var _speed := 0.0


func _ready() -> void:
	_speed = rpm if running else 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		running = not running


func _physics_process(delta: float) -> void:
	_speed = move_toward(_speed, rpm if running else 0.0, rpm / spin_up * delta)
	rotate_object_local(Vector3.UP, _speed * TAU / 60.0 * delta)
