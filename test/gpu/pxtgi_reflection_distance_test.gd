extends SceneTree

# PXTGI3D.reflection_distance: how far traced reflections go against the collision shapes once they leave the screen.
# A chrome mirror in front of the camera, nothing around it, and a large sunlit red wall 90 m behind the camera (a
# reflection ray from the mirror travels about 94 m to it). Black background, no ambient, no Godot reflections.
#   1. the default distance (60 m): the wall is out of reach, the mirror shows nothing (dark);
#   2. reflection_distance 150 m: the mirror shows the red wall.
# Windowed only (PXTGI needs a RenderingDevice).

const MIRROR_Z := -3.94 # the mirror's front face
const WALL_Z := 90.0

var failures := 0
var _gi: Node3D
var _camera: Camera3D


func _check(ok: bool, what: String) -> void:
	print("[reflection_distance] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _build() -> void:
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)

	# The far wall, facing the mirror, with its collision shape (what traced reflections hit off screen).
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(1.0, 0.2, 0.2)
	var wall := StaticBody3D.new()
	wall.position = Vector3(0, 0, WALL_Z)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(400, 200, 1)
	cs.shape = shape
	wall.add_child(cs)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = shape.size
	mesh.mesh = box
	mesh.material_override = red
	wall.add_child(mesh)
	scene.add_child(wall)

	# A floor under the camera and the mirror.
	var ground := StaticBody3D.new()
	ground.position = Vector3(0, -0.1, 0)
	var gcs := CollisionShape3D.new()
	var gshape := BoxShape3D.new()
	gshape.size = Vector3(8, 0.2, 8)
	gcs.shape = gshape
	ground.add_child(gcs)
	var gmesh := MeshInstance3D.new()
	var gbox := BoxMesh.new()
	gbox.size = gshape.size
	gmesh.mesh = gbox
	ground.add_child(gmesh)
	scene.add_child(ground)

	# The mirror: render only (no body), so the rays leave from it.
	var chrome := StandardMaterial3D.new()
	chrome.metallic = 1.0
	chrome.roughness = 0.0
	var mirror := MeshInstance3D.new()
	var mbox := BoxMesh.new()
	mbox.size = Vector3(3, 2.5, 0.12)
	mirror.mesh = mbox
	mirror.material_override = chrome
	mirror.position = Vector3(0, 1.8, MIRROR_Z - 0.06)
	scene.add_child(mirror)

	# The sun shines toward +z, onto the wall's face toward the mirror.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-20, 180, 0)
	sun.light_energy = 1.0
	scene.add_child(sun)

	_gi = ClassDB.instantiate("PXTGI3D")
	scene.add_child(_gi)

	_camera = Camera3D.new()
	_camera.fov = 70.0
	scene.add_child(_camera)
	_camera.position = Vector3(0, 1.8, -1.5)
	_camera.look_at(Vector3(0, 1.8, MIRROR_Z))
	_camera.current = true


func _image() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# The mean color of the pixels around a point in the viewport's coordinates (the project's base size; the image is the
# window's).
func _mean(img: Image, at: Vector2, half: int) -> Color:
	var center := at * Vector2(img.get_size()) / root.get_visible_rect().size
	var s := Color(0, 0, 0, 0)
	var n := 0
	for y in range(int(center.y) - half, int(center.y) + half + 1):
		for x in range(int(center.x) - half, int(center.x) + half + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				s += img.get_pixel(x, y)
				n += 1
	return s / maxf(n, 1)


func _run() -> void:
	await process_frame
	if RenderingServer.get_rendering_device() == null or DisplayServer.get_name() == "headless":
		print("SKIP: PXTGI needs a windowed run")
		quit(0)
		return
	if not ClassDB.class_exists("PXTGI3D"):
		print("SKIP: no PXTGI3D in this build")
		quit(0)
		return
	_build()

	# 1. The default: the wall is out of reach.
	print("[reflection_distance] default %s" % [_gi.get("reflection_distance")])
	_check(_gi.get("reflection_distance") == 60.0, "the default is 60 m")
	await _frames(120)
	var spot := _camera.unproject_position(Vector3(0, 1.8, MIRROR_Z))
	var img := await _image()
	img.save_png("res://excluded/reflection_distance_60.png")
	var near := _mean(img, spot, 14)
	print("[reflection_distance] 60 m: mirror %s" % near)
	_check(near.r < 0.02, "at 60 m the mirror doesn't show the wall 94 m away")

	# 2. Far enough.
	_gi.set("reflection_distance", 150.0)
	await _frames(120)
	img = await _image()
	img.save_png("res://excluded/reflection_distance_150.png")
	var far := _mean(img, spot, 14)
	print("[reflection_distance] 150 m: mirror %s" % far)
	_check(far.r > 0.05 and far.r > 2.0 * far.g, "at 150 m the mirror shows the red wall")

	print("[reflection_distance] %s" % ("PASS" if failures == 0 else "FAIL: %d" % failures))
	quit(0 if failures == 0 else 1)
