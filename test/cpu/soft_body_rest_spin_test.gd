extends SceneTree

# A CPU soft body box resting on a floor stays put, as on Jolt: it must not turn
# in place by itself, must rest on the floor (not hover at its old 10 cm point
# radius), and a spin given to it must die out on the floor's friction.

var _sb: SoftBody3D
var _t := 0
var _heading0 := 0.0
var _rest_turn := 0.0
var _bottom := 0.0

func _initialize() -> void:
	ProjectSettings.set_setting("physics/physx_3d/soft_body/mode", 1) # CPU solver
	var root := Node3D.new()
	var fl := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(20, 1, 20)
	cs.shape = bs
	fl.add_child(cs)
	fl.position = Vector3(0, -0.5, 0)
	root.add_child(fl)
	_sb = SoftBody3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.8
	bm.subdivide_width = 3
	bm.subdivide_height = 3
	bm.subdivide_depth = 3
	_sb.mesh = bm
	_sb.total_mass = 1.4
	_sb.simulation_precision = 10
	_sb.pressure_coefficient = 50.0
	_sb.linear_stiffness = 0.8
	_sb.ray_pickable = false
	_sb.position = Vector3(0, 0.45, 0)
	root.add_child(_sb)
	get_root().add_child(root)

func _points() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in _sb.mesh.surface_get_array_len(0):
		out.append(PhysicsServer3D.soft_body_get_point_global_position(_sb.get_physics_rid(), i))
	return out

func _center(p: PackedVector3Array) -> Vector3:
	var c := Vector3()
	for v in p:
		c += v
	return c / p.size()

func _heading() -> float:
	# Vertex 0 of a BoxMesh is a corner: its bearing around the center.
	var p := _points()
	var r := p[0] - _center(p)
	return atan2(r.x, r.z)

func _physics_process(d: float) -> bool:
	_t += 1
	if _t == 120:
		_heading0 = _heading()
		var low := 1e9
		for v in _points():
			low = minf(low, v.y)
		_bottom = low
	elif _t == 300:
		_rest_turn = rad_to_deg(absf(angle_difference(_heading0, _heading())))
		# Spin it about Y at 5 rad/s.
		var p := _points()
		var c := _center(p)
		var mp := _sb.total_mass / p.size()
		for i in p.size():
			PhysicsServer3D.soft_body_apply_point_impulse(_sb.get_physics_rid(), i, Vector3(0, 5, 0).cross(p[i] - c) * mp)
	elif _t == 360:
		_heading0 = _heading()
	elif _t == 420:
		var late_rate := rad_to_deg(absf(angle_difference(_heading0, _heading()))) / (60 * d)
		print("[soft_rest] turned %.1f deg at rest over 3 s, lowest point %.3f m, spin 1-2 s after the kick %.1f deg/s" % [_rest_turn, _bottom, late_rate])
		var ok := _rest_turn < 2.0 and _bottom < 0.03 and late_rate < 5.0
		print("PASS" if ok else "FAIL")
		quit(0 if ok else 1)
	return false
