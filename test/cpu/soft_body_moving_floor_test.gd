extends SceneTree

# A solid CPU soft body (the physx_soft_solid metadata) rides along on a moving AnimatableBody3D and keeps its shape. A
# hollow one stays behind, as Godot's Jolt soft bodies do.

const SPEED := 1.0

var _floors: Array[AnimatableBody3D] = []
var _bodies: Array[SoftBody3D] = []
var _tick := 0
var _start: Array[float] = []

func _initialize() -> void:
	for i in 2:
		var ground := AnimatableBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(20, 1, 4)
		shape.shape = box
		ground.add_child(shape)
		ground.position = Vector3(0, -0.5, i * 10.0)
		ground.sync_to_physics = false
		get_root().add_child(ground)
		_floors.append(ground)
		var body := SoftBody3D.new()
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.25
		mesh.height = 1.6
		mesh.radial_segments = 16
		mesh.rings = 6
		body.mesh = mesh
		body.linear_stiffness = 0.05
		body.pressure_coefficient = 1.0
		body.simulation_precision = 10
		body.set_meta("physx_soft_mode", "cpu")
		body.set_meta("physx_soft_solid", i == 1)
		body.transform = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, 0.6, i * 10.0))
		get_root().add_child(body)
		_bodies.append(body)

func _bounds(i: int) -> AABB:
	return PhysicsServer3D.soft_body_get_bounds(_bodies[i].get_physics_rid())

func _physics_process(delta: float) -> bool:
	_tick += 1
	if _tick > 90:
		for ground in _floors:
			ground.position.x += SPEED * delta
	if _tick == 150:
		for i in 2:
			_start.append(_bounds(i).get_center().x)
	if _tick < 270:
		return false
	var ok := true
	for i in 2:
		var size := _bounds(i).size
		var moved := _bounds(i).get_center().x - _start[i]
		print("[floor] %s: moved %.2f m of %.2f, size (%.2f, %.2f, %.2f)" % ["solid" if i == 1 else "hollow", moved, SPEED * 2.0, size.x, size.y, size.z])
		ok = ok and absf(moved - (SPEED * 2.0 if i == 1 else 0.0)) < 0.2
	ok = ok and _bounds(1).size.y > 0.42 and _bounds(1).size.y < 0.56 and absf(_bounds(1).size.x - 1.6) < 0.1
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return true
