extends SceneTree

# What PXTGI3D's light doesn't reach by itself: the reflection on surfaces too rough to be traced, and alpha-blended
# surfaces, which can't read the GI buffer. In a closed room lit by a red lamp a rough black card has to reflect the room,
# not the blue sky outside (Godot dims the sky's reflection only where the ambient light is dim); in the dark room an
# alpha-blended card has to stay dark, and in the shade outside be about as bright as an opaque one (it was black); and a
# rough card facing the open sky still reflects it.
#   godot --path . --script res://test/gpu/pxtgi_shade_test.gd

const SETTLE := 240

var _ok := true
var _camera: Camera3D


func _check(cond: bool, msg: String) -> void:
	print("[shade] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	_run.call_deferred()


func _box(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.material_override = StandardMaterial3D.new()
	mesh.material_override.albedo_color = Color(0.5, 0.5, 0.5).linear_to_srgb()
	mesh.material_override.roughness = 1.0
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)


func _card(at: Vector3, facing: Vector3, albedo: float, specular: float, alpha: bool) -> void:
	var card := MeshInstance3D.new()
	card.mesh = QuadMesh.new()
	card.mesh.size = Vector2(0.8, 0.8)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(albedo, albedo, albedo).linear_to_srgb()
	material.metallic_specular = specular
	material.roughness = 0.8
	if alpha:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	card.material_override = material
	root.add_child(card)
	card.look_at_from_position(at, at - facing)


# The linear color of a card, seen straight on.
func _seen(at: Vector3, facing: Vector3) -> Color:
	_camera.look_at_from_position(at + facing * 1.5, at)
	for i in SETTLE:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var sum := Color(0, 0, 0)
	for y in range(-8, 9):
		for x in range(-8, 9):
			sum += image.get_pixel(image.get_width() / 2 + x, image.get_height() / 2 + y).srgb_to_linear()
	return sum / 289.0


func _run() -> void:
	if DisplayServer.get_name() == "headless" or not ClassDB.class_exists("PXTGI3D"):
		print("[shade] SKIP: needs a window and PXTGI3D")
		quit(0)
		return
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	root.add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, Vector3(0.4, -1, -0.6))

	_box(Vector3(120, 0.7, 120), Vector3(0, -0.65, 0))
	# A closed room, 8 x 3 x 8 m inside.
	_box(Vector3(8.6, 0.3, 8.6), Vector3(0, -0.15, 0))
	_box(Vector3(8.6, 0.3, 8.6), Vector3(0, 3.15, 0))
	for side in [-4.15, 4.15]:
		_box(Vector3(0.3, 3, 8.6), Vector3(side, 1.5, 0))
		_box(Vector3(8.6, 3, 0.3), Vector3(0, 1.5, side))
	root.add_child(ClassDB.instantiate("PXTGI3D"))
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.make_current()

	var in_room := Vector3(0, 0, 1)
	_card(Vector3(-1, 1.5, -2), in_room, 0.0, 0.5, false)
	_card(Vector3(1, 1.5, -2), in_room, 0.5, 0.0, true)
	# On the room's outer wall away from the sun.
	var in_shade := Vector3(0, 0, -1)
	_card(Vector3(-1, 1.5, -4.6), in_shade, 0.5, 0.0, false)
	_card(Vector3(1, 1.5, -4.6), in_shade, 0.5, 0.0, true)
	_card(Vector3(20, 1.5, 20), Vector3.UP, 0.0, 0.5, false)

	var dark_alpha: Color = await _seen(Vector3(1, 1.5, -2), in_room)
	var shade_opaque: Color = await _seen(Vector3(-1, 1.5, -4.6), in_shade)
	var shade_alpha: Color = await _seen(Vector3(1, 1.5, -4.6), in_shade)
	# Behind the card, so it lights only the room around it.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-1, 1.5, -3)
	lamp.light_color = Color(1, 0, 0)
	lamp.light_energy = 16.0
	lamp.omni_range = 12.0
	lamp.shadow_enabled = true
	root.add_child(lamp)
	var lit_rough: Color = await _seen(Vector3(-1, 1.5, -2), in_room)
	lamp.visible = false
	sun.visible = false
	var open_rough: Color = await _seen(Vector3(20, 1.5, 20), Vector3.UP)
	_check(lit_rough.r > 0.004 and lit_rough.b < 0.1 * lit_rough.r, "closed room, red lamp: a rough black card reflects the room, not the sky (red %.4f, blue %.4f)" % [lit_rough.r, lit_rough.b])
	_check(dark_alpha.g < 0.01, "closed dark room: an alpha-blended card stays dark (%.4f)" % dark_alpha.g)
	_check(shade_alpha.g > 0.5 * shade_opaque.g and shade_alpha.g < 2.0 * shade_opaque.g, "shade outside: alpha-blended %.4f, opaque %.4f" % [shade_alpha.g, shade_opaque.g])
	_check(open_rough.b > 0.002, "open sky: a rough black card reflects it (%.4f)" % open_rough.b)
	print("[shade] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
