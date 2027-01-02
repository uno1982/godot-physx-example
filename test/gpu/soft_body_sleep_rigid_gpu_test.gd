extends SceneTree

# GPU soft bodies resting among rigid bodies while another soft body stays
# awake: PhysX's GPU solver failed (CUDA error 700, every body frozen) once a
# sleeping one was touched by an awake rigid body. Bodies land on them, spawn
# inside them, get pushed and removed, and the awake one must keep moving.

var _soft: Array[SoftBody3D] = []
var _mover: SoftBody3D
var _rigid: Array[RigidBody3D] = []
var _t := 0
var _slept := 0
var _rng := RandomNumberGenerator.new()

func _blob(at: Vector3) -> SoftBody3D:
	var sb := SoftBody3D.new()
	var m := BoxMesh.new()
	m.size = Vector3.ONE * 0.8
	m.subdivide_width = 3
	m.subdivide_height = 3
	m.subdivide_depth = 3
	sb.mesh = m
	sb.total_mass = 2.0
	sb.simulation_precision = 10
	sb.pressure_coefficient = 60.0
	sb.position = at
	get_root().add_child(sb)
	return sb

func _ball(at: Vector3) -> void:
	var b := RigidBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = SphereShape3D.new()
	c.shape.radius = 0.17
	b.mass = 0.2
	b.add_child(c)
	b.position = at
	get_root().add_child(b)
	_rigid.append(b)

func _center(sb: SoftBody3D) -> Vector3:
	return PhysicsServer3D.soft_body_get_bounds(sb.get_physics_rid()).get_center()

func _asleep(sb: SoftBody3D) -> bool:
	return PhysicsServer3D.soft_body_get_state(sb.get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING)

func _initialize() -> void:
	ProjectSettings.set_setting("physics/physx_3d/soft_body/mode", 2) # force GPU
	_rng.seed = int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 1
	var fl := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(60, 1, 60)
	fl.add_child(cs)
	fl.position.y = -0.5
	get_root().add_child(fl)
	for i in 4:
		_soft.append(_blob(Vector3(i * 4.0, 1, 0)))
	_mover = _blob(Vector3(0, 1, 12))
	for i in 120:
		_ball(Vector3((i % 4) * 4.0 - 0.9 + (i / 4 % 6) * 0.36, 0.2 + (i / 24) * 0.36, 0.8 + (i / 4 % 3) * 0.1))

func _physics_process(_d: float) -> bool:
	_t += 1
	if _t == 3 and PhysicsServer3D.soft_body_get_bounds(_mover.get_physics_rid()).size == Vector3.ZERO:
		print("SKIP (no GPU volume; CUDA unavailable)")
		quit(0)
		return true
	if _t % 40 == 0:
		PhysicsServer3D.soft_body_apply_central_impulse(_mover.get_physics_rid(), Vector3(0, 6, 0))
	for sb in _soft:
		_slept += 1 if _asleep(sb) else 0
	if _t > 150 and _t < 1400 and _t % 25 == 0:
		var at := _center(_soft[_rng.randi() % 4])
		match _rng.randi() % 4:
			0: _ball(at + Vector3(_rng.randf_range(-0.3, 0.3), 1.2, 0)) # lands on it
			1: _ball(at + Vector3(0.42, 0.1, 0)) # spawns partly inside it
			2: _rigid[_rng.randi() % _rigid.size()].apply_central_impulse(Vector3(_rng.randf_range(-1, 1), 0.5, _rng.randf_range(-1, 1)))
			3: _rigid.pop_at(_rng.randi() % _rigid.size()).queue_free()
	if _t < 1500:
		return false
	# A failed GPU scene stands still: push the mover once more and see it rise.
	if _t == 1500:
		_last = _center(_mover).y
		PhysicsServer3D.soft_body_apply_central_impulse(_mover.get_physics_rid(), Vector3(0, 8, 0))
	_top = maxf(_top, _center(_mover).y)
	if _t == 1520:
		var ok := _top - _last > 0.1 and _slept > 100
		print("[sbgpu_rigid] the awake body rises %.2f m, the others slept %d body steps" % [_top - _last, _slept])
		print("PASS" if ok else "FAIL")
		quit(0 if ok else 1)
	return false

var _last := 0.0
var _top := 0.0
