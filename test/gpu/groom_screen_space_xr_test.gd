extends SceneTree

# PhysXGroom3D's Screen Space hair through a two-eye XR camera (Godot's MobileVR, lens distortion off): in each eye
# the hair must be where Mesh mode puts it (Godot draws that per eye). Per eye, the hair's footprint (the frame with
# the hair against one without it) and its weighted center, Screen Space against Mesh. The passes used to run once for
# the combined camera over the whole frame: the hair landed beside the head in both eyes.
# Needs XR shaders, which only a project setting turns on (no override at run time):
#   a temporary override.cfg in the project with [xr] shaders/enabled=true (release_scripts/run_suite.ps1 writes it for
#   *_xr_test.gd), then: godot --path . --script res://test/gpu/groom_screen_space_xr_test.gd
# Without it there's one view: prints SKIP.

const MAX_SHIFT := 12.0 # px: the two modes' hair centers may differ this much (thin strands vs the mesh's cards)

var _hair: Node3D
var _t := 0
var _pass := true
var _off: Array[Image] = []
var _mesh: Array[Image] = []


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[groom_xr] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXGroom3D"):
		print("[groom_xr] SKIP: this build has no groom support (alembic_sdk=)")
		quit(0)
		return
	if not ProjectSettings.get_setting("xr/shaders/enabled", false):
		print("[groom_xr] SKIP: XR shaders are off (run with an override.cfg setting xr/shaders/enabled=true)")
		quit(0)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var root := Node3D.new()
	get_root().add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.5, 0.55, 0.6)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(1, 1, 1)
	root.add_child(env)
	_hair = ClassDB.instantiate("PhysXGroom3D")
	_hair.groom = load("res://demo/common/hair/hair_long.abc")
	_hair.simulate = false
	_hair.root_color = Color(0, 0, 0)
	_hair.tip_color = Color(0, 0, 0)
	_hair.render_mode = 0
	root.add_child(_hair)
	var box: AABB = _hair.groom.get_aabb()
	var origin := XROrigin3D.new()
	root.add_child(origin)
	origin.position = box.get_center() + Vector3(0, 0, maxf(box.size.y, box.size.x) * 2.2)
	var cam := XRCamera3D.new()
	origin.add_child(cam)
	cam.current = true
	var mvr := XRServer.find_interface("Native mobile")
	mvr.set("k1", 0.0)
	mvr.set("k2", 0.0)
	mvr.set("eye_height", 0.0)
	if not mvr.initialize():
		print("[groom_xr] FAIL: MobileVR failed to initialize")
		quit(1)
		return
	get_root().use_xr = true


func _grab() -> Array[Image]:
	var out: Array[Image] = []
	var rid := get_root().get_texture().get_rid()
	for layer in 2:
		out.append(RenderingServer.texture_2d_layer_get(rid, layer))
	return out


# The hair's footprint in one eye (luminance change against the frame without it): its sum and weighted center.
func _footprint(p_on: Image, p_off: Image) -> Vector3:
	var sum := 0.0
	var c := Vector2.ZERO
	for y in range(0, p_on.get_height(), 2):
		for x in range(0, p_on.get_width(), 2):
			var d := absf(p_on.get_pixel(x, y).get_luminance() - p_off.get_pixel(x, y).get_luminance())
			sum += d
			c += Vector2(x, y) * d
	c /= maxf(sum, 1e-9)
	return Vector3(c.x, c.y, sum)


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-56s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


func _process(_delta: float) -> bool:
	if _hair == null:
		return false
	_t += 1
	if _t == 60:
		if XRServer.primary_interface == null or XRServer.primary_interface.get_view_count() != 2:
			print("[groom_xr] SKIP: no two-view XR interface")
			quit(0)
			return true
		_mesh = _grab()
		_hair.visible = false
	elif _t == 80:
		_off = _grab()
		_hair.render_mode = 1
		_hair.visible = true
	elif _t == 140:
		var screen := _grab()
		for e in 2:
			var m := _footprint(_mesh[e], _off[e])
			var s := _footprint(screen[e], _off[e])
			_check("eye %d: Screen Space hair draws" % e, s.z > m.z * 0.3, "footprint %.0f (Mesh %.0f)" % [s.z, m.z])
			var shift := Vector2(s.x - m.x, s.y - m.y).length()
			_check("eye %d: Screen Space hair where Mesh hair is" % e, shift < MAX_SHIFT, "centers %d,%d vs %d,%d: %.1f px apart" % [s.x, s.y, m.x, m.y, shift])
		print("[groom_xr] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
		return true
	return false
