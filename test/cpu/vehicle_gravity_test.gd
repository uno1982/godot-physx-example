extends SceneTree

# Vehicles fall with the space's gravity, its strength and its direction, like every other body: a car, a motorcycle
# and a tank dropped in the air, in a world whose gravity is 3 m/s^2 slanted 37 degrees off straight down. Then the
# world's gravity turns the other way while they fall: they follow it, as the rigid body beside them does.

const GRAVITY := 3.0
const DIR := Vector3(0.6, -0.8, 0)

var _t := 0
var _ok := true
var _vehicles: Array[Node3D] = []
var _box: RigidBody3D
var _start := {}
var _turned := {}


func _check(cond: bool, msg: String) -> void:
	print("[vehicle_gravity] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _box_shape(size: Vector3, pos: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	cs.position = pos
	return cs


func _wheel(pos: Vector3, steer: bool, radius: float, mass: float) -> PhysXVehicleWheel3D:
	var w := PhysXVehicleWheel3D.new()
	w.position = pos
	w.use_as_steering = steer
	w.radius = radius
	w.wheel_mass = mass
	return w


func _initialize() -> void:
	print("[vehicle_gravity] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine", "?"))
	var space := get_root().world_3d.space
	PhysicsServer3D.area_set_param(space, PhysicsServer3D.AREA_PARAM_GRAVITY, GRAVITY)
	PhysicsServer3D.area_set_param(space, PhysicsServer3D.AREA_PARAM_GRAVITY_VECTOR, DIR)

	var car := PhysXVehicle3D.new()
	car.position = Vector3(0, 50, 0)
	car.add_child(_box_shape(Vector3(1.9, 0.8, 3.7), Vector3(0, 0.4, 0)))
	for p in [Vector3(-0.75, 0.05, 1.35), Vector3(0.75, 0.05, 1.35), Vector3(-0.75, 0.05, -1.35), Vector3(0.75, 0.05, -1.35)]:
		car.add_child(_wheel(p, p.z > 0, 0.35, 20.0))
	get_root().add_child(car)
	_vehicles.append(car)

	var bike := PhysXMotorcycle3D.new()
	bike.position = Vector3(20, 50, 0)
	bike.add_child(_box_shape(Vector3(0.36, 0.5, 0.9), Vector3(0, 0.55, 0)))
	for z in [0.7, -0.7]:
		var w := _wheel(Vector3(0, 0.05, z), z > 0, 0.3, 8.0)
		w.use_as_traction = z < 0
		w.half_width = 0.08
		bike.add_child(w)
	get_root().add_child(bike)
	_vehicles.append(bike)

	var tank := PhysXTank3D.new()
	tank.position = Vector3(40, 50, 0)
	tank.add_child(_box_shape(Vector3(2.4, 1.2, 6.0), Vector3(0, 0.9, 0)))
	for wx in [-1.2, 1.2]:
		for z in [-1.5, -0.5, 0.5, 1.5]:
			tank.add_child(_wheel(Vector3(wx, 0.1, z), false, 0.35, 15.0))
	get_root().add_child(tank)
	_vehicles.append(tank)

	# A plain rigid body for reference.
	_box = RigidBody3D.new()
	_box.add_child(_box_shape(Vector3(1, 1, 1), Vector3()))
	_box.position = Vector3(60, 50, 0)
	_box.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	get_root().add_child(_box)


func _physics_process(_delta: float) -> bool:
	_t += 1
	if _t == 10:
		for v in _vehicles:
			_start[v] = v.global_position
		_start[_box] = _box.global_position
	if _t == 70:
		# Fallen in that second, from rest: g dt^2 (11 + ... + 70) = 2.025 m at 3 m/s^2 (6.62 m at 9.81).
		var expected := GRAVITY / 3600.0 * (70 * 71 / 2 - 10 * 11 / 2)
		for n in _vehicles.size() + 1:
			var node: Node3D = _box if n == _vehicles.size() else _vehicles[n]
			var moved: Vector3 = node.global_position - _start[node]
			var along := moved.dot(DIR)
			var across := (moved - DIR * along).length()
			_check(absf(along - expected) < 0.35 and across < 0.1,
					"%s fell %.3f m along gravity (expected %.3f), %.3f m across" % [node.get_class(), along, expected, across])
		PhysicsServer3D.area_set_param(get_root().world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY_VECTOR, Vector3(-0.6, -0.8, 0))
		for n in _vehicles.size() + 1:
			var node: Node3D = _box if n == _vehicles.size() else _vehicles[n]
			_turned[node] = node.global_position
	if _t == 130:
		var box_moved: Vector3 = _box.global_position - _turned[_box]
		for v in _vehicles:
			var moved: Vector3 = v.global_position - _turned[v]
			_check(moved.distance_to(box_moved) < 0.25,
					"%s follows the turned gravity: moved %s, the rigid body %s" % [v.get_class(), moved, box_moved])
		print("[vehicle_gravity] %s" % ("PASS" if _ok else "FAIL"))
		quit(0 if _ok else 1)
	return false
