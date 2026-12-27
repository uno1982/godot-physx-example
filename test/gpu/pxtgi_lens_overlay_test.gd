extends SceneTree

# PXTGI3D's reflections and a screen-space overlay on the camera (rain drops on the lens). The overlay is a transparent
# quad in front of the camera reading the screen texture: dark drops over the top half of the image only, where a
# bright wall is. A mirror floor in the bottom half reflects that wall. PXTGI marches reflections over last frame's
# image; the drops drawn over the wall must not turn up in the floor's reflection of it (they did: dark dots).
# Windowed only (PXTGI needs a RenderingDevice).

var failures := 0


func _check(ok: bool, what: String) -> void:
	print("[lens_overlay] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _init() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _box(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var sb := StaticBody3D.new()
	sb.position = at
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	sb.add_child(cs)
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	sb.add_child(mesh)
	parent.add_child(sb)


# Pixels in a screen rectangle (fractions of the image) darker than p_below.
func _dark(img: Image, p_rect: Rect2, p_below: float) -> int:
	var n := 0
	var x0 := int(p_rect.position.x * img.get_width())
	var x1 := int(p_rect.end.x * img.get_width())
	var y0 := int(p_rect.position.y * img.get_height())
	var y1 := int(p_rect.end.y * img.get_height())
	for y in range(y0, y1, 2):
		for x in range(x0, x1, 2):
			if img.get_pixel(x, y).get_luminance() < p_below:
				n += 1
	return n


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
	var room := Node3D.new()
	root.add_child(room)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	room.add_child(we)

	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.8, 0.8, 0.8)
	var mirror := StandardMaterial3D.new()
	mirror.albedo_color = Color(0.8, 0.8, 0.8)
	mirror.metallic = 1.0
	mirror.roughness = 0.05
	_box(room, Vector3(6, 0.2, 8), Vector3(0, -0.1, 0), mirror) # floor
	_box(room, Vector3(6, 0.2, 8), Vector3(0, 4.1, 0), white)
	_box(room, Vector3(0.2, 4, 8), Vector3(-3.1, 2, 0), white)
	_box(room, Vector3(0.2, 4, 8), Vector3(3.1, 2, 0), white)
	_box(room, Vector3(6, 4, 0.2), Vector3(0, 2, -4.1), white)
	_box(room, Vector3(6, 4, 0.2), Vector3(0, 2, 4.1), white)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3.5, 0)
	light.light_energy = 3.0
	light.omni_range = 14.0
	room.add_child(light)

	var gi: Node3D = ClassDB.instantiate("PXTGI3D")
	room.add_child(gi)
	gi.set("reflection_mode", 2)

	var camera := Camera3D.new()
	camera.fov = 70.0
	room.add_child(camera)
	camera.position = Vector3(0, 1.6, 1.5)
	camera.look_at(Vector3(0, 0.6, -3.0))
	camera.current = true

	# The drops: a grid of round spots over the top 40% of the image, each showing the screen behind it darkened.
	var overlay := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	overlay.mesh = quad
	overlay.position = Vector3(0, 0, -0.3)
	overlay.extra_cull_margin = 100.0
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
void fragment() {
	vec2 cell = fract(SCREEN_UV * vec2(24.0, 13.5)) - 0.5;
	float drop = (SCREEN_UV.y < 0.4 && length(cell) < 0.3) ? 1.0 : 0.0;
	ALBEDO = texture(screen_tex, SCREEN_UV + cell * 0.02).rgb * 0.1;
	ALPHA = drop;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	overlay.material_override = sm
	camera.add_child(overlay)

	await _frames(150)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://excluded/pxtgi_lens_overlay.png")
	# The drops on screen, over the wall, and the floor's reflection of that wall (below the horizon, away from the
	# drops, which stop at 40%).
	var drops := _dark(img, Rect2(0.3, 0.05, 0.4, 0.3), 0.4)
	var in_floor := _dark(img, Rect2(0.35, 0.62, 0.3, 0.25), 0.4)
	print("[lens_overlay] dark pixels: drops on the wall %d, in the floor's reflection %d" % [drops, in_floor])
	_check(drops > 200, "(the drops show on screen)")
	_check(in_floor < 20, "the floor's reflection of the wall doesn't show the drops drawn over it")

	print("[lens_overlay] %s" % ("PASS" if failures == 0 else "FAIL: %d" % failures))
	quit(0 if failures == 0 else 1)
