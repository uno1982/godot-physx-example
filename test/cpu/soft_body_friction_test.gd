extends SceneTree

# A CPU soft body takes the friction of what it touches: on a 20 degree slope it slides down one with a friction of 0.1
# and stays on one with a friction of 1.

const FRICTION := [0.1, 1.0]

var _bodies: Array[SoftBody3D] = []
var _start: Array[Vector3] = []
var _tick := 0

func _initialize() -> void:
	for i in 2:
		var slope := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(30, 1, 4)
		shape.shape = box
		slope.add_child(shape)
		slope.physics_material_override = PhysicsMaterial.new()
		slope.physics_material_override.friction = FRICTION[i]
		var tilt := Basis(Vector3.BACK, deg_to_rad(20))
		slope.transform = Transform3D(tilt, Vector3(0, 0, i * 10.0) - tilt.y * 0.5)
		get_root().add_child(slope)
		var body := SoftBody3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.0, 0.4, 1.0)
		mesh.subdivide_width = 4
		mesh.subdivide_depth = 4
		mesh.subdivide_height = 1
		body.mesh = mesh
		body.linear_stiffness = 0.5
		body.pressure_coefficient = 1.0
		body.set_meta("physx_soft_mode", "cpu")
		body.set_meta("physx_soft_solid", true)
		body.transform = Transform3D(tilt, Vector3(0, 0, i * 10.0) + tilt.y * 0.25)
		get_root().add_child(body)
		_bodies.append(body)

func _center(i: int) -> Vector3:
	return PhysicsServer3D.soft_body_get_bounds(_bodies[i].get_physics_rid()).get_center()

func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick == 30:
		for i in 2:
			_start.append(_center(i))
	if _tick < 120:
		return false
	var slid: Array[float] = []
	for i in 2:
		slid.append(_start[i].distance_to(_center(i)))
		print("[friction] %.1f: slid %.2f m" % [FRICTION[i], slid[i]])
	var ok := slid[0] > 1.5 and slid[1] < 0.1
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return true
