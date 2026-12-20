extends SceneTree

# The direction of PXTGI3D's light, in a dark place lit by one glowing panel: a rough bumpy wall beside it has to show
# its normal map (it came out flat: the bounce light is gathered at a quarter of the resolution and had no direction);
# a surface whose roughness crosses the reflection cutoff from texel to texel mustn't let the sky through in specks; and
# a see-through panel that glows has to show in a glossy floor while it's on screen too (it isn't in the depth buffer).
#   godot --path . --script res://test/gpu/pxtgi_direction_test.gd

const SETTLE := 200
const CONTRAST := 0.2

var _ok := true
var _camera: Camera3D
var _world: Node3D


func _check(cond: bool, msg: String) -> void:
	print("[direction] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	_run.call_deferred()


func _new_world(background: Color) -> void:
	if _world:
		_world.queue_free()
		await process_frame
	_world = Node3D.new()
	root.add_child(_world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = background
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_BG
	_world.add_child(env)
	_camera = Camera3D.new()
	_world.add_child(_camera)
	_camera.make_current()
	_world.add_child(ClassDB.instantiate("PXTGI3D"))


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.material_override = material
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	_world.add_child(body)


func _material(albedo: float, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(albedo, albedo, albedo).linear_to_srgb()
	material.roughness = roughness
	return material


func _panel(size: Vector2, at: Vector3, toward: Vector3, energy: float, see_through: bool) -> void:
	var panel := MeshInstance3D.new()
	panel.mesh = QuadMesh.new()
	panel.mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.BLACK
	material.emission_enabled = true
	material.emission = Color.WHITE
	material.emission_energy_multiplier = energy
	if see_through:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color.a = 0.0
	panel.material_override = material
	_world.add_child(panel)
	panel.look_at_from_position(at, at - toward)


func _image() -> Image:
	for i in SETTLE:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.convert(Image.FORMAT_RGBAF)
	return image


# The linear brightnesses in the middle of the image (a fraction of its height across).
func _middle(image: Image, part: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var half := int(image.get_height() * part * 0.5)
	var c := image.get_size() / 2
	for y in range(c.y - half, c.y + half):
		for x in range(c.x - half, c.x + half):
			out.append(image.get_pixel(x, y).srgb_to_linear().get_luminance())
	return out


func _mean(values: PackedFloat32Array) -> float:
	var sum := 0.0
	for v in values:
		sum += v
	return sum / values.size()


# Stripes across the wall a few pixels high, leaning a little up and down in turn.
func _bumps() -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var n := Vector3(0, 0.1 if y % 4 < 2 else -0.1, 1).normalized()
			image.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5))
	return ImageTexture.create_from_image(image)


# One texel in four a little smoother than the cutoff, the rest rougher.
func _mottled() -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var r := 0.38 if x % 2 == 0 and y % 2 == 0 else 0.6
			image.set_pixel(x, y, Color(r, r, r))
	return ImageTexture.create_from_image(image)


func _run() -> void:
	if not ClassDB.class_exists("PXTGI3D"):
		print("SKIP: no PXTGI3D in this build")
		quit()
		return
	# The bumpy wall, the panel above it: the halves leaning up are brighter than those leaning down.
	await _new_world(Color.BLACK)
	var wall := _material(0.5, 1.0)
	wall.normal_enabled = true
	wall.normal_texture = _bumps()
	wall.uv1_triplanar = true
	wall.uv1_scale = Vector3(4, 4, 4)
	wall.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_box(Vector3(6, 6, 0.2), Vector3(0, 0, -0.1), wall)
	_panel(Vector2(3, 1), Vector3(0, 2.0, 1.2), Vector3(0, -1, -0.3).normalized(), 4.0, false)
	_camera.look_at_from_position(Vector3(0, 0, 1.2), Vector3.ZERO)
	var image := await _image()
	var rows := PackedFloat32Array()
	var middle := image.get_size() / 2
	for y in range(middle.y - 60, middle.y + 60):
		var sum := 0.0
		for x in range(middle.x - 50, middle.x + 50):
			sum += image.get_pixel(x, y).srgb_to_linear().get_luminance()
		rows.append(sum / 100.0)
	# How much brighter the brightest of each few rows is than the darkest, over a stripe pair or two.
	var contrast := 0.0
	for y in rows.size() - 8:
		var few := rows.slice(y, y + 8)
		few.sort()
		contrast += (few[7] / maxf(few[0], 1e-5) - 1.0) / (rows.size() - 8)
	print("[direction] bumps: contrast %.3f" % contrast)
	_check(contrast > CONTRAST, "a faint normal map shows in the bounce light")

	# The mottled black card in a dim closed room with a bright sky outside: no texel shows the sky.
	await _new_world(Color(0.2, 0.5, 1.0))
	for side in [[Vector3(4.4, 0.2, 4.4), Vector3(0, 2.1, 0)], [Vector3(4.4, 0.2, 4.4), Vector3(0, -2.1, 0)], [Vector3(0.2, 4, 4.4), Vector3(2.1, 0, 0)], [Vector3(0.2, 4, 4.4), Vector3(-2.1, 0, 0)], [Vector3(4, 4, 0.2), Vector3(0, 0, 2.1)], [Vector3(4, 4, 0.2), Vector3(0, 0, -2.1)]]:
		_box(side[0], side[1], _material(0.5, 1.0))
	_panel(Vector2(1, 1), Vector3(0, 1.9, 0), Vector3.DOWN, 3.0, false)
	var card := _material(0.0, 1.0)
	card.roughness_texture = _mottled()
	card.metallic_specular = 1.0
	card.uv1_triplanar = true
	card.uv1_scale = Vector3(2, 2, 2)
	card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_box(Vector3(1.6, 1.6, 0.1), Vector3(0, 0, -1.5), card)
	_camera.look_at_from_position(Vector3(0, 0, 0.2), Vector3(0, 0, -1.5))
	image = await _image()
	var blue := 0
	var count := 0
	var half := int(image.get_height() * 0.2)
	for y in range(image.get_height() / 2 - half, image.get_height() / 2 + half):
		for x in range(image.get_width() / 2 - half, image.get_width() / 2 + half):
			var c := image.get_pixel(x, y).srgb_to_linear()
			blue += 1 if c.b > c.r * 1.5 and c.b > 0.002 else 0
			count += 1
	print("[direction] sky specks: %.2f%% of the card" % (100.0 * blue / count))
	_check(blue < count / 500, "a surface around the roughness cutoff shows no sky indoors")

	# The glowing panel over a glossy floor, a wall behind it: solid, then see-through.
	var floors: Array[float] = []
	for see_through in [false, true]:
		await _new_world(Color.BLACK)
		_box(Vector3(8, 0.2, 8), Vector3(0, -0.1, 0), _material(0.1, 0.15))
		_box(Vector3(8, 5, 0.2), Vector3(0, 2.5, -4), _material(0.5, 1.0))
		_panel(Vector2(1.5, 1.5), Vector3(0, 1.4, -2.5), Vector3.BACK, 3.0, see_through)
		_camera.look_at_from_position(Vector3(0, 1.7, 2.5), Vector3(0, 0, -0.6))
		floors.append(_mean(_middle(await _image(), 0.1)))
	print("[direction] floor under the panel: solid %.4f, see-through %.4f" % [floors[0], floors[1]])
	_check(floors[1] > floors[0] * 0.6, "a see-through glowing panel shows in the floor")

	print("[direction] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
