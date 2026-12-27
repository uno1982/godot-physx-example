extends SceneTree

# A rigid body's speed caps (physics/physx_3d/simulation/max_linear_velocity, max_angular_velocity), Jolt's defaults:
# a free body set spinning at 100 rad/s spins at 2700 deg/s (~47.1 rad/s) after a few steps, one launched at 600 m/s
# moves at 500 m/s; one below both caps keeps its speed. PhysX only; headless.

var failures := 0
var _fast: RigidBody3D
var _slow: RigidBody3D
var frame := 0


func _check(ok: bool, what: String) -> void:
	print("[speed_cap] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _body(at: float) -> RigidBody3D:
	var b := RigidBody3D.new()
	b.gravity_scale = 0.0
	b.can_sleep = false
	b.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	b.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	b.position = Vector3(at, 0, 0)
	var s := CollisionShape3D.new()
	s.shape = SphereShape3D.new()
	b.add_child(s)
	root.add_child(b)
	return b


func _initialize() -> void:
	if ProjectSettings.get_setting("physics/3d/physics_engine") != "PhysX":
		print("SKIP: PhysX only")
		quit(0)
		return
	_fast = _body(0.0)
	_slow = _body(100.0)


func _physics_process(_delta: float) -> bool:
	frame += 1
	if frame == 2:
		_fast.linear_velocity = Vector3(0, 0, 600.0)
		_fast.angular_velocity = Vector3(0, 100.0, 0)
		_slow.linear_velocity = Vector3(0, 0, 20.0)
		_slow.angular_velocity = Vector3(0, 10.0, 0)
	if frame == 12:
		var cap := deg_to_rad(2700.0)
		print("[speed_cap] fast: %.2f m/s, %.3f rad/s; slow: %.2f m/s, %.3f rad/s" % [_fast.linear_velocity.length(), _fast.angular_velocity.length(), _slow.linear_velocity.length(), _slow.angular_velocity.length()])
		_check(absf(_fast.angular_velocity.length() - cap) < 0.5, "a body set spinning at 100 rad/s spins at the 2700 deg/s cap (%.1f rad/s)" % cap)
		_check(absf(_fast.linear_velocity.length() - 500.0) < 5.0, "a body launched at 600 m/s moves at the 500 m/s cap")
		_check(absf(_slow.angular_velocity.length() - 10.0) < 0.05 and absf(_slow.linear_velocity.length() - 20.0) < 0.05, "a body below both caps keeps its speed")
		print("[speed_cap] %s" % ("PASS" if failures == 0 else "FAIL: %d" % failures))
		quit(0 if failures == 0 else 1)
		return true
	return false
