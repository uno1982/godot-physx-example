extends SceneTree

# GPU cloths lying over rigid balls, one cloth kept moving: PhysX's GPU solver
# failed (CUDA error 700, everything frozen) once a sleeping cloth was touched
# by an awake rigid body. Balls are kicked and dropped; the scene must go on.

var _cloths: Array[PhysXCloth3D] = []
var _balls: Array[RigidBody3D] = []
var _t := 0
var _last := 0.0
var _rng := RandomNumberGenerator.new()

func _ball(at: Vector3) -> void:
	var b := RigidBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = SphereShape3D.new()
	c.shape.radius = 0.17
	b.mass = 0.2
	b.add_child(c)
	b.position = at
	get_root().add_child(b)
	_balls.append(b)

func _middle(c: PhysXCloth3D) -> Vector3:
	var sum := Vector3()
	var points: PackedVector3Array = c.get_vertex_positions()
	for p in points:
		sum += p
	return sum / maxi(points.size(), 1)

func _initialize() -> void:
	_rng.seed = int(OS.get_environment("SEED")) if OS.has_environment("SEED") else 2
	var fl := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	cs.shape.size = Vector3(60, 1, 60)
	fl.add_child(cs)
	fl.position.y = -0.5
	get_root().add_child(fl)
	for i in 5:
		var c := PhysXCloth3D.new()
		c.simulation_mode = PhysXCloth3D.SIM_GPU
		c.pin_mode = PhysXCloth3D.PIN_NONE
		c.rotation_degrees.x = -90
		c.position = Vector3(i * 4.0, 1.5, 0)
		get_root().add_child(c)
		_cloths.append(c)
		for k in 12:
			_ball(Vector3(i * 4.0 - 0.6 + (k % 4) * 0.4, 0.2, -0.4 + (k / 4) * 0.4))

func _physics_process(_d: float) -> bool:
	_t += 1
	if _t > 200 and _t < 1200 and _t % 20 == 0:
		_balls[_rng.randi() % 48].apply_central_impulse(Vector3(_rng.randf_range(-0.6, 0.6), 0.5, _rng.randf_range(-0.6, 0.6)))
		if _t % 100 == 0:
			_ball(Vector3(_rng.randi() % 4 * 4.0, 2.0, 0))
	if _t == 1200:
		_ball(Vector3(30, 5, 0))
	if _t == 1230:
		# A failed GPU scene stands still: the last ball must have fallen.
		_last = _balls.back().position.y
		var ok := _last < 4.0
		print("[cloth_rigid] the last ball fell to y %.2f of 5, cloth at %s" % [_last, _middle(_cloths[0])])
		print("PASS" if ok else "FAIL")
		quit(0 if ok else 1)
	return false
