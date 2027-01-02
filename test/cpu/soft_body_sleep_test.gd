extends SceneTree

# A CPU soft body at rest falls asleep and holds perfectly still, and wakes for
# an impulse, a rigid body landing on it, and its floor moving or going away.

var _root: Node3D
var _floors: Array[StaticBody3D] = []
var _blobs: Array[SoftBody3D] = []
var _before: Array[PackedVector3Array] = []
var _t := 0
var _ok := true

func _initialize() -> void:
	ProjectSettings.set_setting("physics/physx_3d/soft_body/mode", 1) # CPU solver
	_root = Node3D.new()
	# One blob per case, each on its own floor: impulse, ball, floor freed, floor lowered, left alone.
	for i in 5:
		var fl := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(4, 1, 4)
		cs.shape = bs
		fl.add_child(cs)
		fl.position = Vector3(i * 10.0, -0.5, 0)
		_root.add_child(fl)
		_floors.append(fl)
		var sb := SoftBody3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3.ONE * 0.8
		bm.subdivide_width = 3
		bm.subdivide_height = 3
		bm.subdivide_depth = 3
		sb.mesh = bm
		sb.total_mass = 1.4
		sb.simulation_precision = 10
		sb.pressure_coefficient = 50.0
		sb.linear_stiffness = 0.8
		sb.position = Vector3(i * 10.0, 0.45, 0)
		_root.add_child(sb)
		_blobs.append(sb)
	get_root().add_child(_root)

func _points(sb: SoftBody3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in sb.mesh.surface_get_array_len(0):
		out.append(PhysicsServer3D.soft_body_get_point_global_position(sb.get_physics_rid(), i))
	return out

func _asleep(i: int) -> bool:
	return PhysicsServer3D.soft_body_get_state(_blobs[i].get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING)

func _moved(i: int) -> float:
	var now := _points(_blobs[i])
	var far := 0.0
	for k in now.size():
		far = maxf(far, now[k].distance_to(_before[i][k]))
	return far

func _check(what: String, good: bool) -> void:
	print("[soft_sleep] %s: %s" % [what, "ok" if good else "FAIL"])
	_ok = _ok and good

func _physics_process(_d: float) -> bool:
	_t += 1
	if _t == 240:
		for i in 5:
			_check("blob %d asleep after 4 s" % i, _asleep(i))
			_before.append(_points(_blobs[i]))
	elif _t == 300:
		for i in 5:
			_check("blob %d still while asleep (%.6f m)" % [i, _moved(i)], _moved(i) == 0.0)
		PhysicsServer3D.soft_body_apply_central_impulse(_blobs[0].get_physics_rid(), Vector3(0, 4, 0))
		var ball := RigidBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = SphereShape3D.new()
		ball.add_child(cs)
		ball.mass = 5.0
		ball.position = Vector3(10, 2.5, 0)
		_root.add_child(ball)
		_floors[2].queue_free()
		_floors[3].position.y -= 1.0
	elif _t == 320:
		_check("impulse wakes it (%.2f m)" % _moved(0), _moved(0) > 0.1)
	elif _t == 360:
		_check("a ball landing wakes it", not _asleep(1) or _moved(1) > 0.01)
		_check("floor freed: it falls (%.2f m)" % _moved(2), _moved(2) > 1.0)
		_check("floor lowered: it follows (%.2f m)" % _moved(3), _moved(3) > 0.9)
		_check("the one left alone sleeps on", _asleep(4) and _moved(4) == 0.0)
	elif _t == 600:
		_check("the kicked one sleeps again", _asleep(0))
		print("PASS" if _ok else "FAIL")
		quit(0 if _ok else 1)
	return false
