extends SceneTree

# PhysXSkyAtmosphere3D's clouds with the camera on the cloud layer's top. An overcast layer (coverage 1) from 1.92 to
# 3.42 km up over a black unshaded ground (cloud_depth_aware on: the ground is geometry, its cloud the scene pass's);
# the camera looks down at it from heights stepped through the top in 10 cm steps. Every height must show the deck
# (bright). The way through the layer used to be tested by the sign of the near root at the top, which is about 0
# there: within float rounding of the top (a 0.5 m band at Earth's radius) every cloud vanished for the frame, and
# the scene pass left speckled rings over the ground.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/sky_cloud_layer_top_test.gd

const TOP := 3420.0 # m: cloud_altitude + cloud_thickness
const SETTLE := 60
const HOLD := 2 # frames per height (the frame read back was drawn with the previous placement)

var _sky: Node3D
var _cam: Camera3D
var _t := 0
var _heights: Array[float] = []
var _deck: Array[float] = []
var _above := 0.0


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[cloud_top] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXSkyAtmosphere3D"):
		print("[cloud_top] FAIL: PhysXSkyAtmosphere3D not registered")
		quit(1)
		return
	DisplayServer.window_set_size(Vector2i(640, 360))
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
	_sky.sun = _sky.get_path_to(sun)
	_sky.drive_sun_direction = true
	_sky.time_of_day = 12.0
	_sky.volumetric_clouds = true
	_sky.cloud_coverage = 1.0
	_sky.cloud_altitude = 1.92
	_sky.cloud_thickness = 1.5
	_sky.wind = Vector2.ZERO
	_sky.cloud_depth_aware = true
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60000, 60000)
	ground.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.BLACK
	ground.material_override = mat
	root.add_child(ground)
	_cam = Camera3D.new()
	_cam.far = 100000.0
	root.add_child(_cam)
	for i in range(-15, 16):
		_heights.append(TOP + i * 0.1)
	_place(TOP + 20.0)


# At x = z = 0 (the camera's offset from the planet's center is all height: the top's root is exactly 0 there), looking
# 30 degrees down.
func _place(p_height: float) -> void:
	_cam.position = Vector3(0, p_height, 0)
	_cam.rotation_degrees = Vector3(-30, 0, 0)


# Mean luminance of the lower half of the view.
func _lower_half() -> float:
	var img := get_root().get_texture().get_image()
	var s := 0.0
	var n := 0
	for y in range(img.get_height() / 2, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			s += img.get_pixel(x, y).get_luminance()
			n += 1
	return s / n


func _process(_delta: float) -> bool:
	_t += 1
	if _t < SETTLE:
		return false
	if _t == SETTLE:
		_above = _lower_half()
		_place(_heights[0])
		return false
	var i := (_t - SETTLE) / HOLD
	if (_t - SETTLE) % HOLD == 0:
		_deck.append(_lower_half())
		if i >= _heights.size():
			var worst := 0
			for k in _deck.size():
				if _deck[k] < _deck[worst]:
					worst = k
			var ok := _above > 0.3 and _deck[worst] > _above * 0.85
			print("  [%s] the deck shows at every height through the top %s" % ["ok" if ok else "FAIL", "deck %.3f 20 m above; darkest %.3f at %.1f m" % [_above, _deck[worst], _heights[mini(worst, _heights.size() - 1)]]])
			print("[cloud_top] %s" % ("PASS" if ok else "FAIL"))
			quit(0 if ok else 1)
			return true
		_place(_heights[i])
	return false
