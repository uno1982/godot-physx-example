extends SceneTree

# A point impulse on a CPU soft body moves the whole body as much as the same
# impulse applied centrally: momentum is impulse either way. Two equal sphere
# soft bodies float without gravity; A takes the impulse on one point, B at its
# center. After the body has carried the push through, A's center must move at
# about B's speed (it moved at about 1/N of it when the point's velocity change
# used the whole body's mass). The impulse stays small enough that the kicked
# point stays under the solver's 12 m/s speed cap, which clips harder pokes.

const IMPULSE := Vector3(0.1, 0, 0) # total_mass 2 -> 0.05 m/s

var _a: SoftBody3D
var _b: SoftBody3D
var _tick := 0
var _a_x0 := 0.0
var _b_x0 := 0.0

func _make_sphere_soft(pos: Vector3) -> SoftBody3D:
	var sb := SoftBody3D.new()
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 24
	m.rings = 12
	sb.mesh = m
	sb.total_mass = 2.0
	sb.simulation_precision = 8
	sb.linear_stiffness = 0.6
	sb.pressure_coefficient = 40.0
	sb.ray_pickable = false
	sb.position = pos
	return sb

func _center_x(sb: SoftBody3D) -> float:
	var b := PhysicsServer3D.soft_body_get_bounds(sb.get_physics_rid())
	return b.get_center().x

func _initialize() -> void:
	ProjectSettings.set_setting("physics/physx_3d/soft_body/mode", 1) # CPU solver
	var root := Node3D.new()
	_a = _make_sphere_soft(Vector3(0, 4, 0))
	_b = _make_sphere_soft(Vector3(0, 4, 6))
	root.add_child(_a)
	root.add_child(_b)
	get_root().add_child(root)

func _physics_process(_d: float) -> bool:
	_tick += 1
	if _tick == 1:
		PhysicsServer3D.area_set_param(get_root().world_3d.space, PhysicsServer3D.AREA_PARAM_GRAVITY, 0.0)
	elif _tick == 10:
		# The point farthest along -X, pushed toward +X.
		var verts: PackedVector3Array = _a.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var idx := 0
		for i in verts.size():
			if verts[i].x < verts[idx].x:
				idx = i
		PhysicsServer3D.soft_body_apply_point_impulse(_a.get_physics_rid(), idx, IMPULSE)
		PhysicsServer3D.soft_body_apply_central_impulse(_b.get_physics_rid(), IMPULSE)
	elif _tick == 40:
		_a_x0 = _center_x(_a)
		_b_x0 = _center_x(_b)
	elif _tick == 100:
		var dt := 60.0 / Engine.physics_ticks_per_second
		var va := (_center_x(_a) - _a_x0) / dt
		var vb := (_center_x(_b) - _b_x0) / dt
		print("[soft_impulse] point-impulse body %.3f m/s, central-impulse body %.3f m/s" % [va, vb])
		var ok := is_finite(va) and vb > 0.03 and va > 0.8 * vb and va < 1.25 * vb
		print("PASS" if ok else "FAIL")
		quit(0 if ok else 1)
	return false
