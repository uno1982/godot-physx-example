extends SceneTree

# Generic6DOFJoint3D.set_angular_target_rotation(): a body-space rotation (body B's relative to body A) the angular
# springs turn body B to, in place of the per-axis equilibrium angles. Each case: a static body A, a weightless box B
# on a turned joint (so its frames aren't the bodies' own), linear axes locked, angular limits off, springs on.
#   1. target: B settles at the target rotation (A is not turned, so B's own rotation);
#   2. equilibrium: B settles where get_angular_target_rotation() says the equilibrium angles put it;
#   3. that rotation given back as a target to a joint without equilibrium angles: B settles at the same place;
#   4. an equilibrium angle set after a target clears it (has_target_rotation false), as on Jolt;
#   5. equilibrium angles on all three axes: B settles where Jolt puts it (Jolt turns B's joint frame by the angles,
#      negated, composed Z * Y * X; B used to settle elsewhere, X * Y * Z).

const TICKS := 300
const TOLERANCE := 0.05 # radians
const JOINT_ROTATION := Vector3(0.4, -0.7, 0.25)
const EQUILIBRIUM := Vector3(0.6, -0.4, 0.3)

var failures := 0
var _tick := 0
var _root: Node3D
var _cases: Array = [] # [name, body, joint]
var _target := Quaternion(Vector3(0.3, 1.0, -0.5).normalized(), 0.9)


func _check(ok: bool, what: String) -> void:
	print("[g6dof_target] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _make(name: String, at: Vector3) -> Generic6DOFJoint3D:
	var a := StaticBody3D.new()
	a.position = at
	_root.add_child(a)
	var b := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.5, 0.5, 0.5)
	cs.shape = box
	b.add_child(cs)
	b.collision_layer = 0
	b.collision_mask = 0
	b.gravity_scale = 0.0
	b.can_sleep = false
	b.position = at
	_root.add_child(b)
	var j := Generic6DOFJoint3D.new()
	j.position = at
	j.rotation = JOINT_ROTATION
	_root.add_child(j)
	for axis in ["x", "y", "z"]:
		j.set("angular_limit_%s/enabled" % axis, false)
		j.set("angular_spring_%s/enabled" % axis, true)
		j.set("angular_spring_%s/stiffness" % axis, 50.0)
		j.set("angular_spring_%s/damping" % axis, 3.0)
	j.node_a = j.get_path_to(a)
	j.node_b = j.get_path_to(b)
	_cases.append([name, b, j])
	return j


func _angle(a: Quaternion, b: Quaternion) -> float:
	return 2.0 * acos(clampf(absf(a.normalized().dot(b.normalized())), 0.0, 1.0))


func _initialize() -> void:
	print("[g6dof_target] engine=%s" % ProjectSettings.get_setting("physics/3d/physics_engine", "?"))
	_root = Node3D.new()
	get_root().add_child(_root)
	_make("target", Vector3(0, 0, 0)).set_angular_target_rotation(_target)
	var eq := _make("equilibrium", Vector3(3, 0, 0))
	eq.set("angular_spring_x/equilibrium_point", 0.6)
	_make("target from equilibrium", Vector3(6, 0, 0))
	var cleared := _make("cleared", Vector3(9, 0, 0))
	cleared.set_angular_target_rotation(_target)
	cleared.set("angular_spring_y/equilibrium_point", 0.0)
	var three := _make("three axes", Vector3(12, 0, 0))
	three.set("angular_spring_x/equilibrium_point", EQUILIBRIUM.x)
	three.set("angular_spring_y/equilibrium_point", EQUILIBRIUM.y)
	three.set("angular_spring_z/equilibrium_point", EQUILIBRIUM.z)


func _physics_process(_d: float) -> bool:
	_tick += 1
	if _tick == 2:
		# The equilibrium's rotation, given to the third joint as a target.
		var q: Quaternion = (_cases[1][2] as Generic6DOFJoint3D).get_angular_target_rotation()
		print("[g6dof_target] equilibrium x 0.6 as a target: %s" % q)
		_check(_angle(q, Quaternion()) > 0.3, "get_angular_target_rotation() turns with the equilibrium angles")
		(_cases[2][2] as Generic6DOFJoint3D).set_angular_target_rotation(q)
	if _tick < TICKS:
		return false
	var rot := {}
	for c in _cases:
		rot[c[0]] = (c[1] as RigidBody3D).global_basis.get_rotation_quaternion()
		print("[g6dof_target] %s: B at %s" % [c[0], rot[c[0]]])
	var j0: Generic6DOFJoint3D = _cases[0][2]
	_check(j0.has_target_rotation() and _angle(j0.get_angular_target_rotation(), _target) < 1e-4, "get_angular_target_rotation() returns the target")
	var off := _angle(rot["target"], _target)
	print("[g6dof_target] target: off by %.4f rad" % off)
	_check(off < TOLERANCE, "B settles at the target rotation")
	var q_eq: Quaternion = (_cases[1][2] as Generic6DOFJoint3D).get_angular_target_rotation()
	off = _angle(rot["equilibrium"], q_eq)
	print("[g6dof_target] equilibrium: off by %.4f rad from its rotation" % off)
	_check(off < TOLERANCE, "with equilibrium angles, B settles at get_angular_target_rotation()")
	off = _angle(rot["target from equilibrium"], rot["equilibrium"])
	print("[g6dof_target] target from equilibrium: off by %.4f rad from the equilibrium joint's body" % off)
	_check(off < TOLERANCE, "that rotation as a target puts B in the same place")
	var jc: Generic6DOFJoint3D = _cases[3][2]
	_check(not jc.has_target_rotation(), "an equilibrium angle set afterwards clears the target")
	off = _angle(rot["cleared"], Quaternion())
	print("[g6dof_target] cleared: off by %.4f rad from unturned" % off)
	_check(off < TOLERANCE, "with the target cleared, B goes back to its equilibrium (unturned)")
	# Both bodies start unturned, so both joint frames are the joint's own rotation.
	var frame := Basis.from_euler(JOINT_ROTATION)
	var expected := (frame * Basis.from_euler(-EQUILIBRIUM, EULER_ORDER_ZYX) * frame.inverse()).get_rotation_quaternion()
	off = _angle(rot["three axes"], expected)
	print("[g6dof_target] three axes: off by %.4f rad from %s" % [off, expected])
	_check(off < TOLERANCE, "equilibrium angles on three axes: B settles where Jolt puts it")
	print("[g6dof_target] %s" % ("PASS" if failures == 0 else "FAIL: %d" % failures))
	quit(0 if failures == 0 else 1)
	return false
