extends SceneTree

# A CPU soft body, hollow or solid, pushes rigid bodies: one sliding into a crate hands it its momentum, except when the
# crate's mask leaves it out. One lying on a crate lets both sleep, and one carries a crate until it's freed.

const SPEED := 3.0
const MASS := 2.0
const CRATE := 1.0

var _soft: Array[SoftBody3D] = []
var _crates: Array[RigidBody3D] = []
var _resting: SoftBody3D
var _under: RigidBody3D
var _support: SoftBody3D
var _on_top: RigidBody3D
var _tick := 0
var _ok := true

func _initialize() -> void:
	var ground := StaticBody3D.new()
	_shape(ground, Vector3(100, 1, 100))
	ground.position.y = -0.5
	ground.physics_material_override = PhysicsMaterial.new()
	ground.physics_material_override.friction = 0.0
	get_root().add_child(ground)
	var rough := StaticBody3D.new()
	_shape(rough, Vector3(20, 1, 20))
	rough.position = Vector3(0, -0.5, 125)
	get_root().add_child(rough)
	for i in 3: # hollow, solid, solid and left out by the crate's mask
		_soft.append(_ball(i > 0, Vector3(-2, 0.45, i * 4.0)))
		_crates.append(_crate(CRATE, Vector3(0, 0.3, i * 4.0)))
	_soft[2].collision_layer = 2
	_soft[2].collision_mask = 1
	_under = _crate(20.0, Vector3(0, 0.3, 120))
	_resting = _ball(true, Vector3(0, 1.1, 120))
	_support = _ball(true, Vector3(0, 0.45, 130))
	var block := BoxMesh.new() # a flat top
	block.size = Vector3(1.6, 0.8, 1.6)
	block.subdivide_width = 5
	block.subdivide_depth = 5
	block.subdivide_height = 2
	_support.mesh = block
	_support.total_mass = 30.0
	_support.linear_stiffness = 0.5
	_on_top = _crate(1.0, Vector3(0, 1.25, 130))

func _shape(body: CollisionObject3D, size: Vector3) -> void:
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)

func _ball(solid: bool, at: Vector3) -> SoftBody3D:
	var body := SoftBody3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.4
	mesh.height = 0.8
	mesh.radial_segments = 16
	mesh.rings = 8
	body.mesh = mesh
	body.total_mass = MASS
	body.linear_stiffness = 0.3
	body.pressure_coefficient = 20.0
	body.simulation_precision = 10
	body.set_meta("physx_soft_mode", "cpu")
	body.set_meta("physx_soft_solid", solid)
	body.position = at
	get_root().add_child(body)
	return body

func _crate(mass: float, at: Vector3) -> RigidBody3D:
	var body := RigidBody3D.new()
	_shape(body, Vector3(0.8, 0.6, 0.8))
	body.mass = mass
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.position = at
	get_root().add_child(body)
	return body

func _check(passed: bool, what: String) -> void:
	print("[push] %s: %s" % ["ok" if passed else "WRONG", what])
	_ok = _ok and passed

func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick == 20:
		for body in _soft:
			PhysicsServer3D.soft_body_apply_central_impulse(body.get_physics_rid(), Vector3(SPEED * MASS, 0, 0))
	elif _tick == 100:
		for i in 3:
			var v := _crates[i].linear_velocity.x
			# (between a collision where the two stay together and a perfectly elastic one)
			if i < 2:
				_check(v > 1.6 and v < 4.2, "%s soft body of %.0f kg at %.0f m/s: a crate of %.0f kg leaves at %.2f m/s" % [["hollow", "solid"][i], MASS, SPEED, CRATE, v])
			else:
				_check(absf(v) < 0.01, "a crate that leaves it out of its mask stays: %.2f m/s" % v)
	elif _tick == 480:
		_check(_under.sleeping and PhysicsServer3D.soft_body_get_state(_resting.get_physics_rid(), PhysicsServer3D.BODY_STATE_SLEEPING), "a soft body on a crate: both sleep")
		_check(_on_top.position.y > 0.95, "a crate lies on a soft body, at %.2f m" % _on_top.position.y)
		_support.queue_free()
	elif _tick == 540:
		_check(_on_top.position.y < 0.4, "it falls when the soft body is freed, to %.2f m" % _on_top.position.y)
		print("PASS" if _ok else "FAIL")
		quit(0 if _ok else 1)
		return true
	return false
