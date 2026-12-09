extends SceneTree

# A boat's wake on a PhysXFlowingWater3D: the demo boat (PhysXWaterWake3D) held at 3 m/s on a still lake 2.5 m deep, where
# long waves travel at 5 m/s, read back from the material's ripple_tex:
#   behind, off to the sides  diverging waves, as behind any slow boat. Only water whose short waves are slower than its long
#                             ones (body_ripple_dispersion) has them: the same run with it off must leave waves less than half as high;
#   ahead                     next to nothing;
#   foam                      along the hull's track, and spreading: farther back it fills the gap between the two bands.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_wake_test.gd

const N := 160
const CELL := 0.5
const SPEED := 3.0
const TICKS := 420

var _t := 0
var _pass := true
var _water: Node3D
var _boat: RigidBody3D
var _behind: Array[float] = []


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flowing_wake] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D") or not ClassDB.class_has_method("PhysXFlowingWater3D", "set_body_ripple_dispersion"):
		print("[flowing_wake] FAIL: PhysXFlowingWater3D has no body_ripple_dispersion")
		quit(1)
		return
	_water = ClassDB.instantiate("PhysXFlowingWater3D")
	_water.grid_resolution = N
	_water.cell_size = CELL
	_water.water_level = 0.0
	_water.fill_on_start = true
	_water.position = Vector3(0, -2.5, 0)
	_water.wind_speed = 0.0
	get_root().add_child(_water)
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.position = Vector3(0, 25, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	_launch()
	cam.make_current()
	physics_frame.connect(_physics)


func _launch() -> void:
	_boat = (load("res://demo/common/boat/boat.tscn") as PackedScene).instantiate()
	_boat.set_script(null) # no player controller; the test pushes it
	_boat.position = Vector3(0, 0.05, -11)
	get_root().add_child(_boat)
	for c in _boat.find_children("*", "Camera3D", true, false):
		(c as Camera3D).current = false


func _physics() -> void:
	_t += 1
	if _t == 5 and not _water.is_simulating():
		print("[flowing_wake] SKIP: no RenderingDevice (run with a window)")
		quit(0)
		return
	if _boat != null:
		_boat.linear_velocity = Vector3(0.0, _boat.linear_velocity.y, SPEED)
		_boat.angular_velocity.y = 0.0
	if _t != TICKS:
		return
	_measure(_water.body_ripple_dispersion)
	_boat.free()
	_boat = null
	if _behind.size() == 2:
		if _behind[0] < 2.0 * _behind[1]:
			_fail("waves to the sides with dispersion %.4f m, without %.4f m (want twice as high)" % _behind)
		print("[flowing_wake] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
		return
	# Again without dispersion, on fresh ripples.
	_water.body_ripples = false
	await physics_frame
	await physics_frame
	_water.body_ripples = true
	_water.body_ripple_dispersion = false
	_launch()
	_t = 10


func _measure(p_dispersion: bool) -> void:
	var mat: ShaderMaterial = null
	for c in _water.get_children(true):
		if c is MeshInstance3D:
			mat = (c as MeshInstance3D).material_override as ShaderMaterial
	var tex := mat.get_shader_parameter("ripple_tex") as Texture2DRD
	var rd := RenderingServer.get_rendering_device()
	if tex == null or not tex.texture_rd_rid.is_valid():
		_fail("no ripple texture")
		return
	var n := rd.texture_get_format(tex.texture_rd_rid).width
	var data := rd.texture_get_data(tex.texture_rd_rid, 0).to_float32_array()
	var origin: Vector2 = mat.get_shader_parameter("ripple_origin")
	var cell: float = mat.get_shader_parameter("ripple_cell")
	var at := _boat.global_position
	var sum := 0.0
	var count := 0
	var ahead := 0.0
	var foam := 0.0
	var middle := 0.0
	var middle_count := 0
	for z in n:
		for x in n:
			var i := (z * n + x) * 4
			var along := origin.y + (z + 0.5) * cell - at.z
			var across := absf(origin.x + (x + 0.5) * cell - at.x)
			if along < -4.0 and along > -10.0 and across > 1.5 and across < 4.0:
				sum += data[i] * data[i]
				count += 1
			elif along > 5.0 and along < 12.0 and across < 4.0:
				ahead = maxf(ahead, absf(data[i]))
			elif along < -3.0 and along > -6.0 and across < 2.0:
				foam = maxf(foam, data[i + 2])
			if along < -7.0 and along > -9.0 and across < 0.5:
				middle += data[i + 2]
				middle_count += 1
	var rms := sqrt(sum / maxf(count, 1))
	_behind.push_back(rms)
	print("[flowing_wake] dispersion %s: boat at z %.1f, waves to the sides behind %.4f m rms, ahead up to %.4f m, foam %.2f, between the bands 8 m back %.3f" % [
		p_dispersion, at.z, rms, ahead, foam, middle / maxf(middle_count, 1)])
	if foam < 0.2:
		_fail("no foam along the track (%.2f)" % foam)
	if middle / maxf(middle_count, 1) < 0.02:
		_fail("the foam doesn't spread (%.3f between its bands)" % (middle / maxf(middle_count, 1)))
	if p_dispersion:
		if rms < 0.002:
			_fail("no waves to the sides (%.4f m)" % rms)
		if ahead > rms:
			_fail("waves ahead of the boat (%.4f m)" % ahead)


func _fail(p_msg: String) -> void:
	print("[flowing_wake] FAIL: %s" % p_msg)
	_pass = false
