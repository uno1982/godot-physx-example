extends SceneTree

# total_mass changed at runtime reaches a CPU soft body's points: the same point
# impulse moves a body set to 8 kg a quarter as fast as one left at 2 kg.

var _sb: Array[SoftBody3D] = []
var _x0: Array[float] = []
var _tick := 0

func _center_x(sb: SoftBody3D) -> float:
	return PhysicsServer3D.soft_body_get_bounds(sb.get_physics_rid()).get_center().x

func _initialize() -> void:
	ProjectSettings.set_setting("physics/physx_3d/soft_body/mode", 1) # CPU solver
	for i in 2:
		var sb := SoftBody3D.new()
		var m := SphereMesh.new()
		m.radial_segments = 24
		m.rings = 12
		sb.mesh = m
		sb.total_mass = 2.0
		sb.simulation_precision = 8
		sb.linear_stiffness = 0.6
		sb.pressure_coefficient = 40.0
		sb.position = Vector3(0, 4, i * 6.0)
		get_root().add_child(sb)
		_sb.append(sb)

func _physics_process(_d: float) -> bool:
	_tick += 1
	if _tick == 1:
		PhysicsServer3D.area_set_param(get_root().world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	elif _tick == 5:
		_sb[1].total_mass = 8.0
	elif _tick == 10:
		var n: int = _sb[0].mesh.surface_get_array_len(0)
		for sb in _sb:
			for i in n:
				PhysicsServer3D.soft_body_apply_point_impulse(sb.get_physics_rid(), i, Vector3(2.0 / n, 0, 0))
	elif _tick == 20:
		for sb in _sb:
			_x0.append(_center_x(sb))
	elif _tick == 80:
		var v0 := _center_x(_sb[0]) - _x0[0]
		var v1 := _center_x(_sb[1]) - _x0[1]
		print("[soft_mass] 2 kg %.3f m/s, 8 kg %.3f m/s, ratio %.2f (want 4)" % [v0, v1, v0 / v1])
		var ok := absf(v0 - 0.95) < 0.15 and absf(v0 / v1 - 4.0) < 0.4
		print("PASS" if ok else "FAIL")
		quit(0 if ok else 1)
	return false
