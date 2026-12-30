extends SceneTree

# CollisionObject3D.collision_priority: a body moved with body_test_motion() (a character's move_and_slide()) that
# overlaps two bodies is pushed out of the higher-priority one harder, as on Godot Physics and Jolt.
# - A box squeezed between two walls of equal priority: the reference (Jolt pushes it a little either way, as it
#   applies the walls' pushes one after the other).
# - Raise one wall's priority and the box is pushed further away from it than that; the other wall the other way round.
# - body_get_collision_priority() returns what was set.

const OVERLAP := 0.1 # how far each wall reaches into the box
const MIN_PUSH := 0.03

var _t := 0
var _ok := true
var _cases: Array = [] # [name, mover, left wall, right wall, expected sign]


func _check(cond: bool, msg: String) -> void:
	print("[collision_priority] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _box(pos: Vector3, size: Vector3, priority: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	body.add_child(cs)
	body.position = pos
	body.collision_priority = priority
	get_root().add_child(body)
	return body


func _case(name: String, left_priority: float, right_priority: float, sign: int) -> void:
	var z := _cases.size() * 10.0
	var mover := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3.ONE
	cs.shape = b
	mover.add_child(cs)
	mover.position = Vector3(0, 5, z)
	get_root().add_child(mover)
	# Walls 2 m wide, each reaching OVERLAP into the box from either side.
	var left := _box(Vector3(-1.5 + OVERLAP, 5, z), Vector3(2, 2, 2), left_priority)
	var right := _box(Vector3(1.5 - OVERLAP, 5, z), Vector3(2, 2, 2), right_priority)
	_cases.append([name, mover, left, right, sign])


func _travel(mover: CharacterBody3D) -> Vector3:
	var p := PhysicsTestMotionParameters3D.new()
	p.from = mover.global_transform
	p.motion = Vector3.ZERO
	p.margin = 0.001
	var r := PhysicsTestMotionResult3D.new()
	PhysicsServer3D.body_test_motion(mover.get_rid(), p, r)
	return r.get_travel()


func _initialize() -> void:
	_case("equal priorities", 1.0, 1.0, 0)
	_case("left wall priority 4", 4.0, 1.0, 1)
	_case("right wall priority 4", 1.0, 4.0, -1)


func _physics_process(_delta: float) -> bool:
	_t += 1
	if _t < 3:
		return false
	var wall: StaticBody3D = _cases[1][2]
	_check(is_equal_approx(PhysicsServer3D.body_get_collision_priority(wall.get_rid()), 4.0), "body_get_collision_priority() returns what was set")
	var reference := 0.0
	for c in _cases:
		var travel := _travel(c[1])
		print("[collision_priority]      %s: travel %s" % [c[0], travel])
		match int(c[4]):
			0:
				reference = travel.x
				_check(absf(travel.x) < MIN_PUSH, "%s: hardly pushed either way" % c[0])
			1:
				_check(travel.x > reference + MIN_PUSH, "%s: pushed away from the left wall (+x)" % c[0])
			-1:
				_check(travel.x < reference - MIN_PUSH, "%s: pushed away from the right wall (-x)" % c[0])
	print("[collision_priority] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
	return true
