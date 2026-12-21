extends SceneTree

# PXTGI3D's traced reflections on curved, normal-mapped chrome (a scooter's trim). Reflections are traced at half size,
# one ray per 2 x 2 pixels; a mirror-smooth surface whose normal changes from pixel to pixel showed each block's
# reflection with a hard edge to the next. A thin chrome ring (a trim) in a room with bold walls, the camera close (the
# tube about 30 pixels wide at 1080p), a mild noise normal map with CHROME_NORMAL set; measured on the ring's own pixels:
#   1. specks in Traced (2) and Traced + Probes (3): the share of pixels on the band where the tube turns away (within 4
#      pixels of its outline) whose brightness is far from their 3 x 3 neighbors' median (2: 0.030 before, 0.015 after;
#      3: 0.020 before, 0.010 after);
#   2. Traced still reflects the room (its colors vary as much as Godot's drawing of the probe, 0: not blurred flat).
# CHROME_SHOTS=<dir> saves the three images.
# Windowed only (PXTGI needs a RenderingDevice).

var failures := 0
var _room: Node3D
var _gi: Node3D
var _probe: ReflectionProbe
var _camera: Camera3D
var _bar: Node3D
var _ring_mesh: MeshInstance3D
var _chrome: StandardMaterial3D


func _check(ok: bool, what: String) -> void:
	print("[chrome] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	var sb := StaticBody3D.new()
	sb.position = at
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	sb.add_child(mesh)
	_room.add_child(sb)


func _build() -> void:
	_room = Node3D.new()
	root.add_child(_room)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	_room.add_child(we)

	# Bold walls, so the reflection changes a lot with direction.
	_box(Vector3(6, 0.2, 8), Vector3(0, -0.1, 0), Color(0.9, 0.9, 0.9))
	_box(Vector3(6, 0.2, 8), Vector3(0, 4.1, 0), Color(0.9, 0.9, 0.2))
	_box(Vector3(0.2, 4, 8), Vector3(-3.1, 2, 0), Color(0.9, 0.1, 0.1))
	_box(Vector3(0.2, 4, 8), Vector3(3.1, 2, 0), Color(0.1, 0.8, 0.1))
	_box(Vector3(6, 4, 0.2), Vector3(0, 2, -4.1), Color(0.1, 0.2, 0.9))
	_box(Vector3(6, 4, 0.2), Vector3(0, 2, 4.1), Color(0.9, 0.5, 0.1))
	for i in 5:
		_box(Vector3(0.4, 3.0, 0.4), Vector3(-2.0 + i, 1.5, -3.0), Color(0.05, 0.05, 0.05) if i % 2 == 0 else Color(1, 1, 1))

	var noise := FastNoiseLite.new()
	noise.frequency = 0.05
	var normals := NoiseTexture2D.new()
	normals.width = 512
	normals.height = 512
	normals.seamless = true
	normals.as_normal_map = true
	normals.bump_strength = 1.5
	normals.noise = noise
	await normals.changed
	var chrome := StandardMaterial3D.new()
	chrome.metallic = 1.0
	chrome.roughness = 0.02
	chrome.normal_enabled = OS.get_environment("CHROME_NORMAL") != ""
	chrome.normal_texture = normals
	_chrome = chrome
	var torus := TorusMesh.new()
	torus.inner_radius = 0.3
	torus.outer_radius = 0.33
	torus.rings = 128
	torus.ring_segments = 32
	_ring_mesh = MeshInstance3D.new()
	_ring_mesh.mesh = torus
	_ring_mesh.material_override = chrome
	_bar = StaticBody3D.new()
	_bar.position = Vector3(0, 1.5, -0.8)
	_bar.rotation_degrees = Vector3(80, 0, 0)
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(torus.get_faces())
	cs.shape = shape
	_bar.add_child(cs)
	_bar.add_child(_ring_mesh)
	_room.add_child(_bar)

	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.5, 1.0)
	light.light_energy = 3.0
	light.omni_range = 14.0
	_room.add_child(light)

	_probe = ReflectionProbe.new()
	_probe.position = Vector3(0, 2, 0)
	_probe.size = Vector3(6.2, 4.2, 8.2)
	_probe.box_projection = true
	_probe.intensity = 0.0
	_probe.update_mode = ReflectionProbe.UPDATE_ONCE
	_probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	_probe.visible = false
	_room.add_child(_probe)

	_gi = ClassDB.instantiate("PXTGI3D")
	_room.add_child(_gi)

	_camera = Camera3D.new()
	_camera.fov = 40.0
	_room.add_child(_camera)
	_camera.position = Vector3(0, 1.6, 0.6)
	_camera.look_at(_bar.position)
	_camera.current = true


func _image() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


# The ring's own pixels: drawn magenta for a frame. Its outline is kept: the specks sat on the band where the tube turns
# away from the camera.
func _mask() -> Dictionary:
	var flat := StandardMaterial3D.new()
	flat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flat.albedo_color = Color(1, 0, 1)
	_ring_mesh.material_override = flat
	await _frames(3)
	var img: Image = await _image()
	_ring_mesh.material_override = _chrome
	var magenta := func(x: int, y: int) -> bool:
		var c := img.get_pixel(x, y)
		return c.r > 0.9 and c.b > 0.9 and c.g < 0.1
	var keep := {}
	for y in range(2, img.get_height() - 3):
		for x in range(2, img.get_width() - 3):
			if not magenta.call(x, y):
				continue
			if true:
				# 2: in the band within 4 pixels of the outline; 1: farther in.
				var band := false
				for dy in [-4, 0, 4]:
					for dx in [-4, 0, 4]:
						if not magenta.call(clampi(x + dx, 0, img.get_width() - 1), clampi(y + dy, 0, img.get_height() - 1)):
							band = true
				keep[Vector2i(x, y)] = 2 if band else 1
	return keep


# Specks on the band (the share of pixels more than 0.12 in brightness from their 3 x 3 neighbors' median), and the
# spread of brightness over the whole ring.
func _grain(img: Image, mask: Dictionary) -> Vector2:
	var grain := 0.0
	var n := 0
	var mean := 0.0
	for p: Vector2i in mask:
		mean += img.get_pixel(p.x, p.y).get_luminance()
	mean /= maxf(mask.size(), 1)
	var spread := 0.0
	for p: Vector2i in mask:
		var l := img.get_pixel(p.x, p.y).get_luminance()
		spread += (l - mean) * (l - mean)
		if mask[p] != 2:
			continue
		# The median of the ring's own pixels around it (not the background's).
		var around: Array[float] = []
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if mask.has(p + Vector2i(dx, dy)):
					around.append(img.get_pixel(p.x + dx, p.y + dy).get_luminance())
		around.sort()
		if around.size() >= 5 and absf(l - around[around.size() / 2]) > 0.12:
			grain += 1.0
		n += 1
	return Vector2(grain / maxf(n, 1), sqrt(spread / maxf(mask.size(), 1)))


func _run() -> void:
	if not ClassDB.class_exists("PXTGI3D"):
		print("[chrome] SKIP: no PXTGI3D")
		quit(0)
		return
	await _build()
	var results := {}
	await _frames(10)
	var mask: Dictionary = await _mask()
	print("[chrome] ring pixels measured: %d" % mask.size())
	for mode in [0, 2, 3]:
		_gi.set("reflection_mode", mode)
		# Mode 0: Godot draws the probe itself (intensity 1); mode 3: PXTGI uses it (intensity 0).
		_probe.intensity = 1.0 if mode == 0 else 0.0
		_probe.visible = mode != 2
		await _frames(150)
		var img: Image = await _image()
		results[mode] = _grain(img, mask)
		if OS.get_environment("CHROME_SHOTS") != "":
			img.save_png(OS.get_environment("CHROME_SHOTS") + "/chrome_mode%d.png" % mode)
		print("[chrome] mode %d: specks %.4f, spread %.3f" % [mode, results[mode].x, results[mode].y])
	_check(results[2].x <= 0.02, "mode 2 no specks where the tube turns away: %.4f" % results[2].x)
	_check(results[3].x <= 0.015, "mode 3 no specks where the tube turns away: %.4f" % results[3].x)
	_check(results[2].y >= results[0].y * 0.5, "mode 2 still reflects the room: spread %.3f against Godot's %.3f" % [results[2].y, results[0].y])
	print("[chrome] %s" % ("PASS" if failures == 0 else "FAIL (%d)" % failures))
	quit(1 if failures > 0 else 0)
