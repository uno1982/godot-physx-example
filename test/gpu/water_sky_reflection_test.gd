extends SceneTree

# The water reflects the sky itself under PXTGI3D, as without it. Its surface is alpha blended, so it would take the light
# of the small SDFGI grid PXTGI keeps around the camera: a blurry sky near the camera, the real one past the grid, and a
# hard edge between them. Looking over still water, PXTGI must not change the water; with receive_gi on it does (so the
# view shows the fault). And both waters hand receive_gi and layers to the mesh they draw.
#   godot --path . --script res://test/gpu/water_sky_reflection_test.gd

const SETTLE := 240

var _ok := true


func _check(cond: bool, msg: String) -> void:
	print("[water_sky] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	_run.call_deferred()


# Brightness down the left of the picture, from just under the horizon to the bottom (far to near water), 0 to 255.
func _profile() -> PackedFloat32Array:
	for i in SETTLE:
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var rows := PackedFloat32Array()
	for y in range(image.get_height() * 55 / 100, image.get_height()):
		var sum := 0.0
		for x in 64:
			var c := image.get_pixel(image.get_width() / 16 + x, y)
			sum += (c.r + c.g + c.b) / 3.0
		rows.append(sum / 64.0 * 255.0)
	return rows


func _largest_difference(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var most := 0.0
	for i in a.size():
		most = maxf(most, absf(a[i] - b[i]))
	return most


func _surface(water: Node3D) -> MeshInstance3D:
	for child in water.get_children(true):
		if child is MeshInstance3D:
			return child
	return null


func _run() -> void:
	if DisplayServer.get_name() == "headless" or not ClassDB.class_exists("PXTGI3D"):
		print("[water_sky] SKIP: needs a window and PXTGI3D")
		quit(0)
		return
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_SKY
	world.environment.sky = Sky.new()
	world.environment.sky.sky_material = ProceduralSkyMaterial.new()
	root.add_child(world)
	var water := PhysXWaterSurface3D.new()
	water.wave_amplitude = 0.0
	water.render_extent = 200.0
	# The node's own material is unshaded; waters that reflect bring one that is lit.
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode blend_mix;\nvoid fragment() { ALBEDO = vec3(0.05, 0.1, 0.12); ROUGHNESS = 0.04; ALPHA = 0.6; }"
	var material := ShaderMaterial.new()
	material.shader = shader
	water.water_material = material
	root.add_child(water)
	# PXTGI stays off in a scene with nothing to trace: a seabed, not drawn (its own light would show through the water).
	var seabed := StaticBody3D.new()
	seabed.position.y = -6.0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(200, 1, 200)
	seabed.add_child(shape)
	root.add_child(seabed)
	var gi: Node3D = ClassDB.instantiate("PXTGI3D")
	gi.visible = false
	root.add_child(gi)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.look_at_from_position(Vector3(0, 4, 0), Vector3(0, 2, -15))
	camera.make_current()

	var without: PackedFloat32Array = await _profile()
	gi.visible = true
	var with: PackedFloat32Array = await _profile()
	water.receive_gi = true
	var receiving: PackedFloat32Array = await _profile()
	var changed := _largest_difference(without, with)
	var fault := _largest_difference(without, receiving)
	_check(changed < 1.0, "PXTGI leaves the water's reflection alone (largest difference %.1f of 255)" % changed)
	_check(fault > 4.0, "receive_gi on: the water takes the GI's light (largest difference %.1f of 255)" % fault)

	for type in ["PhysXWaterSurface3D", "PhysXFlowingWater3D"]:
		var node: Node3D = ClassDB.instantiate(type)
		node.layers = 2
		root.add_child(node)
		await process_frame
		await process_frame
		var mesh := _surface(node)
		_check(mesh != null and mesh.gi_mode == GeometryInstance3D.GI_MODE_DISABLED and mesh.layers == 2, "%s: no GI by default, layers set before it entered the scene" % type)
		node.receive_gi = true
		node.layers = 4
		_check(mesh != null and mesh.gi_mode == GeometryInstance3D.GI_MODE_STATIC and mesh.layers == 4, "%s: receive_gi and layers changed while it runs" % type)
		node.queue_free()
	print("[water_sky] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
