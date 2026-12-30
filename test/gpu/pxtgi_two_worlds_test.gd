extends SceneTree

# Two worlds, each with its own PXTGI3D: the main viewport's and a SubViewport's (own_world_3d). A sunlit floor in both (B's
# blue); world A also has a big red wall behind its camera (off screen: only the traced shapes see it), which throws red
# light on A's floor. Each world is drawn first with only its own PXTGI3D on (its reference), then with both on: each
# must look as it did alone. PXTGI drew every world with one node's shapes and one radiance cache, so with both on one
# world was lit by the other's scene; and each node gathered the shapes and lights of every world in the tree, so B's floor
# took red from A's wall.
#   godot --path . --script res://test/gpu/pxtgi_two_worlds_test.gd

const SIZE := Vector2i(320, 180)
const TOLERANCE := 0.01 # mean difference per channel (linear): GI noise between two settled frames stays well under it
var _t := 0
var _ok := true
var _a: Node3D
var _b: Node3D
var _sub: SubViewport
var _ref_a: Image
var _ref_b: Image


func _check(cond: bool, msg: String) -> void:
	print("[gi-worlds] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	mi.mesh = mesh
	b.add_child(mi)
	parent.add_child(b)
	b.position = pos


func _scene(red_wall: bool) -> Node3D:
	var root := Node3D.new()
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.02, 0.02, 0.02)
	we.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	root.add_child(we)
	_box(root, Vector3(20, 0.2, 20), Vector3(0, -0.1, 0), Color(0.8, 0.8, 0.8) if red_wall else Color(0.6, 0.6, 0.9))
	if red_wall:
		_box(root, Vector3(12, 8, 0.4), Vector3(0, 4, 6), Color(1, 0.05, 0.05))
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-50, 180, 0) # from behind the camera: on the wall's face toward the floor
	var gi: Node3D = ClassDB.instantiate("PXTGI3D")
	gi.name = "PXTGI3D"
	root.add_child(gi)
	var cam := Camera3D.new()
	cam.name = "Camera3D"
	root.add_child(cam)
	cam.position = Vector3(0, 3, 4)
	cam.rotation_degrees = Vector3(-45, 0, 0)
	return root


func _initialize() -> void:
	if not ClassDB.class_exists("PXTGI3D"):
		print("[gi-worlds] SKIP: no PXTGI3D")
		quit(0)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	process_frame.connect(_frame)


func _gi(scene: Node3D, on: bool) -> void:
	(scene.get_node("PXTGI3D") as Node3D).visible = on


func _frame() -> void:
	_t += 1
	if _t == 1:
		_a = _scene(true)
		get_root().add_child(_a)
		(_a.get_node("Camera3D") as Camera3D).current = true
		_sub = SubViewport.new()
		_sub.size = get_root().get_visible_rect().size
		_sub.own_world_3d = true
		_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		get_root().add_child(_sub)
		_b = _scene(false)
		_sub.add_child(_b)
		(_b.get_node("Camera3D") as Camera3D).current = true
		_gi(_b, false)
	elif _t == 150:
		_ref_a = _shot(get_root())
		_gi(_a, false)
		_gi(_b, true)
	elif _t == 300:
		_ref_b = _shot(_sub)
		_gi(_a, true)
	elif _t == 450:
		var both_a := _shot(get_root())
		var both_b := _shot(_sub)
		print("[gi-worlds] A alone: %s, both: %s" % [_mean(_ref_a), _mean(both_a)])
		print("[gi-worlds] B alone: %s, both: %s" % [_mean(_ref_b), _mean(both_b)])
		var red_a := _mean(_ref_a).r - _mean(_ref_a).g
		var red_b := _mean(_ref_b).r - _mean(_ref_b).g
		_check(red_a > 0.03, "A's floor takes red from its wall off screen (red over green %.4f)" % red_a)
		_check(absf(red_b) < 0.005, "B's floor takes none: B has no red wall (red over green %.4f)" % red_b)
		var da := _diff(_ref_a, both_a)
		var db := _diff(_ref_b, both_b)
		_check(da < TOLERANCE, "world A lit as it was alone with B's PXTGI3D on too (difference %.4f)" % da)
		_check(db < TOLERANCE, "world B lit as it was alone with A's PXTGI3D on too (difference %.4f)" % db)
		process_frame.disconnect(_frame)
		print("[gi-worlds] %s" % ("PASS" if _ok else "FAIL"))
		quit(0 if _ok else 1)


func _shot(vp: Viewport) -> Image:
	var img := vp.get_texture().get_image()
	img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	return img


func _mean(img: Image) -> Color:
	var sum := Color(0, 0, 0, 0)
	for y in img.get_height():
		for x in img.get_width():
			sum += img.get_pixel(x, y).srgb_to_linear()
	return sum / float(img.get_width() * img.get_height())


# The mean difference per pixel and channel, linear.
func _diff(a: Image, b: Image) -> float:
	var sum := 0.0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y).srgb_to_linear()
			var cb := b.get_pixel(x, y).srgb_to_linear()
			sum += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
	return sum / (3.0 * a.get_width() * a.get_height())
