extends SceneTree

# PhysX vehicles share one parent class, PhysXVehicleBase3D: the car, the motorcycle and the tank are all one, the
# parent can't be made on its own, the members they share are the parent's (one doc, one binding), each keeps its own
# defaults, and scripts written against the old classes still work (enum constants through the child class, every
# method they had).

var _ok := true


func _check(cond: bool, msg: String) -> void:
	print("[vehicle_base] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _init() -> void:
	_check(ClassDB.class_exists("PhysXVehicleBase3D"), "PhysXVehicleBase3D exists")
	if not ClassDB.class_exists("PhysXVehicleBase3D"):
		print("[vehicle_base] FAIL")
		quit(1)
		return
	_check(not ClassDB.can_instantiate("PhysXVehicleBase3D"), "the parent class can't be instantiated")
	_check(ClassDB.get_parent_class("PhysXVehicleBase3D") == "Node3D", "it extends Node3D")

	var defaults := {
		"PhysXVehicle3D": [1500.0, Vector3(2000, 2200, 1000)],
		"PhysXMotorcycle3D": [220.0, Vector3(40, 55, 20)],
		"PhysXTank3D": [4000.0, Vector3(8000, 9000, 9000)],
	}
	var shared := ["apply_central_force", "apply_force", "apply_torque", "apply_central_impulse", "apply_impulse",
			"apply_torque_impulse", "set_linear_velocity", "get_linear_velocity", "set_angular_velocity",
			"get_angular_velocity", "teleport", "get_rid", "add_collision_exception_with",
			"remove_collision_exception_with", "get_collision_exceptions", "get_forward", "get_up",
			"get_actor_position", "get_forward_speed", "get_wheel_jounce", "get_wheel_separation", "is_sleeping",
			"set_mass", "set_center_of_mass_mode", "set_physics_material_override", "set_tire_grip"]
	for cls in defaults:
		_check(ClassDB.get_parent_class(cls) == "PhysXVehicleBase3D", "%s extends PhysXVehicleBase3D" % cls)
		var v: Node3D = ClassDB.instantiate(cls)
		_check(v.is_class("PhysXVehicleBase3D"), "%s is a PhysXVehicleBase3D" % cls)
		_check(is_equal_approx(v.mass, defaults[cls][0]) and v.moment_of_inertia.is_equal_approx(defaults[cls][1]),
				"%s keeps its defaults (mass %.0f, inertia %s)" % [cls, v.mass, v.moment_of_inertia])
		var missing := []
		for m in shared:
			if not v.has_method(m):
				missing.append(m)
		_check(missing.is_empty(), "%s has every shared method %s" % [cls, missing])
		v.free()

	# Shared members are bound once, on the parent.
	for m in ["get_mass", "teleport", "get_forward_speed", "add_collision_exception_with"]:
		_check(ClassDB.class_has_method("PhysXVehicleBase3D", m, true), "%s is the parent's" % m)
		for cls in defaults:
			_check(not ClassDB.class_has_method(cls, m, true), "%s doesn't bind %s again" % [cls, m])
	for p in ["mass", "center_of_mass_mode", "collision_layer", "physics_material_override", "tire_grip"]:
		var own := false
		for info in ClassDB.class_get_property_list("PhysXVehicleBase3D", true):
			own = own or info.name == p
		_check(own, "property %s is the parent's" % p)

	# Old scripts: the enum constants through the child classes, a vehicle as a collision exception.
	_check(PhysXVehicle3D.CENTER_OF_MASS_MODE_CUSTOM == 1 and PhysXTank3D.CENTER_OF_MASS_MODE_AUTO == 0
			and PhysXMotorcycle3D.CENTER_OF_MASS_MODE_CUSTOM == 1, "CENTER_OF_MASS_MODE_* through each class")
	var car := PhysXVehicle3D.new()
	var tank := PhysXTank3D.new()
	car.add_collision_exception_with(tank)
	_check(car.get_collision_exceptions().has(tank), "a vehicle takes another vehicle as a collision exception")
	car.free()
	tank.free()

	print("[vehicle_base] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
