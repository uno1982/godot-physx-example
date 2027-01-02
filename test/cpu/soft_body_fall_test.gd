extends SceneTree

# CPU soft bodies fall as they should near the origin and 1 km away from it, and damping_coefficient slows a hollow one as
# much as on Godot's Jolt (at 1, to 3.7 m in the first second) and a solid one not at all.

const CASES := [[false, 0.0, 0.0], [false, 0.0, 1000.0], [true, 0.0, 1000.0], [false, 1.0, 0.0], [true, 1.0, 0.0]]

var _bodies: Array[SoftBody3D] = []
var _from: Array[float] = []
var _tick := 0

func _initialize() -> void:
	for i in CASES.size():
		var body := SoftBody3D.new()
		var mesh := SphereMesh.new()
		mesh.radial_segments = 16
		mesh.rings = 8
		body.mesh = mesh
		body.simulation_precision = 20
		body.damping_coefficient = CASES[i][1]
		body.set_meta("physx_soft_mode", "cpu")
		body.set_meta("physx_soft_solid", CASES[i][0])
		body.position = Vector3(i * 5.0 + CASES[i][2], 50.0 + CASES[i][2], 0)
		get_root().add_child(body)
		_bodies.append(body)

func _height(i: int) -> float:
	return PhysicsServer3D.soft_body_get_bounds(_bodies[i].get_physics_rid()).get_center().y

func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick == 5:
		for i in CASES.size():
			_from.append(_height(i))
	if _tick < 65:
		return false
	# Ticks 5 to 65: 4.9 m, and what the speed of the first ticks adds.
	var ok := true
	for i in CASES.size():
		var fell := _from[i] - _height(i)
		var damped: bool = CASES[i][1] > 0.0 and not CASES[i][0]
		var fine := fell > 3.6 and fell < 4.4 if damped else fell > 5.3 and fell < 5.9
		print("[fall] %s: %s, damping %.0f, %4.0f m out: fell %.2f m" % ["ok" if fine else "WRONG", "solid" if CASES[i][0] else "hollow", CASES[i][1], CASES[i][2], fell])
		ok = ok and fine
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return true
