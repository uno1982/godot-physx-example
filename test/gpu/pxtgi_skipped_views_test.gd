extends SceneTree

# Views PXTGI has nothing to give: a viewport whose environment has SDFGI off (its surfaces don't read the GI buffers)
# and an orthographic camera (PXTGI rebuilds positions and rays as a perspective camera's). Three SubViewports of the
# same size in the PXTGI3D's world, each with its own camera: one with SDFGI on (the control: PXTGI draws for it and
# keeps its targets and history there), one with SDFGI off, one orthographic with SDFGI on. PXTGI's per-view targets
# are tens of megabytes at this size: the skipped views must not get them. PXTGI drew for every view of its world, so
# both paid for them.
#   godot --path . --script res://test/gpu/pxtgi_skipped_views_test.gd

const VIEW := Vector2i(1920, 1080)
const MB := 1024.0 * 1024.0
var _t := 0
var _ok := true
var _views: Array[SubViewport] = []
var _cost: Array[float] = []
var _before := 0.0


func _check(cond: bool, msg: String) -> void:
	print("[gi-skip] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _texture_mem() -> float:
	return float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED))


func _scene() -> Node3D:
	var root := Node3D.new()
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	root.add_child(we)
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(20, 0.2, 20)
	cs.shape = shape
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = shape.size
	mi.mesh = mesh
	b.add_child(mi)
	root.add_child(b)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-50, 30, 0)
	root.add_child(ClassDB.instantiate("PXTGI3D"))
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 3, 6)
	cam.rotation_degrees = Vector3(-30, 0, 0)
	cam.current = true
	return root


# A view of the main world, its camera with an environment of its own.
func _view(sdfgi: bool, orthogonal: bool) -> SubViewport:
	var sub := SubViewport.new()
	sub.size = VIEW
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var cam := Camera3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.sdfgi_enabled = sdfgi
	cam.environment = env
	if orthogonal:
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.size = 10.0
	cam.position = Vector3(0, 3, 6)
	cam.rotation_degrees = Vector3(-30, 0, 0)
	sub.add_child(cam)
	cam.current = true
	return sub


func _initialize() -> void:
	if not ClassDB.class_exists("PXTGI3D"):
		print("[gi-skip] SKIP: no PXTGI3D")
		quit(0)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_root().add_child(_scene())
	process_frame.connect(_frame)


func _frame() -> void:
	_t += 1
	# Each view added after the last one settled; its cost the texture memory it added in 30 frames.
	var kinds := [[true, false], [false, false], [true, true]]
	var step := _t / 60
	var at := _t % 60
	if step >= 1 and step <= kinds.size() and at == 0:
		if step > 1:
			_cost.push_back((_texture_mem() - _before) / MB)
		_before = _texture_mem()
		var v := _view(kinds[step - 1][0], kinds[step - 1][1])
		_views.push_back(v)
		get_root().add_child(v)
	elif step == kinds.size() + 1 and at == 0:
		_cost.push_back((_texture_mem() - _before) / MB)
		print("[gi-skip] texture memory added: SDFGI on %.1f MB, SDFGI off %.1f MB, orthographic %.1f MB" % [_cost[0], _cost[1], _cost[2]])
		# A view with SDFGI on also pays for Godot's SDFGI cascades (hundreds of MB), so the SDFGI-off view is held to a
		# budget instead: its own render buffers (about 45 MB at this size), well short of those plus PXTGI's targets and
		# GI buffers (about 120 MB more). The orthographic view, SDFGI on as the control, must save PXTGI's targets.
		_check(_cost[1] < 80.0, "a view with SDFGI off gets no PXTGI targets (%.1f MB, under 80)" % _cost[1])
		_check(_cost[0] - _cost[2] > 40.0, "an orthographic view gets no PXTGI targets (%.1f MB less than the control)" % (_cost[0] - _cost[2]))
		process_frame.disconnect(_frame)
		print("[gi-skip] %s" % ("PASS" if _ok else "FAIL"))
		quit(0 if _ok else 1)
