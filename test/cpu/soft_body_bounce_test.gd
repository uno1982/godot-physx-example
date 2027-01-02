extends SceneTree

# A CPU soft body uses the bounce of the surface it lands on, as Godot's Jolt soft bodies do: each vertex bounces by
# itself, so it shows in fast landings and hardly at all in slow ones. The 60 m drops land too fast for the solver's own
# contacts. Each number is the average of several drops, since one landing differs a lot from the next.

const DROPS := 6
const TICKS := 420
# height, bounce
const CASES := [[3.0, 0.8], [25.0, 0.0], [25.0, 0.8], [60.0, 0.0], [60.0, 0.8]]

var _bodies: Array[SoftBody3D] = []
var _heights: Array[float] = []
var _landed: Array[bool] = []
var _rise: Array[float] = []
var _lowest := INF
var _tick := 0

func _initialize() -> void:
	for c in CASES.size():
		for d in DROPS:
			var at := Vector3(d * 10.0, 0, c * 10.0)
			var floor_body := StaticBody3D.new()
			var shape := CollisionShape3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(8, 2, 8)
			shape.shape = box
			floor_body.add_child(shape)
			floor_body.physics_material_override = PhysicsMaterial.new()
			floor_body.physics_material_override.bounce = CASES[c][1]
			floor_body.position = at + Vector3.DOWN
			get_root().add_child(floor_body)
			var body := SoftBody3D.new()
			var mesh := SphereMesh.new()
			mesh.radius = 0.5
			mesh.height = 1.0
			mesh.radial_segments = 16
			mesh.rings = 8
			body.mesh = mesh
			body.linear_stiffness = 0.5
			body.pressure_coefficient = 1.0
			body.set_meta("physx_soft_mode", "cpu")
			body.set_meta("physx_soft_solid", false)
			var height: float = CASES[c][0] * (1.0 + 0.02 * d)
			body.position = at + Vector3.UP * (0.5 + height)
			get_root().add_child(body)
			_bodies.append(body)
			_heights.append(height)
			_landed.append(false)
			_rise.append(0.0)

func _physics_process(_delta: float) -> bool:
	_tick += 1
	if _tick < 3:
		return false
	for i in _bodies.size():
		var y := PhysicsServer3D.soft_body_get_bounds(_bodies[i].get_physics_rid()).position.y
		_lowest = minf(_lowest, y)
		if y < 0.1:
			_landed[i] = true
		if _landed[i]:
			_rise[i] = maxf(_rise[i], y / _heights[i])
	if _tick < TICKS:
		return false
	var average: Array[float] = []
	for c in CASES.size():
		var sum := 0.0
		for d in DROPS:
			sum += _rise[c * DROPS + d]
		average.append(sum / DROPS)
		print("[bounce] %.0f m, bounce %.1f: rebounds to %.2f of the height" % [CASES[c][0], CASES[c][1], average[c]])
	print("[bounce] lowest %.2f m, all landed: %s" % [_lowest, not _landed.has(false)])
	var ok := not _landed.has(false) and _lowest > -0.2
	ok = ok and average[0] < 0.1
	ok = ok and average[2] > average[1] + 0.15 and average[2] < 1.0
	ok = ok and average[4] > average[3] + 0.15 and average[4] < 1.0
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return true
