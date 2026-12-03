extends SceneTree

# PhysXSkyAtmosphere3D.cloud_depth_aware: the volumetric clouds in front of the scene's geometry. An overcast layer
# (coverage 1) from 1 to 2 km up, and a black unshaded wall 400 m in front of the camera.
#   - camera inside the layer (1.5 km), depth-aware off: the wall is drawn over the clouds (black);
#   - on: the cloud between the camera and the wall hides it (bright);
#   - camera under the layer (300 m), on: the wall stays black (nothing between it and the camera);
#   - the sky's pixels (above the wall) are the same with it on and off.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/sky_depth_clouds_test.gd

var _sky: Node3D
var _cam: Camera3D
var _wall: MeshInstance3D
var _t := 0
var _pass := true
var _sky_off := 0.0


func _initialize() -> void:
	# A broken test must fail and close its window, not hang.
	create_timer(60.0).timeout.connect(func() -> void:
		print("[depth_clouds] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXSkyAtmosphere3D"):
		print("[depth_clouds] FAIL: PhysXSkyAtmosphere3D not registered")
		quit(1)
		return
	var root := Node3D.new()
	get_root().add_child(root)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_SKY
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	_sky = ClassDB.instantiate("PhysXSkyAtmosphere3D")
	root.add_child(_sky)
	if not "cloud_depth_aware" in _sky:
		print("[depth_clouds] FAIL: no cloud_depth_aware property")
		quit(1)
		return
	_sky.sun = _sky.get_path_to(sun)
	_sky.drive_sun_direction = true
	_sky.time_of_day = 12.0
	_sky.volumetric_clouds = true
	_sky.cloud_coverage = 1.0
	_sky.cloud_altitude = 1.0
	_sky.cloud_thickness = 1.0
	_sky.wind = Vector2.ZERO
	_cam = Camera3D.new()
	_cam.far = 20000.0
	root.add_child(_cam)
	# A wall across the lower half of the view, 400 m ahead: its top edge at the camera's height.
	_wall = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(4000, 3000, 10)
	_wall.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.BLACK
	_wall.material_override = mat
	root.add_child(_wall)
	_place(1500.0)


# Camera at p_height looking along -z; the wall's top at that height, 400 m ahead.
func _place(p_height: float) -> void:
	_cam.position = Vector3(0, p_height, 0)
	_cam.rotation_degrees = Vector3.ZERO
	_wall.position = Vector3(0, p_height - 1500.0, -400)


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-52s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


# Mean luminance of the wall (a patch below the center) and of the sky (a patch above it).
func _measure() -> Vector2:
	var img := get_root().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var wall := 0.0
	var sky := 0.0
	var n := 0
	for y in range(-20, 21, 4):
		for x in range(-40, 41, 8):
			wall += img.get_pixel(w / 2 + x, h * 3 / 4 + y).get_luminance()
			sky += img.get_pixel(w / 2 + x, h / 4 + y).get_luminance()
			n += 1
	return Vector2(wall / n, sky / n)


func _process(_delta: float) -> bool:
	_t += 1
	# The clouds' history needs a few frames to settle after each change.
	if _t == 60:
		var m := _measure()
		_sky_off = m.y
		_check("inside the layer, off: the wall shows", m.x < 0.05, "wall %.3f" % m.x)
		_sky.cloud_depth_aware = true
	elif _t == 120:
		var m := _measure()
		_check("inside the layer, on: the cloud hides the wall", m.x > 0.2, "wall %.3f" % m.x)
		_check("the sky is the same on and off", absf(m.y - _sky_off) < 0.03, "sky %.3f vs %.3f" % [m.y, _sky_off])
		_place(300.0)
	elif _t == 180:
		var m := _measure()
		_check("under the layer, on: the wall stays black", m.x < 0.05, "wall %.3f" % m.x)
		print("[depth_clouds] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
	return false
