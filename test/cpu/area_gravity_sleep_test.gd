extends SceneTree

# A body resting inside an area that overrides gravity or blows wind can fall asleep, as on Godot Physics and Jolt:
# the area's force must not wake it every step. Changing the area's gravity wakes it, and so does an area that
# moves onto it.

var _t := 0
var _ok := true
var _grav_box: RigidBody3D
var _wind_box: RigidBody3D
var _area: Area3D
var _lone_box: RigidBody3D
var _mover: Area3D


func _check(cond: bool, msg: String) -> void:
	print("[area_sleep] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _box_shape(size: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	return cs


func _rigid(pos: Vector3) -> RigidBody3D:
	var rb := RigidBody3D.new()
	rb.add_child(_box_shape(Vector3(1, 1, 1)))
	rb.position = pos
	get_root().add_child(rb)
	return rb


func _initialize() -> void:
	print("[area_sleep] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine", "?"))
	var floor_body := StaticBody3D.new()
	floor_body.add_child(_box_shape(Vector3(200, 1, 200)))
	floor_body.position = Vector3(0, -0.5, 0)
	get_root().add_child(floor_body)

	# Stronger gravity, replacing the world's.
	_area = Area3D.new()
	_area.add_child(_box_shape(Vector3(4, 4, 4)))
	_area.position = Vector3(0, 2, 0)
	_area.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	_area.gravity = 20.0
	get_root().add_child(_area)
	_grav_box = _rigid(Vector3(0, 0.5, 0))

	# Wind, too weak to slide the box against its friction.
	var wind := Area3D.new()
	wind.add_child(_box_shape(Vector3(4, 4, 4)))
	wind.position = Vector3(20, 2, 0)
	wind.wind_force_magnitude = 1.0
	wind.wind_attenuation_factor = 0.0
	get_root().add_child(wind)
	var src := Node3D.new()
	src.position = Vector3(15, 0.5, 0)
	get_root().add_child(src)
	wind.wind_source_path = wind.get_path_to(src)
	_wind_box = _rigid(Vector3(20, 0.5, 0))

	# A box in no area, and an area with upward gravity, away from it until the box sleeps.
	_lone_box = _rigid(Vector3(-20, 0.5, 0))
	_mover = Area3D.new()
	_mover.add_child(_box_shape(Vector3(4, 4, 4)))
	_mover.position = Vector3(-20, 2, 40)
	_mover.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	_mover.gravity_direction = Vector3.UP
	get_root().add_child(_mover)


func _physics_process(_delta: float) -> bool:
	_t += 1
	if _t == 300:
		_check(_grav_box.sleeping, "box in a gravity area falls asleep (y %.3f)" % _grav_box.position.y)
		_check(_wind_box.sleeping, "box in a wind area falls asleep (x %.3f)" % _wind_box.position.x)
		# A new gravity wakes the bodies inside, as on Jolt (Godot Physics leaves them asleep).
		_area.gravity_direction = Vector3.UP
		_check(_lone_box.sleeping, "box in no area falls asleep")
		_mover.position = Vector3(-20, 2, 0)
	if _t == 360:
		_check(not _grav_box.sleeping and _grav_box.position.y > 1.0, "gravity turned upward wakes the box (y %.3f)" % _grav_box.position.y)
		_check(not _lone_box.sleeping and _lone_box.position.y > 1.0, "an area of upward gravity moved onto the sleeping box wakes it (y %.3f)" % _lone_box.position.y)
		print("[area_sleep] %s" % ("PASS" if _ok else "FAIL"))
		quit(0 if _ok else 1)
	return false
