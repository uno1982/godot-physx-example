extends Node3D

# The Godot Plush as a soft body, on its way down a toy workshop: a glass slide
# and turning glass pegs, a roller conveyor under two glass presses, a slope with
# glass pendulums, two pinwheels, a wringer with a gap narrower than its head, a
# paddle wheel and a ball pit. Everything that moves is an AnimatableBody3D.
#
#   SPACE  drop another plush    C  close / wide camera    H  hide the text
#   R      start over            ESC  quit

const PLUSH := preload("res://demo/common/plush/soft_plush.tscn")
const MAX_PLUSHES := 5

@onready var _camera: Camera3D = $Camera3D
@onready var _start: Marker3D = $Start
@onready var _hud: Label = $HUD/Label

var _plushes: Array[SoftPlush] = []
var _wide := false
var _focus := Vector3()
var _rest_time := 0.0
var _solver := ""

func _ready() -> void:
	_drop()
	_focus = _start.position
	_aim(1.0)

func _drop() -> void:
	var plush: SoftPlush = PLUSH.instantiate()
	plush.transform = _start.transform
	add_child(plush)
	_plushes.append(plush)
	_solver = plush.get_solver_name()
	if _plushes.size() > MAX_PLUSHES:
		_plushes.pop_front().queue_free()
	_rest_time = 0.0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				_drop()
			KEY_C:
				_wide = not _wide
			KEY_H:
				$HUD.visible = not $HUD.visible
			KEY_R:
				get_tree().reload_current_scene()
			KEY_ESCAPE:
				get_tree().quit()

func _physics_process(delta: float) -> void:
	# In the pit for a while: send the next one.
	if _plushes.back().get_center().y < 1.6:
		_rest_time += delta
		if _rest_time > 5.0:
			_drop()

func _process(delta: float) -> void:
	_aim(1.0 - exp(-4.0 * delta))
	_hud.text = "Godot Plush soft body (%s)   SPACE drop another   C camera   H hide text   R reset   ESC\nplushes: %d   solver: %s   FPS: %d" % [
		ProjectSettings.get_setting("physics/3d/physics_engine"), _plushes.size(), _solver, Engine.get_frames_per_second()]

func _aim(weight: float) -> void:
	var target: Vector3 = Vector3(0.0, 15.0, 0) if _wide else _plushes.back().get_center()
	_focus = _focus.lerp(target, weight)
	var away := Vector3(2.0, 1.0, 44.0) if _wide else Vector3(1.2, 1.1, 7.5)
	_camera.position = _camera.position.lerp(_focus + away, weight)
	_camera.look_at(_focus)
