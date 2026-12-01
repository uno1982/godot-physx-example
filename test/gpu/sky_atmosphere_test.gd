extends SceneTree

# PhysXSkyAtmosphere3D: the sky's colors from the sun's height, the sun light it drives, the time of day, the clouds.
#   - noon: the sky high up is blue (blue > red) and brighter toward the horizon;
#   - sunset (sun 2 degrees up): the horizon toward the sun is red/orange (red > blue), the sun light warm and dimmer;
#   - night (sun 15 degrees down): the sky is dark and the sun light is hidden;
#   - get_sun_transmittance: high sun lets most light through (red > blue), the planet blocks a sun below the horizon;
#   - time of day at 45 N on the June solstice: noon sun 68.4 degrees up in the south (+Z), 6 h sun in the east (+X);
#   - an overcast cloud layer changes the sky above; a cloud type fills in its preset, Custom changes nothing;
#   - the sun light's own energy (1.5) is its full strength, and removing the sky puts the light back as it was;
#   - with only a moon light (no sun), the sky follows that light: night, the sun opposite it, the light not re-aimed.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/sky_atmosphere_test.gd

var _sky: Node3D
var _sun: DirectionalLight3D
var _cam: Camera3D
var _t := 0
var _pass := true
var _noon_light := 0.0
var _clear_top := Color()
var _moon: DirectionalLight3D
var _moon_basis := Basis()


func _initialize() -> void:
	# A broken test must fail and close its window, not hang.
	create_timer(60.0).timeout.connect(func() -> void:
		print("[sky] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXSkyAtmosphere3D"):
		print("[sky] FAIL: PhysXSkyAtmosphere3D not registered")
		quit(1)
		return
	var root := Node3D.new()
	get_root().add_child(root)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_SKY
	root.add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.light_energy = 1.5
	root.add_child(_sun)
	_sky = ClassDB.instantiate("PhysXSkyAtmosphere3D")
	root.add_child(_sky)
	_sky.sun = _sky.get_path_to(_sun)
	_cam = Camera3D.new()
	_cam.fov = 70
	root.add_child(_cam)
	# Looking toward the sun's azimuth (-Z), a little up: no ground in view, the horizon at the bottom.
	_cam.position = Vector3(0, 1.7, 0)
	_cam.rotation_degrees = Vector3(38, 0, 0) # 70 degree vertical view: the bottom row 3 degrees up
	_set_sun(60.0)


func _set_sun(elev: float) -> void:
	var to_sun := Vector3(0, sin(deg_to_rad(elev)), -cos(deg_to_rad(elev)))
	_sun.basis = Basis.looking_at(-to_sun)


func _px(img: Image, fx: float, fy: float) -> Color:
	return img.get_pixel(int(fx * (img.get_width() - 1)), int(fy * (img.get_height() - 1)))


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-58s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


func _frame_checks() -> void:
	var img := get_root().get_texture().get_image()
	var top := _px(img, 0.25, 0.05) # ~60 degrees up, off to the side of the sun
	var low := _px(img, 0.5, 0.97) # about 5 degrees up, toward the sun
	match _t:
		30:
			_check("noon: sky up high is blue", top.b > top.r * 1.2, "%s" % top)
			_check("noon: brighter toward the horizon", low.get_luminance() > top.get_luminance(), "low %.3f top %.3f" % [low.get_luminance(), top.get_luminance()])
			_noon_light = _sun.light_energy
			_check("noon: the light's own energy (1.5) dimmed a little", _noon_light > 1.2 and _noon_light < 1.5 and _sun.light_color.b > 0.7, "energy %.3f color %s" % [_noon_light, _sun.light_color])
			_clear_top = top
			_set_sun(2.0)
		60:
			_check("sunset: horizon toward the sun is bright and red", low.r > 0.3 and low.r > low.b * 1.5, "%s" % low)
			_check("sunset: sun light warm and dimmer", _sun.light_color.b < 0.4 and _sun.light_energy < _noon_light * 0.6, "energy %.3f color %s" % [_sun.light_energy, _sun.light_color])
			_set_sun(-15.0)
		90:
			_check("night: sky dark", top.get_luminance() < 0.08 and low.get_luminance() < 0.08, "top %.3f low %.3f" % [top.get_luminance(), low.get_luminance()])
			_check("night: sun light hidden", not _sun.visible, "visible %s energy %.4f" % [_sun.visible, _sun.light_energy])
			var t_high: Color = _sky.get_sun_transmittance(Vector3(0, 1, 0))
			var t_below: Color = _sky.get_sun_transmittance(Vector3(0, -0.1, 1).normalized())
			_check("transmittance: high sun mostly through, red > blue", t_high.r > 0.85 and t_high.r > t_high.b, "%s" % t_high)
			_check("transmittance: planet blocks a sun below the horizon", t_below.r == 0.0, "%s" % t_below)
			# Time of day.
			_sky.drive_sun_direction = true
			_sky.latitude = 45.0
			_sky.day_of_year = 172
			_sky.time_of_day = 12.0
			var noon: Vector3 = _sky.get_sun_direction()
			_check("time of day: June noon at 45 N is 68.4 degrees up", absf(rad_to_deg(asin(noon.y)) - 68.44) < 0.5, "%.2f" % rad_to_deg(asin(noon.y)))
			_check("time of day: noon sun in the south (+Z)", noon.z > 0.3 and absf(noon.x) < 0.01, "%s" % noon)
			_sky.time_of_day = 6.0
			var morning: Vector3 = _sky.get_sun_direction()
			_check("time of day: 6 h sun in the east (+X), up", morning.x > 0.8 and morning.y > 0.0, "%s" % morning)
		105:
			# Aimed every frame: physics interpolation off on it (else it, and the light shafts, trail by a frame).
			_check("driven: the light isn't physics-interpolated", _sun.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF, "mode %d" % _sun.physics_interpolation_mode)
			# Back to a fixed noon sun toward -Z for the clouds.
			_sky.drive_sun_direction = false
			_check("driven no more: its interpolation mode is back", _sun.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_INHERIT, "mode %d" % _sun.physics_interpolation_mode)
			_set_sun(60.0)
		120:
			_clear_top = top
			_sky.cloud_type = 3 # stratus
			_check("cloud type: stratus fills in its preset", is_equal_approx(_sky.cloud_altitude, 0.5) and is_equal_approx(_sky.cloud_thickness, 0.6) and _sky.cloud_coverage > 0.9, "altitude %.2f thickness %.2f coverage %.2f" % [_sky.cloud_altitude, _sky.cloud_thickness, _sky.cloud_coverage])
			_sky.cloud_altitude = 1.7
			_sky.cloud_type = 0 # custom
			_check("cloud type: Custom leaves the values", is_equal_approx(_sky.cloud_altitude, 1.7), "altitude %.2f" % _sky.cloud_altitude)
			_sky.clouds_enabled = true
			_sky.cloud_coverage = 1.0
		150:
			var sat_clear := _clear_top.s
			_check("clouds: overcast changes the sky (less saturated)", top.s < sat_clear * 0.7, "clear %s -> %s" % [_clear_top, top])
			# A night with no day: only a moon light, aimed by hand 20 degrees up toward -Z; the sky follows it.
			_sky.clouds_enabled = false
			_sky.sun = NodePath()
			_moon = DirectionalLight3D.new()
			_sky.get_parent().add_child(_moon)
			var to_moon := Vector3(0, sin(deg_to_rad(20.0)), -cos(deg_to_rad(20.0)))
			_moon.basis = Basis.looking_at(-to_moon)
			_moon_basis = _moon.basis
			_sky.moon = _sky.get_path_to(_moon)
		180:
			var to_sun: Vector3 = _sky.get_sun_direction()
			_check("moon only: the sun is opposite the moon light", to_sun.is_equal_approx(-_moon.basis.z), "sun %s moon %s" % [to_sun, _moon.basis.z])
			_check("moon only: the moon light stays where it's aimed", _moon.basis.is_equal_approx(_moon_basis), "%s" % _moon.basis)
			_check("moon only: the sky is night", top.get_luminance() < 0.08, "top %.3f" % top.get_luminance())
			_check("moon only: the moon light shines", _moon.visible and _moon.light_energy > 0.0, "visible %s energy %.4f" % [_moon.visible, _moon.light_energy])
			_check("moon only: the old sun light is put back", is_equal_approx(_sun.light_energy, 1.5) and _sun.visible, "energy %.3f visible %s" % [_sun.light_energy, _sun.visible])
			var xf := _sun.transform
			_sky.get_parent().remove_child(_sky)
			_check("removed: the light is back as it was", is_equal_approx(_sun.light_energy, 1.5) and _sun.light_color.is_equal_approx(Color(1, 1, 1)) and _sun.visible, "energy %.3f color %s visible %s" % [_sun.light_energy, _sun.light_color, _sun.visible])
			_sky.free()
			_sky = Node3D.new() # keeps _process running to the end
			print("[sky] ", "PASS" if _pass else "FAIL")
			quit(0 if _pass else 1)


func _process(_delta: float) -> bool:
	if _sky == null:
		return true
	_t += 1
	if _t % 30 == 0 or _t == 105:
		_frame_checks()
	return false
