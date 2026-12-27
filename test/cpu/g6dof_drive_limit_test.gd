extends SceneTree

# Generic6DOFJoint3D's drive limits (uno1982/godot#46): PARAM_LINEAR_DRIVE_FORCE_LIMIT and
# PARAM_ANGULAR_DRIVE_TORQUE_LIMIT, which replace the deprecated motor force limits and apply to motors and springs
# alike. A static body and a 1 kg body without gravity, one free axis driven, a constant push for one second:
#   linear motor (target 0), 40 N limit: a 100 N push moves the body about 30.5 m, a 20 N push doesn't move it, whether
#   the limit comes from the drive parameter, the deprecated motor one, or both;
#   angular motor (target 0, inertia 1), 40 Nm limit from the drive parameter: a 70 Nm torque spins it to 30 rad/s;
#   linear spring (stiffness 1000, damping 60), 40 N limit from the drive parameter: a 100 N push carries it ~30.5 m;
#   the server returns what was set for the motor and drive parameters;
#   a motor limit of 0 is no force, as in Jolt: a linear motor left at its default limit (0) and no drive limit lets a
#   100 N push carry the body ~50.8 m, an angular motor at limit 0 lets a 70 Nm torque spin it up to the angular speed cap
#   (47.1 rad/s, as in Jolt), and a hinge
#   motor at max impulse 0 doesn't hold against a 5 Nm torque (5 rad/s after a second).
# PhysX only; headless.

const NEW := Generic6DOFJoint3D.PARAM_LINEAR_DRIVE_FORCE_LIMIT
const OLD := Generic6DOFJoint3D.PARAM_LINEAR_MOTOR_FORCE_LIMIT
const ANG_NEW := Generic6DOFJoint3D.PARAM_ANGULAR_DRIVE_TORQUE_LIMIT

var failures := 0
var cases := []
var frame := 0


func _check(ok: bool, what: String) -> void:
	print("[g6dof_drive] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _pair(at: float) -> Array:
	var holder := Node3D.new()
	holder.position.x = at
	var a := StaticBody3D.new()
	a.collision_layer = 0
	a.collision_mask = 0
	var b := RigidBody3D.new()
	b.mass = 1.0
	b.gravity_scale = 0.0
	b.can_sleep = false
	b.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	b.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	for n in [a, b]:
		var s := CollisionShape3D.new()
		s.shape = SphereShape3D.new()
		s.shape.radius = 0.1
		n.add_child(s)
		holder.add_child(n)
	var j := Generic6DOFJoint3D.new()
	holder.add_child(j)
	root.add_child(holder)
	return [a, b, j]


func _joined(p: Array) -> void:
	var j: Generic6DOFJoint3D = p[2]
	j.node_a = j.get_path_to(p[0])
	j.node_b = j.get_path_to(p[1])


func _initialize() -> void:
	if ProjectSettings.get_setting("physics/3d/physics_engine") != "PhysX":
		print("SKIP: PhysX only")
		quit(0)
		return
	for push in [100.0, 20.0]:
		for c in [["drive limit", [NEW]], ["motor limit", [OLD]], ["both", [NEW, OLD]]]:
			var p := _pair(cases.size() * 10.0)
			var j: Generic6DOFJoint3D = p[2]
			j.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, false)
			j.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_MOTOR, true)
			j.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_MOTOR_TARGET_VELOCITY, 0.0)
			for param in c[1]:
				j.set_param_z(param, 40.0)
			_joined(p)
			cases.append({ "kind": "linear motor", "name": c[0], "push": push, "body": p[1], "joint": j })
	# Angular motor about X, torque limited by the drive parameter only.
	var pa := _pair(cases.size() * 10.0)
	var ja: Generic6DOFJoint3D = pa[2]
	(pa[1] as RigidBody3D).inertia = Vector3.ONE
	ja.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)
	ja.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
	ja.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, 0.0)
	ja.set_param_x(ANG_NEW, 40.0)
	_joined(pa)
	cases.append({ "kind": "angular motor", "name": "drive limit", "push": 70.0, "body": pa[1], "joint": ja })
	# Linear spring on Z, force limited by the drive parameter only.
	var ps := _pair(cases.size() * 10.0)
	var js: Generic6DOFJoint3D = ps[2]
	js.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, false)
	js.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_SPRING, true)
	js.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_SPRING_STIFFNESS, 1000.0)
	js.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_SPRING_DAMPING, 60.0)
	js.set_param_z(NEW, 40.0)
	_joined(ps)
	cases.append({ "kind": "linear spring", "name": "drive limit", "push": 100.0, "body": ps[1], "joint": js })
	# Motor limits of 0: no force.
	var pn := _pair(cases.size() * 10.0)
	var jn: Generic6DOFJoint3D = pn[2]
	jn.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_LIMIT, false)
	jn.set_flag_z(Generic6DOFJoint3D.FLAG_ENABLE_LINEAR_MOTOR, true)
	jn.set_param_z(Generic6DOFJoint3D.PARAM_LINEAR_MOTOR_TARGET_VELOCITY, 0.0)
	_joined(pn)
	cases.append({ "kind": "zero linear", "name": "no limit set", "push": 100.0, "body": pn[1], "joint": jn })
	var pz := _pair(cases.size() * 10.0)
	var jz: Generic6DOFJoint3D = pz[2]
	(pz[1] as RigidBody3D).inertia = Vector3.ONE
	jz.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_ANGULAR_LIMIT, false)
	jz.set_flag_x(Generic6DOFJoint3D.FLAG_ENABLE_MOTOR, true)
	jz.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_TARGET_VELOCITY, 0.0)
	jz.set_param_x(Generic6DOFJoint3D.PARAM_ANGULAR_MOTOR_FORCE_LIMIT, 0.0)
	_joined(pz)
	cases.append({ "kind": "zero angular", "name": "limit 0", "push": 70.0, "body": pz[1], "joint": jz })
	# A hinge about its local Z (the hinge axis), motor target 0, max impulse 0.
	var holder := Node3D.new()
	holder.position.x = cases.size() * 10.0
	var ha := StaticBody3D.new()
	ha.collision_layer = 0
	ha.collision_mask = 0
	var hb := RigidBody3D.new()
	hb.mass = 1.0
	hb.inertia = Vector3.ONE
	hb.gravity_scale = 0.0
	hb.can_sleep = false
	hb.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	for n in [ha, hb]:
		var hs := CollisionShape3D.new()
		hs.shape = SphereShape3D.new()
		hs.shape.radius = 0.1
		n.add_child(hs)
		holder.add_child(n)
	var h := HingeJoint3D.new()
	holder.add_child(h)
	root.add_child(holder)
	h.set_flag(HingeJoint3D.FLAG_ENABLE_MOTOR, true)
	h.set_param(HingeJoint3D.PARAM_MOTOR_TARGET_VELOCITY, 0.0)
	h.set_param(HingeJoint3D.PARAM_MOTOR_MAX_IMPULSE, 0.0)
	h.node_a = h.get_path_to(ha)
	h.node_b = h.get_path_to(hb)
	cases.append({ "kind": "zero hinge", "name": "max impulse 0", "push": 5.0, "body": hb, "joint": h })


func _physics_process(_delta: float) -> bool:
	if frame == Engine.physics_ticks_per_second:
		_report()
		return true
	for c in cases:
		var b: RigidBody3D = c.body
		if c.kind == "angular motor" or c.kind == "zero angular":
			b.apply_torque(Vector3(c.push, 0, 0))
		elif c.kind == "zero hinge":
			b.apply_torque(Vector3(0, 0, c.push))
		else:
			b.apply_central_force(Vector3(0, 0, c.push))
	frame += 1
	return false


func _report() -> void:
	for c in cases:
		var b: RigidBody3D = c.body
		if c.kind == "linear motor":
			var z := b.position.z
			print("[g6dof_drive] %s, %s, push %d N: z %.3f m" % [c.kind, c.name, c.push, z])
			if c.push > 40.0:
				_check(absf(z - 30.5) < 2.0, "%s %s: a 100 N push against a 40 N limit moves it ~30.5 m" % [c.kind, c.name])
			else:
				_check(absf(z) < 0.05, "%s %s: a 20 N push against a 40 N limit doesn't move it" % [c.kind, c.name])
		elif c.kind == "angular motor":
			var w := b.angular_velocity.x
			print("[g6dof_drive] %s, %s: w %.3f rad/s" % [c.kind, c.name, w])
			_check(absf(w - 30.0) < 2.0, "angular motor drive limit: 70 Nm against 40 Nm spins it to ~30 rad/s")
		elif c.kind == "linear spring":
			var z := b.position.z
			print("[g6dof_drive] %s, %s: z %.3f m" % [c.kind, c.name, z])
			_check(z > 25.0, "linear spring drive limit: a 100 N push against a 40 N limit carries it far (~30.5 m)")
		elif c.kind == "zero linear":
			var z := b.position.z
			print("[g6dof_drive] %s, %s: z %.3f m" % [c.kind, c.name, z])
			_check(absf(z - 50.8) < 2.0, "linear motor at the default limit 0: no force, a 100 N push carries it ~50.8 m (as in Jolt)")
		elif c.kind == "zero angular":
			var w := b.angular_velocity.x
			print("[g6dof_drive] %s, %s: w %.3f rad/s" % [c.kind, c.name, w])
			_check(absf(w - 47.12) < 1.0, "angular motor at limit 0: no torque, 70 Nm spins it up to the 47.1 rad/s speed cap")
		else:
			var w := b.angular_velocity.z
			print("[g6dof_drive] %s, %s: w %.3f rad/s" % [c.kind, c.name, w])
			_check(absf(w - 5.0) < 0.5, "hinge motor at max impulse 0: no torque, 5 Nm spins it to ~5 rad/s (as in Jolt)")
	# The server keeps what was set.
	var rid: RID = cases[0].joint.get_rid()
	var got := PhysicsServer3D.generic_6dof_joint_get_param(rid, Vector3.AXIS_Z, PhysicsServer3D.G6DOF_JOINT_LINEAR_DRIVE_FORCE_LIMIT)
	_check(is_equal_approx(got, 40.0), "server returns the linear drive force limit (%s)" % got)
	rid = cases[1].joint.get_rid()
	got = PhysicsServer3D.generic_6dof_joint_get_param(rid, Vector3.AXIS_Z, PhysicsServer3D.G6DOF_JOINT_LINEAR_MOTOR_FORCE_LIMIT)
	_check(is_equal_approx(got, 40.0), "server returns the linear motor force limit (%s)" % got)
	var ang: Dictionary = cases[6]
	rid = ang.joint.get_rid()
	got = PhysicsServer3D.generic_6dof_joint_get_param(rid, Vector3.AXIS_X, PhysicsServer3D.G6DOF_JOINT_ANGULAR_DRIVE_TORQUE_LIMIT)
	_check(is_equal_approx(got, 40.0), "server returns the angular drive torque limit (%s)" % got)
	print("[g6dof_drive] %s" % ("PASS" if failures == 0 else "FAIL: %d" % failures))
	quit(0 if failures == 0 else 1)
