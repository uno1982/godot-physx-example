extends SceneTree

# Vehicles take part in Area3D like other bodies: an area that monitors reports them entering and leaving (with the
# vehicle node as the body), and an area's gravity and wind act on them. A car, a motorcycle and a tank are each
# dropped into a low-gravity, windy area that also monitors. Then the area moves away (they leave it), comes back
# around the car, and the car is freed inside it: it leaves the area, and nothing is left pointing at it.

const AREA_GRAVITY := 2.0

var _t := 0
var _ok := true
var _vehicles: Array[Node3D] = []
var _entered := {}
var _exited := {}
var _box: RigidBody3D
var _start := {}
var _monitor: Area3D


func _check(cond: bool, msg: String) -> void:
	print("[vehicle_area] %s %s" % ["ok  " if cond else "FAIL", msg])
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
	print("[vehicle_area] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine", "?"))
	# One tall area around everything, high above the ground: weak gravity (replacing the world's), and it monitors.
	_monitor = Area3D.new()
	_monitor.add_child(_box_shape(Vector3(200, 40, 40), Vector3()))
	_monitor.position = Vector3(30, 60, 0)
	_monitor.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	_monitor.gravity = AREA_GRAVITY
	# Wind along +X (a wind source's -Z), strong enough to move a vehicle: a force, not an acceleration.
	_monitor.wind_force_magnitude = 6000.0
	var src := Node3D.new()
	src.rotation.y = -PI / 2
	get_root().add_child(src)
	_monitor.body_entered.connect(func(b: Node3D) -> void: _entered[b] = true)
	_monitor.body_exited.connect(func(b: Node3D) -> void: _exited[b] = true)
	get_root().add_child(_monitor)
	_monitor.wind_source_path = _monitor.get_path_to(src)

	var car := PhysXVehicle3D.new()
	car.position = Vector3(0, 60, 0)
	car.add_child(_box_shape(Vector3(1.9, 0.8, 3.7), Vector3(0, 0.4, 0)))
	for p in [Vector3(-0.75, 0.05, 1.35), Vector3(0.75, 0.05, 1.35), Vector3(-0.75, 0.05, -1.35), Vector3(0.75, 0.05, -1.35)]:
		car.add_child(_wheel(p, p.z > 0, 0.35, 20.0))
	get_root().add_child(car)
	_vehicles.append(car)

	var bike := PhysXMotorcycle3D.new()
	bike.position = Vector3(20, 60, 0)
	bike.add_child(_box_shape(Vector3(0.36, 0.5, 0.9), Vector3(0, 0.55, 0)))
	for z in [0.7, -0.7]:
		var w := _wheel(Vector3(0, 0.05, z), z > 0, 0.3, 8.0)
		w.use_as_traction = z < 0
		w.half_width = 0.08
		bike.add_child(w)
	get_root().add_child(bike)
	_vehicles.append(bike)

	var tank := PhysXTank3D.new()
	tank.position = Vector3(40, 60, 0)
	tank.add_child(_box_shape(Vector3(2.4, 1.2, 6.0), Vector3(0, 0.9, 0)))
	for wx in [-1.2, 1.2]:
		for z in [-1.5, -0.5, 0.5, 1.5]:
			tank.add_child(_wheel(Vector3(wx, 0.1, z), false, 0.35, 15.0))
	get_root().add_child(tank)
	_vehicles.append(tank)

	_box = RigidBody3D.new()
	_box.add_child(_box_shape(Vector3(1, 1, 1), Vector3()))
	_box.position = Vector3(60, 60, 0)
	_box.mass = 1500.0 # (the wind is a force: a light box would be blown out of the area)
	get_root().add_child(_box)


func _physics_process(_delta: float) -> bool:
	_t += 1
	if _t == 10:
		for v in _vehicles:
			_start[v] = v.global_position
		_start[_box] = _box.global_position
	if _t == 70:
		var overlapping := _monitor.get_overlapping_bodies()
		# One second inside the area, from (about) rest: 2 m/s^2 gives ~1.35 m, the world's 9.8 gives ~6.6 m.
		for n in _vehicles.size() + 1:
			var node: Node3D = _box if n == _vehicles.size() else _vehicles[n]
			var fell: float = _start[node].y - node.global_position.y
			_check(fell > 0.8 and fell < 2.2, "%s falls with the area's gravity: %.3f m in a second" % [node.get_class(), fell])
			_check(_entered.has(node), "%s reported entering the area" % node.get_class())
			_check(overlapping.has(node), "%s listed among the area's overlapping bodies" % node.get_class())
			if node != _box:
				var blown: float = node.global_position.x - _start[node].x
				_check(blown > 0.2, "%s blown along +X by the wind: %.3f m" % [node.get_class(), blown])
		# Move the area away: everything in it leaves.
		_monitor.position = Vector3(30, 300, 0)
	if _t == 80:
		for n in _vehicles.size() + 1:
			var node: Node3D = _box if n == _vehicles.size() else _vehicles[n]
			_check(_exited.has(node), "%s reported leaving the area" % node.get_class())
		# Back around the car only.
		_exited.clear()
		_entered.clear()
		_monitor.position = _vehicles[0].global_position
		_monitor.scale = Vector3(0.05, 0.1, 0.2)
	if _t == 90:
		_check(_entered.has(_vehicles[0]), "the car reported entering the area again")
		_vehicles[0].free()
	if _t == 100:
		_check(_monitor.get_overlapping_bodies().size() == 0, "the freed car is no longer in the area")
		print("[vehicle_area] %s" % ("PASS" if _ok else "FAIL"))
		quit(0 if _ok else 1)
	return false
