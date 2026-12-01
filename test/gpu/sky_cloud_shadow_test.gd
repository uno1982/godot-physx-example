extends SceneTree

# PhysXSkyAtmosphere3D.cloud_shadows: overcast volumetric clouds (coverage 1) over a wide ground, seen from 40 m up.
#   - with cloud_shadows off the ground is as bright as the sun makes it;
#   - on, the ground is clearly darker (under the cloud deck), and the sun light itself is dimmed by the cloud over
#     the camera but stays visible (hiding it would make PXTGI rebuild its lights);
#   - strength 0 leaves it as with shadows off; the sky above isn't touched;
#   - at midnight the moon light is dimmed by the cloud over the camera the same way (the shadows follow the moon).
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/sky_cloud_shadow_test.gd

var _sky: Node3D
var _t := 0
var _pass := true
var _off_ground := 0.0
var _off_sky := 0.0
var _sun: DirectionalLight3D
var _off_energy := 0.0
var _moon: DirectionalLight3D


func _initialize() -> void:
	# A broken test must fail and close its window, not hang.
	create_timer(60.0).timeout.connect(func() -> void:
		print("[cloud_shadow] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXSkyAtmosphere3D"):
		print("[cloud_shadow] FAIL: PhysXSkyAtmosphere3D not registered")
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
	_sun = sun
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	ground.mesh = pm
	root.add_child(ground)
	_sky = ClassDB.instantiate("PhysXSkyAtmosphere3D")
	root.add_child(_sky)
	_sky.sun = _sky.get_path_to(sun)
	_sky.drive_sun_direction = true
	_sky.time_of_day = 12.0
	_sky.volumetric_clouds = true
	_sky.cloud_coverage = 1.0
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 40, 0)
	cam.rotation_degrees = Vector3(-20, 0, 0)


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-52s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


# Mean brightness of the lower half (ground) and of a strip at the top (sky).
func _measure() -> Vector2:
	var img := get_root().get_texture().get_image()
	var g := 0.0
	var gn := 0
	for y in range(img.get_height() * 3 / 4, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			g += img.get_pixel(x, y).get_luminance()
			gn += 1
	var s := 0.0
	var sn := 0
	for x in range(0, img.get_width(), 8):
		s += img.get_pixel(x, 4).get_luminance()
		sn += 1
	return Vector2(g / gn, s / sn)


func _process(_delta: float) -> bool:
	if _sky == null:
		return true
	_t += 1
	match _t:
		150:
			var m := _measure()
			_off_ground = m.x
			_off_sky = m.y
			_off_energy = _sun.light_energy
			_sky.cloud_shadows = true
		200:
			var m := _measure()
			_check("overcast shadow darkens the ground", m.x < _off_ground * 0.85, "%.3f -> %.3f" % [_off_ground, m.x])
			_check("the sky isn't shadowed", absf(m.y - _off_sky) < 0.03, "%.3f -> %.3f" % [_off_sky, m.y])
			_check("the sun light is dimmed, not hidden", _sun.light_energy < _off_energy * 0.2 and _sun.visible, "energy %.3f -> %.3f, visible %s" % [_off_energy, _sun.light_energy, _sun.visible])
			_sky.cloud_shadow_strength = 0.0
		250:
			var m := _measure()
			_check("strength 0: as with shadows off", absf(m.x - _off_ground) < 0.02, "%.3f vs %.3f" % [m.x, _off_ground])
			# Midnight, full moon high in the south: shadows off first, for the moon light's clear-sky energy.
			_moon = DirectionalLight3D.new()
			_sky.get_parent().add_child(_moon)
			_sky.moon = _sky.get_path_to(_moon)
			_sky.time_of_day = 0.0
			_sky.cloud_shadow_strength = 1.0
			_sky.cloud_shadows = false
		300:
			_off_energy = _moon.light_energy
			_sky.cloud_shadows = true
		350:
			_check("night: the moon light is dimmed, not hidden", _off_energy > 0.0 and _moon.light_energy < _off_energy * 0.2 and _moon.visible, "energy %.3f -> %.3f, visible %s" % [_off_energy, _moon.light_energy, _moon.visible])
			print("[cloud_shadow] ", "PASS" if _pass else "FAIL")
			quit(0 if _pass else 1)
	return false
