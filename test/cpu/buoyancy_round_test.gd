extends SceneTree

# PhysXBuoyancy3D's default points on bodies that roll: a ball, a log (capsule) and a barrel (cylinder) lying on still water
# and held turned by 0, 90, 180 and 250 degrees about their length all float at the same height. (On default points fixed
# to the underside they sank by up to their own thickness once rolled over.) A barrel held upright floats half under when
# it weighs half the water it holds back. The ball and the log sink as deep as Archimedes says for their real shape (a
# light ball sits in the water, not on it). A capsule hull next to a PhysXBoat3D keeps its six points on the
# bottom. A crate floats at its draft upright, upside down and on its side, and one let go turned over, free to turn, does
# not end up under the water.

const TURNS := [0.0, 90.0, 180.0, 250.0]

var _bodies: Array[RigidBody3D] = []
var _names: Array[String] = []
var _t := 0
var _pass := true


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXBuoyancy3D"):
		print("SKIP: no PhysXBuoyancy3D in this build")
		quit(0)
		return
	var water: Node3D = ClassDB.instantiate("PhysXWaterSurface3D")
	water.wave_amplitude = 0.0
	get_root().add_child(water)
	var ball := SphereShape3D.new()
	ball.radius = 0.4
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 2.6
	var barrel := CylinderShape3D.new()
	barrel.radius = 0.3
	barrel.height = 1.0
	var row := 0
	for shape: Shape3D in [ball, capsule, barrel]:
		for i in TURNS.size():
			# Lying along X, turned about it.
			var basis := Basis(Vector3.RIGHT, deg_to_rad(TURNS[i])) * Basis(Vector3.BACK, PI * 0.5)
			_float(shape, basis, 60.0, Vector3(i * 5.0, 0.0, row * 5.0), "%s %d" % [shape.get_class(), TURNS[i]])
		row += 1
	_float(barrel, Basis(), 0.5 * PI * 0.09 * 1.0 * 1000.0, Vector3(0, 0, 20), "upright")
	var box := BoxShape3D.new()
	box.size = Vector3(1, 0.5, 1)
	for i in 3:
		_float(box, Basis(Vector3.RIGHT, [0.0, PI, PI * 0.5][i]), 100.0, Vector3(i * 5.0, 0, 25), ["crate", "crate upside down", "crate on its side"][i])
	for i in 3:
		var free := _float(box, Basis(Vector3(1, 0.3, 0.2).normalized(), [PI, 2.0, 1.2][i]), 100.0, Vector3(i * 5.0, 1.0, 30), "crate let go %d" % i)
		free.axis_lock_angular_x = false
		free.axis_lock_angular_y = false
		free.axis_lock_angular_z = false
	var hull := _float(capsule, Basis(Vector3.BACK, PI * 0.5), 60.0, Vector3(10, 0, 20), "boat")
	hull.add_child(ClassDB.instantiate("PhysXBoat3D"))
	for b in _bodies:
		get_root().add_child(b)
	physics_frame.connect(_physics)


func _float(p_shape: Shape3D, p_basis: Basis, p_mass: float, p_at: Vector3, p_name: String) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = p_mass
	body.can_sleep = false
	body.axis_lock_angular_x = true
	body.axis_lock_angular_y = true
	body.axis_lock_angular_z = true
	var cs := CollisionShape3D.new()
	cs.shape = p_shape
	body.add_child(cs)
	var buoyancy: Node = ClassDB.instantiate("PhysXBuoyancy3D")
	buoyancy.linear_drag = 4000.0
	body.add_child(buoyancy)
	body.transform = Transform3D(p_basis, p_at)
	_bodies.append(body)
	_names.append(p_name)
	return body


func _physics() -> void:
	_t += 1
	if _t < 900:
		return
	for shape in 3:
		var low := INF
		var high := -INF
		for i in TURNS.size():
			var y := _bodies[shape * TURNS.size() + i].global_position.y
			low = minf(low, y)
			high = maxf(high, y)
		_check(high - low < 0.01 and low > 0.0, "%s: center %.3f to %.3f m over the water in any turn" % [_names[shape * TURNS.size()], low, high])
	# 60 kg: the part of each under water holds back 0.06 m3.
	var cap := 0.4 - _bodies[0].global_position.y
	var held := PI * cap * cap * (1.2 - cap) / 3.0
	_check(absf(held - 0.06) < 0.002, "ball: %.3f m deep, holding back %.4f m3" % [cap, held])
	var c := _bodies[TURNS.size()].global_position.y / 0.3
	held = (acos(c) - c * sqrt(1.0 - c * c)) * 0.09 * (2.6 - 0.2)
	_check(absf(held - 0.06) < 0.002, "log: %.3f m deep, holding back %.4f m3" % [0.3 - c * 0.3, held])
	var n := 3 * TURNS.size()
	_check(absf(_bodies[n].global_position.y) < 0.05, "barrel upright at half its density: center %.3f m over the water" % _bodies[n].global_position.y)
	# The crate's draft: 100 kg over three quarters of 1 m2 = 0.133 m, its bottom 0.25 m under its center. On its side it's
	# 0.5 m wide and 1 m high: twice as deep.
	for i in 6:
		var y := _bodies[n + 1 + i].global_position.y
		var want := 0.5 - 0.2667 if i == 2 else 0.25 - 0.1333
		_check(absf(y - want) < (0.01 if i < 3 else 0.03), "%s: center %.3f m over the water, its up %s" % [_names[n + 1 + i], y, _bodies[n + 1 + i].global_basis.y.snappedf(0.01)])
	_check(_points(_bodies[n + 7]) == 6, "boat: %d default points" % _points(_bodies[n + 7]))
	print("[buoyancy_round] %s" % ("PASS" if _pass else "FAIL"))
	quit(0 if _pass else 1)


func _points(p_body: RigidBody3D) -> int:
	for c in p_body.get_children():
		if c.is_class("PhysXBuoyancy3D"):
			return c.get_effective_sample_points().size()
	return 0


func _check(p_ok: bool, p_what: String) -> void:
	print("[buoyancy_round]   %s: %s" % ["ok" if p_ok else "FAIL", p_what])
	_pass = _pass and p_ok
