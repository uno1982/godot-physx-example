extends SceneTree

# Ripples from bodies on a PhysXFlowingWater3D (submit_sphere(), as PhysXBuoyancy3D calls it), read back from the
# material's ripple_tex:
#   lake   a body circling in a still lake 2 m deep for 3 s leaves ripples that have spread 3 m and more from it;
#   river  a body held still in a river running down a 1 in 33 channel: the ripples it makes are carried downstream (their
#          weight's center lies well downstream of it), and in the lake they stay around the body.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_ripple_test.gd

const N := 128
const CELL := 0.5

var _t := 0
var _pass := true
var _lake: Node3D
var _river: Node3D


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flowing_ripple] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D"):
		print("[flowing_ripple] FAIL: PhysXFlowingWater3D not registered")
		quit(1)
		return
	_lake = _water(Vector3(0, -2, 0), 0.0, PackedFloat32Array())
	var bed := PackedFloat32Array()
	bed.resize(N * N)
	for z in N:
		for x in N:
			var px := (x + 0.5) * CELL - N * CELL * 0.5
			var pz := (z + 0.5) * CELL - N * CELL * 0.5
			bed[z * N + x] = -0.03 * px + (3.0 if absf(pz) > 5.0 else 0.0)
	_river = _water(Vector3(200, 0, 0), -100.0, bed)
	_river.edge_mode = 2 # open
	physics_frame.connect(_physics)


func _water(p_at: Vector3, p_level: float, p_bed: PackedFloat32Array) -> Node3D:
	var w: Node3D = ClassDB.instantiate("PhysXFlowingWater3D")
	w.grid_resolution = N
	w.cell_size = CELL
	w.water_level = p_level
	w.fill_on_start = p_level > -50.0
	w.position = p_at
	w.wind_speed = 0.0
	if not p_bed.is_empty():
		w.set_terrain_heights(p_bed)
	get_root().add_child(w)
	return w


var _cam: Camera3D


func _physics() -> void:
	_t += 1
	var t := _t / 60.0
	if _t == 1:
		_cam = Camera3D.new()
		get_root().add_child(_cam)
		_cam.position = Vector3(0, 20, 0)
		_cam.rotation_degrees = Vector3(-90, 0, 0)
		_cam.make_current()
	if _t == 2 and not _lake.is_simulating():
		print("[flowing_ripple] SKIP: no RenderingDevice (run with a window)")
		quit(0)
		return
	if _t == 5:
		_river.add_source(_river.position + Vector3(-28, 0, 0), 4.0, 20.0)
	# Lake: a body circling 2 m around the center, from 1 s to 4 s.
	if t >= 1.0 and t < 4.0:
		var a := (t - 1.0) * 1.5
		_lake.submit_sphere(1, Vector3(2.0 * cos(a), -2.0, 2.0 * sin(a)), 0.5, 1.0)
	elif t >= 4.0 and t < 4.05:
		_lake.clear_sphere(1)
	if _t == 300:
		var lake := _read(_lake)
		if lake.is_empty():
			_fail("lake: no ripple texture")
		else:
			var far := 0.0
			var top := 0.0
			for p in lake:
				top = maxf(top, absf(p.z))
				var d := Vector2(p.x, p.y).length()
				if d > 5.5:
					far = maxf(far, absf(p.z))
			print("[flowing_ripple] lake: largest ripple %.4f m, beyond 5.5 m from the center %.4f m" % [top, far])
			if top < 0.005:
				_fail("lake: no ripples (%.4f m)" % top)
			if far < 0.0005:
				_fail("lake: ripples didn't spread (%.5f m)" % far)
		_cam.position = Vector3(200, 20, 0)
	# River: once it runs (8 s), a body held at x = 200 (the grid's center) for 3 s.
	if t >= 8.0 and t < 11.0:
		_river.submit_sphere(2, Vector3(200, _river.sample_height(Vector3(200, 0, 0)), 0), 0.5, 1.0)
	if _t == 11 * 60:
		var v: Vector3 = _river.sample_velocity(Vector3(200, 0, 0))
		var rv := _read(_river)
		if rv.is_empty():
			_fail("river: no ripple texture")
		else:
			var sum := 0.0
			var cx := 0.0
			for p in rv:
				var w := absf(p.z)
				sum += w
				cx += w * (p.x - 200.0)
			cx /= maxf(sum, 1e-9)
			print("[flowing_ripple] river: current %.2f m/s along x, ripples' center %.2f m downstream of the body" % [v.x, cx])
			if v.x < 0.3:
				_fail("river: not running (%.2f m/s)" % v.x)
			if cx < 1.0:
				_fail("river: ripples not carried downstream (%.2f m)" % cx)
		print("[flowing_ripple] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)


# The ripples as (world x, world z, height) per cell, from the material's ripple_tex.
func _read(p_water: Node3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	var mesh: MeshInstance3D = null
	for c in p_water.get_children(true):
		if c is MeshInstance3D:
			mesh = c
	if mesh == null or not (mesh.material_override is ShaderMaterial):
		return out
	var mat := mesh.material_override as ShaderMaterial
	var tex = mat.get_shader_parameter("ripple_tex")
	if not (tex is Texture2DRD):
		return out
	var rid: RID = (tex as Texture2DRD).texture_rd_rid
	var rd := RenderingServer.get_rendering_device()
	if not rid.is_valid() or rd == null:
		return out
	var fmt := rd.texture_get_format(rid)
	var n := fmt.width
	var data := rd.texture_get_data(rid, 0).to_float32_array()
	var origin: Vector2 = mat.get_shader_parameter("ripple_origin")
	var cell: float = mat.get_shader_parameter("ripple_cell")
	for z in n:
		for x in n:
			out.push_back(Vector3(origin.x + (x + 0.5) * cell, origin.y + (z + 0.5) * cell, data[(z * n + x) * 4]))
	return out


func _fail(p_msg: String) -> void:
	print("[flowing_ripple] FAIL: %s" % p_msg)
	_pass = false
