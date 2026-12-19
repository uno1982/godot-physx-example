extends SceneTree

# PXTGI3D's radiance cache mustn't take what its memory held before for light. Buffers full of a large negative number are
# made and every other one freed, so the cache is likely to get their memory (Vulkan hands it back as it was), then the GI starts in a
# closed white room lit by a lamp. The wall settles to the same light as with the GI started again later, and stays there.
# Before the fix colored clouds and black patches spread over the room for good.
#   godot --path . --script res://test/gpu/pxtgi_cache_memory_test.gd [--rendering-driver vulkan]

const JUNK_BUFFERS := 48
const JUNK_FLOATS := (1 << 17) * 20 # the cache's own size

var _ok := true
var _junk: Array[RID] = []


func _check(cond: bool, msg: String) -> void:
	print("[cache-memory] %s %s" % ["ok  " if cond else "FAIL", msg])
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
	mesh.material_override.albedo_color = Color(0.9, 0.9, 0.9)
	mesh.material_override.roughness = 1.0
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)


func _dirty_memory() -> void:
	var rd := RenderingServer.get_rendering_device()
	var junk := PackedFloat32Array()
	junk.resize(JUNK_FLOATS)
	junk.fill(-1e20)
	var bytes := junk.to_byte_array()
	for i in JUNK_BUFFERS:
		_junk.push_back(rd.storage_buffer_create(bytes.size(), bytes))
	# Every other one: the rest keep their memory from going back to the system.
	for i in range(0, JUNK_BUFFERS, 2):
		rd.free_rid(_junk[i])


func _free_rest() -> void:
	for i in range(1, JUNK_BUFFERS, 2):
		RenderingServer.get_rendering_device().free_rid(_junk[i])


# The picture's darkest and brightest and its mean.
func _look() -> Vector3:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.resize(96, 54, Image.INTERPOLATE_NEAREST)
	var lo := 1e9
	var hi := 0.0
	var sum := 0.0
	for y in 54:
		for x in 96:
			var l := image.get_pixel(x, y).get_luminance()
			lo = minf(lo, l)
			hi = maxf(hi, l)
			sum += l
	return Vector3(lo, hi, sum / (96 * 54))


func _run() -> void:
	if DisplayServer.get_name() == "headless" or not ClassDB.class_exists("PXTGI3D"):
		print("[cache-memory] SKIP: needs a window and PXTGI3D")
		quit(0)
		return
	for side: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
		_box(Vector3(6.4, 6.4, 6.4) - side.abs() * 6.2, side * 3.1)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_COLOR
	world.environment.background_color = Color.BLACK
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	world.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	root.add_child(world)
	var lamp := SpotLight3D.new()
	lamp.position = Vector3(0, -2.5, 2)
	lamp.rotation_degrees.x = 90.0
	lamp.light_energy = 1.0
	lamp.spot_range = 8.0
	root.add_child(lamp)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.look_at_from_position(Vector3(0, -1, 2), Vector3(0, -1, -3))
	camera.make_current()
	for i in 10:
		await process_frame

	RenderingServer.call_on_render_thread(_dirty_memory)
	for i in 5:
		await process_frame
	var gi: Node3D = ClassDB.instantiate("PXTGI3D")
	root.add_child(gi)
	var looks: Array[Vector3] = []
	for block in 3:
		for i in 250:
			await process_frame
		looks.push_back(await _look())
		print("[cache-memory]      darkest %.3f, brightest %.3f, mean %.4f" % [looks[-1].x, looks[-1].y, looks[-1].z])
	var last := looks[2]
	_check(last.x > 0.05 and last.y < 0.98, "no black or white patches (%.3f to %.3f)" % [last.x, last.y])
	_check(absf(looks[1].z / last.z - 1.0) < 0.03, "the light is steady (mean %.4f, %.4f)" % [looks[1].z, last.z])

	RenderingServer.call_on_render_thread(_free_rest)
	print("[cache-memory] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
