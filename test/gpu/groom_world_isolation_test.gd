extends SceneTree

# A screen-space PhysXGroom3D draws only into the world it is in. The main world
# and a SubViewport with its own World3D each have the same camera and a
# screen-space groom: one in front of the camera, the other world's far off to
# the side (so its effect runs there too).
#   1. main world's hair in view: the main frame shows it, the other world's doesn't;
#   2. swapped: the other world shows its own hair, the main frame doesn't.
# Needs a window (the screen-space passes run on the RenderingDevice):
#   godot --path . --script res://test/gpu/groom_world_isolation_test.gd

const GROOM := "res://test/data/test_groom.abc"
const AWAY := Vector3(60, 0, 0)

var _ok := true
var _sub: SubViewport
var _main_cam: Camera3D
var _sub_cam: Camera3D
var _main_hair: Node3D
var _sub_hair: Node3D
var _spot := Vector3()
var _main_bg := Color()
var _sub_bg := Color()


func _check(cond: bool, msg: String) -> void:
	print("[groom_world] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _frames(n: int) -> void:
	for i in n:
		await process_frame


# The mean color of a 21 x 21 block around where p is in p_view's image.
func _color_at(p_img: Image, p_cam: Camera3D, p_view_size: Vector2, p: Vector3) -> Color:
	var at := Vector2i(p_cam.unproject_position(p) * Vector2(p_img.get_size()) / p_view_size)
	var sum := Color(0, 0, 0, 0)
	var n := 0
	for y in range(-10, 11):
		for x in range(-10, 11):
			var q := at + Vector2i(x, y)
			if q.x >= 0 and q.y >= 0 and q.x < p_img.get_width() and q.y < p_img.get_height():
				sum += p_img.get_pixelv(q)
				n += 1
	return sum / maxf(n, 1)


func _main_color() -> Color:
	return _color_at(get_root().get_texture().get_image(), _main_cam, get_root().get_visible_rect().size, _spot)


func _sub_color() -> Color:
	return _color_at(_sub.get_texture().get_image(), _sub_cam, Vector2(_sub.size), _spot)


func _differs(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


# One world's lights and camera; returns the camera.
func _world(p_parent: Node, p_center: Vector3) -> Camera3D:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.5, 0.55, 0.6)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-30, 20, 0)
	p_parent.add_child(sun)
	var cam := Camera3D.new()
	cam.environment = env
	cam.current = true
	p_parent.add_child(cam)
	cam.look_at_from_position(p_center + Vector3(0, 0, 1.1), p_center)
	return cam


func _hair(p_parent: Node, p_groom: Resource, p_position: Vector3) -> Node3D:
	var hair: Node3D = ClassDB.instantiate("PhysXGroom3D")
	hair.groom = p_groom
	hair.render_mode = 1 # Screen Space
	hair.width_scale = 3.0
	hair.position = p_position
	p_parent.add_child(hair)
	return hair


func _run() -> void:
	var groom: Resource = load(GROOM)
	var box: AABB = groom.get_aabb()
	# Where the hair hangs thickest in front of the camera: below the sphere's middle.
	_spot = box.get_center() + Vector3(0, -box.size.y * 0.2, 0)

	var main_root := Node3D.new()
	get_root().add_child(main_root)
	_main_cam = _world(main_root, box.get_center())
	_sub = SubViewport.new()
	_sub.size = Vector2i(512, 512)
	_sub.own_world_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_sub)
	var sub_root := Node3D.new()
	_sub.add_child(sub_root)
	_sub_cam = _world(sub_root, box.get_center())
	await _frames(4)
	_main_bg = _main_color()
	_sub_bg = _sub_color()

	_main_hair = _hair(main_root, groom, Vector3())
	_sub_hair = _hair(sub_root, groom, AWAY)
	await _frames(10)
	var main_d := _differs(_main_color(), _main_bg)
	var sub_d := _differs(_sub_color(), _sub_bg)
	_check(main_d > 0.15, "main world's hair drawn in the main world (%.2f off the background)" % main_d)
	_check(sub_d < 0.05, "and not in the other world (%.2f)" % sub_d)

	_main_hair.position = AWAY
	_sub_hair.position = Vector3()
	await _frames(10)
	main_d = _differs(_main_color(), _main_bg)
	sub_d = _differs(_sub_color(), _sub_bg)
	_check(sub_d > 0.15, "the other world's hair drawn in its world (%.2f)" % sub_d)
	_check(main_d < 0.05, "and not in the main world (%.2f)" % main_d)

	print("[groom_world] ", "PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXGroom3D") or not ResourceLoader.exists(GROOM):
		print("[groom_world] SKIP: no PhysXGroom3D or no test groom (alembic_sdk=)")
		quit(0)
		return
	create_timer(60.0).timeout.connect(func() -> void:
		print("[groom_world] FAIL: timed out")
		quit(1))
	_run()
