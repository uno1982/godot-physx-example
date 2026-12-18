extends SceneTree

# PXTGI3D's light from a mesh whose glow is a few small parts far apart: eight bulbs over 14 m as one mesh light the
# floor as eight meshes of one bulb each do (not as one glowing box 14 m long), outside any body and on one, and turned
# and scaled by its node. Nothing else lights the scene; without bulbs the floor is black.
# Windowed only (PXTGI needs a RenderingDevice).

const BULBS := 8
var failures := 0


func _check(ok: bool, what: String) -> void:
	print("[emissive-parts] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _init() -> void:
	_run.call_deferred()


func _bulb_at(k: int) -> Vector3:
	return Vector3(-7 + 2 * k, 1.5 + 0.3 * sin(k), 0)


func _string(bulb: Mesh, frame: Transform3D) -> ArrayMesh:
	var st := SurfaceTool.new()
	for k in BULBS:
		st.append_from(bulb, 0, frame * Transform3D(Basis(), _bulb_at(k)))
	return st.commit()


func _scene(kind: String) -> Node3D:
	var s := Node3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	s.add_child(we)

	var floor_body := StaticBody3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(20, 0.2, 10)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.8, 0.8, 0.8)
	box.material = white
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = box
	floor_body.add_child(floor_mesh)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = box.size
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	s.add_child(floor_body)

	var glow := StandardMaterial3D.new()
	glow.emission_enabled = true
	glow.emission = Color.WHITE
	glow.emission_energy_multiplier = 12.0
	var bulb := SphereMesh.new()
	bulb.radius = 0.12
	bulb.height = 0.24
	bulb.radial_segments = 16
	bulb.rings = 8
	if kind == "separate":
		for k in BULBS:
			var mi := MeshInstance3D.new()
			mi.mesh = bulb
			mi.material_override = glow
			mi.position = _bulb_at(k)
			s.add_child(mi)
	elif kind != "none":
		var mi := MeshInstance3D.new()
		mi.material_override = glow
		if kind == "turned":
			# The same bulbs in the same places, through a node turned 35 degrees and at twice the size.
			mi.transform = Transform3D(Basis(Vector3(0, 1, 0), deg_to_rad(35)).scaled(Vector3(2, 2, 2)), Vector3(1, 0, 0))
		mi.mesh = _string(bulb, mi.transform.affine_inverse())
		if kind == "body":
			# A beam above the bulbs holds them.
			var body := StaticBody3D.new()
			var beam := CollisionShape3D.new()
			var beam_box := BoxShape3D.new()
			beam_box.size = Vector3(15, 0.05, 0.05)
			beam.shape = beam_box
			beam.position = Vector3(0, 2.2, 0)
			body.add_child(beam)
			body.add_child(mi)
			s.add_child(body)
		else:
			s.add_child(mi)

	s.add_child(ClassDB.instantiate("PXTGI3D"))
	var cam := Camera3D.new()
	s.add_child(cam)
	cam.look_at_from_position(Vector3(0, 7, 9), Vector3.ZERO)
	return s


# The light on the floor at 15 places, under the bulbs and beside them.
func _measure(kind: String) -> PackedFloat32Array:
	var s := _scene(kind)
	root.add_child(s)
	var cam: Camera3D = s.get_child(s.get_child_count() - 1)
	cam.current = true
	for i in 240:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var to_pixels := Vector2(img.get_size()) / root.get_visible_rect().size
	var out := PackedFloat32Array()
	for x: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		for z: float in [0.7, 2.0, 3.5]:
			var p := Vector2i(cam.unproject_position(Vector3(x, 0.1, z)) * to_pixels)
			var sum := 0.0
			for dy in range(-4, 5):
				for dx in range(-4, 5):
					sum += img.get_pixelv(p + Vector2i(dx, dy)).srgb_to_linear().get_luminance()
			out.push_back(sum / 81.0)
	s.queue_free()
	await process_frame
	return out


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: PXTGI needs a windowed run")
		quit(0)
		return
	root.size = Vector2i(1280, 720)
	var separate := await _measure("separate")
	var darkest := 1.0
	for v in separate:
		darkest = minf(darkest, v)
	_check(darkest > 0.004, "eight separate bulbs light the floor (at least %.4f)" % darkest)
	for kind: String in ["one", "turned", "body"]:
		var got := await _measure(kind)
		var low := INF
		var high := 0.0
		for i in got.size():
			low = minf(low, got[i] / maxf(separate[i], 1e-5))
			high = maxf(high, got[i] / maxf(separate[i], 1e-5))
		_check(low > 0.85 and high < 1.15, "one mesh of eight bulbs (%s) lights it the same: %.2f to %.2f of it" % [kind, low, high])
	var none := await _measure("none")
	var most := 0.0
	for v in none:
		most = maxf(most, v)
	_check(most < 0.001, "no bulbs, no light (%.4f)" % most)
	print("[emissive-parts] %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
