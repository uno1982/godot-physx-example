extends SceneTree

# A CPU soft body dropped from 30 m falls as fast as gravity makes it (about
# 24 m/s at the plank, as on Jolt) and lands on a 5 cm plank instead of passing
# through it. A floor far below catches a body that tunneled.

const DROP_HEIGHT := 30.0

var _sb: SoftBody3D
var _tick := 0
var _prev_y := 0.0
var _peak_speed := 0.0

func _box(pos: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = pos
	return b

func _initialize() -> void:
	ProjectSettings.set_setting("physics/physx_3d/soft_body/mode", 1) # CPU solver
	var root := Node3D.new()
	root.add_child(_box(Vector3(0, -0.025, 0), Vector3(4, 0.05, 4))) # the plank
	root.add_child(_box(Vector3(0, -20.5, 0), Vector3(40, 1, 40))) # catches a tunneled body
	_sb = SoftBody3D.new()
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 24
	m.rings = 12
	_sb.mesh = m
	_sb.total_mass = 2.0
	_sb.simulation_precision = 8
	_sb.linear_stiffness = 0.6
	_sb.pressure_coefficient = 40.0
	_sb.ray_pickable = false
	_sb.position = Vector3(0, DROP_HEIGHT, 0)
	root.add_child(_sb)
	get_root().add_child(root)

func _bottom_and_center() -> Vector2:
	var b := PhysicsServer3D.soft_body_get_bounds(_sb.get_physics_rid())
	return Vector2(b.position.y, b.get_center().y)

func _physics_process(d: float) -> bool:
	_tick += 1
	var bc := _bottom_and_center()
	if _tick > 2 and bc.x > 0.2:
		_peak_speed = maxf(_peak_speed, (_prev_y - bc.y) / d)
	_prev_y = bc.y
	if _tick == 300:
		var ok := _peak_speed > 20.0 and bc.x > -0.3 and bc.y < 2.0
		print("[soft_drop] peak fall speed %.1f m/s, bottom %.2f m, center %.2f m" % [_peak_speed, bc.x, bc.y])
		print("PASS" if ok else "FAIL")
		quit(0 if ok else 1)
	return false
