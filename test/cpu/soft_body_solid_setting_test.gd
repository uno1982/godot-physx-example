extends SceneTree

# physics/physx_3d/soft_body/cpu_solid fills CPU soft bodies, the physx_soft_solid metadata overrides it per body, and a
# sheet stays a sheet. A solid capsule lying on the floor keeps its thickness, a hollow one this limp goes flat.

const SETTING := "physics/physx_3d/soft_body/cpu_solid"
# setting, metadata (null: none), solid expected
const CASES := [[false, null, false], [false, true, true], [true, null, true], [true, false, false]]

var _bodies: Array[SoftBody3D] = []
var _sheet: SoftBody3D
var _tick := 0
var _ok := true

func _initialize() -> void:
	_check(ProjectSettings.has_setting(SETTING) and ProjectSettings.get_setting(SETTING) == false, "the setting is there, off")
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 40)
	shape.shape = box
	ground.add_child(shape)
	ground.position.y = -0.5
	get_root().add_child(ground)

# The setting is read when a body is built, which the node does again on its first draw: it stays as it is for a while.
func _add_bodies(setting: bool) -> void:
	ProjectSettings.set_setting(SETTING, setting)
	for i in CASES.size():
		if CASES[i][0] != setting:
			continue
		var mesh := CapsuleMesh.new()
		mesh.radius = 0.25
		mesh.height = 1.6
		mesh.radial_segments = 16
		mesh.rings = 6
		_bodies.append(_add(mesh, CASES[i][1], Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, 0.3, i * 3.0))))
	if not setting:
		return
	var plane := PlaneMesh.new()
	plane.subdivide_width = 6
	plane.subdivide_depth = 6
	_sheet = _add(plane, null, Transform3D(Basis(), Vector3(0, 0.3, 14)))

func _add(mesh: Mesh, solid: Variant, at: Transform3D) -> SoftBody3D:
	var body := SoftBody3D.new()
	body.mesh = mesh
	body.linear_stiffness = 0.05
	body.simulation_precision = 10
	body.set_meta("physx_soft_mode", "cpu")
	if solid != null:
		body.set_meta("physx_soft_solid", solid)
	body.transform = at
	get_root().add_child(body)
	return body

func _check(passed: bool, what: String) -> void:
	print("[solid] %s: %s" % ["ok" if passed else "WRONG", what])
	_ok = _ok and passed

func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick == 1:
		_add_bodies(false)
	elif _tick == 20:
		_add_bodies(true)
	if _tick < 140:
		return false
	for i in CASES.size():
		var thick := PhysicsServer3D.soft_body_get_bounds(_bodies[i].get_physics_rid()).size.y
		_check((thick > 0.4) == CASES[i][2], "setting %s, metadata %s: %.2f m thick" % [CASES[i][0], CASES[i][1], thick])
	var sheet := PhysicsServer3D.soft_body_get_bounds(_sheet.get_physics_rid())
	_check(sheet.size.y < 0.05 and absf(sheet.size.x - 2.0) < 0.1 and sheet.position.y > -0.02, "a sheet with the setting on lies on the floor")
	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
	return true
