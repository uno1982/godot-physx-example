extends SceneTree

# With physical light units a light's temperature colors it, and PXTGI3D's bounce light has to have that color too. A
# gray floor lit straight from above by a 2000 K light, the floor off screen, and a wall without direct light: the
# sun's, an omni light's and a spot light's bounce on the wall has the light's color (it was white), and as much red as at
# 6500 K.
#   godot --path . --script res://test/gpu/pxtgi_light_temperature_test.gd

const TEMPERATURE := 2000.0
const SETTLE := 300

var _ok := true


func _check(cond: bool, msg: String) -> void:
	print("[light-temp] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	_run.call_deferred()


func _box(size: Vector3, at: Vector3, layers: int) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.material_override = StandardMaterial3D.new()
	mesh.material_override.albedo_color = Color(0.5, 0.5, 0.5).linear_to_srgb()
	mesh.material_override.roughness = 1.0
	mesh.material_override.metallic_specular = 0.0
	mesh.layers = layers
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)


# The mean linear color of a patch around a point in the world.
func _patch(camera: Camera3D, at: Vector3) -> Color:
	var image := root.get_texture().get_image()
	var scale := Vector2(image.get_size()) / root.get_visible_rect().size
	var p := Vector2i(camera.unproject_position(at) * scale)
	var sum := Color(0, 0, 0)
	for y in range(-8, 9):
		for x in range(-8, 9):
			sum += image.get_pixel(p.x + x, p.y + y).srgb_to_linear()
	return sum / 289.0


func _run() -> void:
	if DisplayServer.get_name() == "headless" or not ClassDB.class_exists("PXTGI3D"):
		print("[light-temp] SKIP: needs a window and PXTGI3D")
		quit(0)
		return
	ProjectSettings.set_setting("rendering/lights_and_shadows/use_physical_light_units", true)

	# The lights only light the first layer, so the wall has nothing but the bounce light.
	_box(Vector3(60, 1, 60), Vector3(0, -0.5, 0), 1)
	_box(Vector3(30, 12, 0.5), Vector3(0, 6, -0.25), 2)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color.BLACK
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	world.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	world.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	world.camera_attributes = CameraAttributesPractical.new()
	world.camera_attributes.exposure_sensitivity = 400.0
	root.add_child(world)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var gi: Node3D = ClassDB.instantiate("PXTGI3D")
	root.add_child(gi)

	var sun := DirectionalLight3D.new()
	sun.light_intensity_lux = 20000.0
	var omni := OmniLight3D.new()
	omni.omni_range = 30.0
	omni.light_intensity_lumens = 4000000.0
	omni.position = Vector3(0, 3, 4)
	var spot := SpotLight3D.new()
	spot.spot_range = 30.0
	spot.spot_angle = 35.0
	spot.light_intensity_lumens = 2000000.0
	spot.position = Vector3(0, 5, 4)
	for light: Light3D in [sun, omni, spot]:
		light.rotation_degrees.x = -90.0
		light.shadow_enabled = true
		root.add_child(light)
		light.light_cull_mask = 1
		light.visible = false
	camera.look_at_from_position(Vector3(0, 3, 3), Vector3(0, 5, 0))
	for light: Light3D in [sun, omni, spot]:
		light.visible = true
		var seen: Array[Color] = []
		var want: Color
		for temperature: float in [6500.0, TEMPERATURE]:
			light.light_temperature = temperature
			want = light.get_correlated_color().srgb_to_linear()
			gi.reset_history(true)
			for i in SETTLE:
				await process_frame
			await RenderingServer.frame_post_draw
			seen.push_back(_patch(camera, Vector3(0, 4.5, 0)))
		light.visible = false
		var c := seen[1]
		var green := c.g / maxf(c.r, 1e-6)
		var blue := c.b / maxf(c.r, 1e-6)
		_check(c.r > 0.02 and c.r < 0.98 and absf(green - want.g) < 0.05 and blue < want.b + 0.05,
				"%s: green / red %.3f (the light's %.3f), blue / red %.3f (%.3f)" % [light.get_class(), green, want.g, blue, want.b])
		_check(absf(c.r / seen[0].r - 1.0) < 0.05, "%s: as much red light as at 6500 K (%.4f, %.4f)" % [light.get_class(), c.r, seen[0].r])

	print("[light-temp] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
