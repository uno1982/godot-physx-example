extends SceneTree

# A subdivided BoxMesh makes one closed CPU soft body: the two sides of its edges, which differ by a rounding error, don't
# come apart. With physics/physx_3d/soft_body/weld_seams off, a hollow one splits along them (as on Godot's Jolt) and a
# solid one still doesn't.

const SETTING := "physics/physx_3d/soft_body/weld_seams"
# setting, solid, stays whole
const CASES := [[true, false, true], [true, true, true], [false, false, false], [false, true, true]]

var _bodies: Array[SoftBody3D] = []
var _pairs: Array[Vector2i] = []
var _tick := 0

func _initialize() -> void:
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 60)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	get_root().add_child(ground)

# The setting is read when a body is built, which the node does again on its first draw: it stays as it is for a while.
func _add_bodies(setting: bool) -> void:
	ProjectSettings.set_setting(SETTING, setting)
	for i in CASES.size():
		if CASES[i][0] != setting:
			continue
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.0, 0.4, 1.0)
		mesh.subdivide_width = 4
		mesh.subdivide_depth = 4
		mesh.subdivide_height = 1
		if _pairs.is_empty():
			var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
			for a in points.size():
				for b in range(a + 1, points.size()):
					if points[a].distance_to(points[b]) < 1e-5:
						_pairs.append(Vector2i(a, b))
		var body := SoftBody3D.new()
		body.mesh = mesh
		body.pressure_coefficient = 1.0
		body.set_meta("physx_soft_mode", "cpu")
		body.set_meta("physx_soft_solid", CASES[i][1])
		body.position = Vector3(0, 0.5, i * 8.0)
		get_root().add_child(body)
		_bodies.append(body)

func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick == 1:
		_add_bodies(true)
	elif _tick == 20:
		_add_bodies(false)
	if _tick < 140:
		return false
	var ok := _pairs.size() > 0
	for i in CASES.size():
		var rid := _bodies[i].get_physics_rid()
		var widest := 0.0
		for pair in _pairs:
			widest = maxf(widest, PhysicsServer3D.soft_body_get_point_global_position(rid, pair.x).distance_to(PhysicsServer3D.soft_body_get_point_global_position(rid, pair.y)))
		var fine: bool = (widest < 0.001) == CASES[i][2]
		print("[seams] %s: weld_seams %s, %s: widest gap %.4f m" % ["ok" if fine else "WRONG", CASES[i][0], "solid" if CASES[i][1] else "hollow", widest])
		ok = ok and fine
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return true
