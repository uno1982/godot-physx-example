extends SceneTree

# PhysXFlow3D.transparent_sorting: a slab of dense smoke between two transparent panes, seen through the near one.
#   None (the default): the gas is drawn after transparent geometry, over both panes: the near pane's red doesn't
#       show on the smoke;
#   Gas Depth: the gas is drawn before transparent geometry and writes its depth where it turns mostly opaque: the
#       near pane tints the smoke red, and the far pane, behind the dense smoke, stays hidden (no green);
#   Split (the panes now write depth): the gas is split at the near pane, all of it behind: the same picture as Gas
#       Depth, from the frame's alpha and two marches instead.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/flow/flow_transparent_sort_test.gd

var _flow: Node3D
var _tick := 0
var _pass := true
var _off := Color()
var _on := Color()
var _panes: Array[StandardMaterial3D] = []


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flow_sort] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlow3D"):
		print("[flow_sort] SKIP: this build has no Flow support (flow_sdk=)")
		quit(0)
		return
	DisplayServer.window_set_size(Vector2i(640, 360))
	var root := Node3D.new()
	get_root().add_child(root)
	_flow = ClassDB.instantiate("PhysXFlow3D")
	_flow.set("buoyancy", 0.0)
	_flow.set("smoke_fade", 0.0)
	_flow.set("smoke_density", 12.0)
	_flow.set("smoke_color", Color(0.8, 0.8, 0.8))
	_flow.set("shadow_steps", 0)
	root.add_child(_flow)
	var e: Node3D = ClassDB.instantiate("PhysXFlowEmitter3D")
	e.set("shape", 1)
	e.set("size", Vector3(2.0, 2.0, 1.0))
	e.set("temperature", 0.0)
	e.set("smoke", 2.0)
	e.set("couple_rate", 2.0)
	e.position = Vector3(0, 1.5, 0)
	root.add_child(e)
	e.set("flow", e.get_path_to(_flow))
	_pane(root, Vector3(0, 1.5, 1.2), Color(1, 0, 0, 0.6))
	_pane(root, Vector3(0, 1.5, -1.2), Color(0, 1, 0, 0.9))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.5, 0.5)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-45, 30, 0)
	root.add_child(sun)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.5, 5), Vector3(0, 1.5, 0))


func _pane(p_root: Node3D, p_at: Vector3, p_color: Color) -> void:
	var mi := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(1.2, 1.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = p_color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	quad.material = mat
	_panes.append(mat)
	mi.mesh = quad
	mi.position = p_at
	p_root.add_child(mi)


func _center() -> Color:
	var img := get_root().get_texture().get_image()
	var c := Color()
	for y in range(-4, 5):
		for x in range(-4, 5):
			c += img.get_pixel(img.get_width() / 2 + x, img.get_height() / 2 + y)
	return c / 81.0


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-62s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


func _process(_delta: float) -> bool:
	if _flow == null:
		return false
	_tick += 1
	# 3 s to fill the slab (gray background: cool smoke is dark); then a frame with the gas after transparent geometry, then one with it sorting.
	if _tick == 180:
		_off = _center()
		_flow.set("transparent_sorting", 1)
	elif _tick == 190:
		_on = _center()
		for m in _panes:
			m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS
		_flow.set("transparent_sorting", 2)
	elif _tick == 200:
		var split := _center()
		var on := _on
		print("[flow_sort] center none %s, gas depth %s, split %s" % [_off, on, split])
		_check("None: the gas covers the near pane (smoke, not red)", _off.r - _off.g < 0.1, "r-g %.3f" % (_off.r - _off.g))
		_check("Gas Depth: the near pane tints the smoke red", on.r - on.g > 0.2, "r-g %.3f" % (on.r - on.g))
		_check("Gas Depth: the far pane stays hidden behind the dense smoke", on.g <= _off.g + 0.05, "g %.3f (off %.3f)" % [on.g, _off.g])
		_check("Split: the near pane tints the smoke red", split.r - split.g > 0.2, "r-g %.3f" % (split.r - split.g))
		_check("Split: the far pane stays hidden behind the dense smoke", split.g <= _off.g + 0.05, "g %.3f (off %.3f)" % [split.g, _off.g])
		var d := maxf(absf(split.r - on.r), maxf(absf(split.g - on.g), absf(split.b - on.b)))
		_check("Split: the same picture as Gas Depth here", d < 0.05, "max channel difference %.3f" % d)
		print("[flow_sort] ", "PASS" if _pass else "FAIL")
		quit(0 if _pass else 1)
		return true
	return false
