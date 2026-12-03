extends SceneTree

# PhysXSkyAtmosphere3D's aerial perspective (the air between the camera and geometry, as Unreal's sky atmosphere):
# noon, no clouds, the camera 10 m up looking at the horizon.
#   - an opaque wall 30 km away sinks into the air: with aerial_perspective_distance_scale 0 it's as dark as its
#     material, with the default it's much brighter and bluer;
#   - an opaque box 50 m away (nearer than aerial_perspective_start_depth) isn't touched;
#   - a nearly opaque transparent pane 20 m away in front of the wall isn't hazed as the wall behind it (the pass runs
#     before the transparent pass: only what shows through the pane changes);
#   - the same with MSAA 4x (the pass draws into the multisampled buffer, so the resolve keeps it). Not on the Mobile
#     renderer: it doesn't resolve depth for compositor effects with MSAA (Godot's own limitation, it warns), so the
#     pass sees no geometry and draws nothing there.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/sky_aerial_perspective_test.gd
# Run it with --rendering-method mobile as well.

var _sky: Node3D
var _cam: Camera3D
var _t := 0
var _pass := true
var _shots := {}
const STEPS := ["on", "off", "msaa_on", "msaa_off"]


func _initialize() -> void:
	# A broken test must fail and close its window, not hang.
	create_timer(60.0).timeout.connect(func() -> void:
		print("[aerial] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXSkyAtmosphere3D"):
		print("[aerial] FAIL: PhysXSkyAtmosphere3D not registered")
		quit(1)
		return
	var root := Node3D.new()
	get_root().add_child(root)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_SKY
	we.environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	_sky = ClassDB.instantiate("PhysXSkyAtmosphere3D")
	root.add_child(_sky)
	_sky.sun = _sky.get_path_to(sun)
	_sky.drive_sun_direction = true
	_sky.time_of_day = 12.0
	_sky.clouds_enabled = false
	_sky.volumetric_clouds = false
	_sky.cirrus_coverage = 0.0
	_box(root, Vector3(0, 1000, -30000), Vector3(40000, 2000, 10), Color(0.05, 0.05, 0.05, 1.0))
	_box(root, Vector3(-6, 10, -50), Vector3(4, 4, 1), Color(0.5, 0.5, 0.5, 1.0))
	_box(root, Vector3(4, 10, -20), Vector3(3, 3, 0.1), Color(1.0, 0.0, 0.0, 0.9))
	_cam = Camera3D.new()
	_cam.far = 100000.0
	root.add_child(_cam)
	_cam.position = Vector3(0, 10, 0)


func _box(p_root: Node3D, p_pos: Vector3, p_size: Vector3, p_color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = p_size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = p_color
	if p_color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p_root.add_child(mi)
	mi.position = p_pos


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-58s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


# Mean color of a 5x5 block around where a world point lands.
func _at(p_img: Image, p_world: Vector3) -> Color:
	var scale := Vector2(p_img.get_size()) / get_root().get_visible_rect().size
	var s := _cam.unproject_position(p_world) * scale
	var acc := Color(0, 0, 0, 0)
	for dy in range(-2, 3):
		for dx in range(-2, 3):
			acc += p_img.get_pixel(clampi(int(s.x) + dx, 0, p_img.get_width() - 1), clampi(int(s.y) + dy, 0, p_img.get_height() - 1)).srgb_to_linear()
	return acc / 25.0


func _process(_delta: float) -> bool:
	_t += 1
	var step := (_t - 1) / 30
	if step >= STEPS.size():
		_report()
		return false
	if (_t - 1) % 30 == 0:
		var name: String = STEPS[step]
		get_root().msaa_3d = Viewport.MSAA_4X if name.begins_with("msaa") else Viewport.MSAA_DISABLED
		_sky.aerial_perspective_distance_scale = 0.0 if name.ends_with("off") else 1.0
	if (_t - 1) % 30 == 29:
		var img := get_root().get_texture().get_image()
		if OS.get_environment("AP_SHOTS") != "":
			img.save_png("res://excluded/ap_%s.png" % STEPS[step])
		# The wall clear of the others, the near box, the pane where the wall is behind it.
		_shots[STEPS[step]] = [_at(img, Vector3(12000, 600, -29990)), _at(img, Vector3(-6, 10, -49.5)), _at(img, Vector3(4, 10.8, -19.9))]
	return false


func _report() -> void:
	var lum := func(c: Color) -> float: return c.get_luminance()
	var on: Array = _shots["on"]
	var off: Array = _shots["off"]
	var wall_gain: float = lum.call(on[0]) - lum.call(off[0])
	_check("far wall (30 km) sinks into the air", wall_gain > 0.05 and on[0].b > off[0].b + 0.05, "lum %.3f -> %.3f, blue %.3f -> %.3f" % [lum.call(off[0]), lum.call(on[0]), off[0].b, on[0].b])
	var near_change: float = absf(lum.call(on[1]) - lum.call(off[1]))
	_check("near box (50 m, before the start depth) untouched", near_change < 0.01, "lum %.3f -> %.3f" % [lum.call(off[1]), lum.call(on[1])])
	var pane_change: float = absf(lum.call(on[2]) - lum.call(off[2]))
	_check("transparent pane isn't hazed as the wall behind it", pane_change < 0.25 * wall_gain, "change %.3f vs the wall's %.3f" % [pane_change, wall_gain])
	if RenderingServer.get_current_rendering_method() == "mobile":
		print("  [skip] MSAA 4x: the Mobile renderer gives compositor effects no depth with MSAA")
		print("[aerial] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
		return
	var m_on: Array = _shots["msaa_on"]
	var m_off: Array = _shots["msaa_off"]
	var m_gain: float = lum.call(m_on[0]) - lum.call(m_off[0])
	_check("MSAA 4x: the far wall still sinks into the air", m_gain > 0.5 * wall_gain, "gain %.3f vs %.3f without MSAA" % [m_gain, wall_gain])
	var m_pane: float = absf(lum.call(m_on[2]) - lum.call(m_off[2]))
	_check("MSAA 4x: the pane still isn't hazed", m_pane < 0.25 * maxf(m_gain, 1e-4), "change %.3f" % m_pane)
	print("[aerial] %s" % ("PASS" if _pass else "FAIL"))
	quit(0 if _pass else 1)
