extends SceneTree

# Water of a script's own (a script extending PhysXWaterBody3D), PhysXBuoyancy3D.draft and PhysXBoat3D.follow_current.
# - A crate floats on the height a script gives, drifts with its current, and falls where the script says there is none.
# - With no water set, a body takes the first water that covers it.
# - With a draft, a crate, a ball, a log and a hull with its own points sit that deep at any mass.
# - A boat left alone drifts with the current only with follow_current; under way it's carried on top of its own speed.

const CURRENT := 2.0

var _t := 0
var _pass := true
var _bodies := {}


func _script(p_code: String) -> GDScript:
	var script := GDScript.new()
	script.source_code = "extends PhysXWaterBody3D\n" + p_code
	script.reload()
	return script


func _initialize() -> void:
	if not ClassDB.class_has_method("PhysXBuoyancy3D", "set_draft"):
		print("[script_water] FAIL: no PhysXBuoyancy3D.draft in this build")
		quit(1)
		return
	# A river 3 m up running along +X, none past x = 60; and still water at the node's height, far off.
	var river: Node3D = _script("""
func _sample_height(p: Vector3) -> float:
	return 3.0 if p.x < 60.0 else -INF
func _sample_velocity(_p: Vector3) -> Vector3:
	return Vector3(2.0, 0.0, 0.0)
func _covers(p: Vector3) -> bool:
	return p.z < 500.0
""").new()
	get_root().add_child(river)
	var pond: Node3D = _script("").new()
	pond.position.y = -5.0
	get_root().add_child(pond)

	var box := BoxShape3D.new()
	box.size = Vector3(1, 1, 1)
	var ball := SphereShape3D.new()
	ball.radius = 0.5
	var log_shape := CapsuleShape3D.new()
	log_shape.radius = 0.3
	log_shape.height = 2.6
	_float("drift", box, 300.0, Vector3(0, 3, 0)).get_child(1).linear_drag = 2000.0
	_float("off the end", box, 300.0, Vector3(64, 3, 0))
	_float("pond", box, 375.0, Vector3(0, -5, 600))
	for mass: float in [50.0, 800.0]:
		var z := 510.0 if mass < 100.0 else 520.0
		_float("crate %d kg" % mass, box, mass, Vector3(0, -5, z)).get_child(1).draft = 0.4
		_float("ball %d kg" % mass, ball, mass, Vector3(5, -5, z)).get_child(1).draft = 0.4
		_float("log %d kg" % mass, log_shape, mass, Vector3(10, -5, z), Basis(Vector3.BACK, PI * 0.5)).get_child(1).draft = 0.4
		var hull := _float("own points %d kg" % mass, box, mass, Vector3(15, -5, z))
		hull.get_child(1).sample_points = PackedVector3Array([Vector3(0.4, -0.5, 0.4), Vector3(-0.4, -0.5, 0.4), Vector3(0.4, -0.5, -0.4), Vector3(-0.4, -0.5, -0.4)])
		hull.get_child(1).draft = 0.4
	for follow: bool in [false, true]:
		for throttle: float in [0.0, 0.5]:
			var boat := _float("boat %s %.1f" % [follow, throttle], box, 300.0, Vector3(-200, 3, -100.0 - 20.0 * _bodies.size()), Basis(Vector3.UP, PI * 0.5))
			boat.get_child(1).linear_drag = 0.0
			var motor: Node3D = ClassDB.instantiate("PhysXBoat3D")
			motor.follow_current = follow
			motor.throttle = throttle
			motor.hull_linear_drag = Vector3(200, 200, 200) # quick to settle
			motor.propeller_position = Vector3(0, -0.45, -0.5)
			boat.add_child(motor)
			boat.axis_lock_angular_x = true
			boat.axis_lock_angular_z = true
			boat.axis_lock_angular_y = true
	for b: RigidBody3D in _bodies.values():
		get_root().add_child(b)
	physics_frame.connect(_physics)


func _float(p_name: String, p_shape: Shape3D, p_mass: float, p_at: Vector3, p_basis := Basis()) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = p_mass
	body.can_sleep = false
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE # only the water holds it back
	var cs := CollisionShape3D.new()
	cs.shape = p_shape
	body.add_child(cs)
	var buoyancy: Node3D = ClassDB.instantiate("PhysXBuoyancy3D")
	buoyancy.linear_drag = 1500.0
	body.add_child(buoyancy)
	body.transform = Transform3D(p_basis, p_at)
	_bodies[p_name] = body
	return body


func _physics() -> void:
	_t += 1
	if _t < 900:
		return
	var drift: RigidBody3D = _bodies["drift"]
	# 300 kg on three quarters of 1 m2: 0.4 m deep.
	_check(absf(drift.position.y - 3.1) < 0.02, "a crate floats on the script's height: %.3f m (3.1)" % drift.position.y)
	_check(absf(drift.linear_velocity.x - CURRENT) < 0.05, "and drifts with its current: %.2f m/s" % drift.linear_velocity.x)
	_check(_bodies["off the end"].position.y < -50.0, "no water where the script says -INF")
	_check(absf(_bodies["pond"].position.y + 5.0) < 0.02, "a body takes the water that covers it; unscripted, flat at the node: %.3f m (-5)" % _bodies["pond"].position.y)
	for kind: Array in [["crate", 0.5], ["ball", 0.5], ["log", 0.3], ["own points", 0.5]]:
		for mass in [50, 800]:
			var y: float = _bodies["%s %d kg" % [kind[0], mass]].position.y
			var deep: float = kind[1] - (y + 5.0)
			_check(absf(deep - 0.4) < 0.015, "%s of %d kg with a draft of 0.4 m: %.3f m deep" % [kind[0], mass, deep])
	var speed := func(p_follow: bool, p_throttle: float) -> float:
		return _bodies["boat %s %.1f" % [p_follow, p_throttle]].linear_velocity.x
	_check(absf(speed.call(false, 0.0)) < 0.05, "a boat left alone stays put without follow_current: %.2f m/s" % speed.call(false, 0.0))
	_check(absf(speed.call(true, 0.0) - CURRENT) < 0.2, "and drifts with it: %.2f m/s" % speed.call(true, 0.0))
	_check(absf(speed.call(true, 0.5) - speed.call(false, 0.5) - CURRENT) < 0.2, "under way, downstream: %.2f m/s against %.2f" % [speed.call(true, 0.5), speed.call(false, 0.5)])
	print("[script_water] %s" % ("PASS" if _pass else "FAIL"))
	quit(0 if _pass else 1)


func _check(p_ok: bool, p_what: String) -> void:
	print("[script_water]   %s: %s" % ["ok" if p_ok else "FAIL", p_what])
	_pass = _pass and p_ok
