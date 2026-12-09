extends SceneTree

# PhysXFlowingWater3D's wind waves: a still lake with wind_speed 6 m/s gets the wind sea's slopes in its default
# material (wind_deriv_tex, the FFT ocean's derivatives on a wind_tile_size tile), and seen from above under a sun and
# a sky its surface glints and varies far more than the same lake with wind_speed 0, which has no waves. (Before, still
# water had only noise drifting with the current, which traced the slow eddies of a lake.)
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_wind_test.gd

var _t := 0
var _pass := true
var _windy: Node3D
var _calm: Node3D
var _cam: Camera3D
var _spread := {}


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flowing_wind] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D"):
		print("[flowing_wind] FAIL: PhysXFlowingWater3D not registered")
		quit(1)
		return
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	get_root().add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 160, 0)
	get_root().add_child(sun)
	_windy = _lake(Vector3(-100, -2, 0), 6.0)
	_calm = _lake(Vector3(100, -2, 0), 0.0)
	_cam = Camera3D.new()
	get_root().add_child(_cam)
	physics_frame.connect(_physics)


func _lake(p_at: Vector3, p_wind: float) -> Node3D:
	var w: Node3D = ClassDB.instantiate("PhysXFlowingWater3D")
	w.set("grid_resolution", 128)
	w.set("terrain_collision_mask", 0)
	w.set("water_level", 0.0)
	w.set("wind_speed", p_wind)
	w.position = p_at
	get_root().add_child(w)
	return w


func _material(p_water: Node3D) -> ShaderMaterial:
	for c in p_water.get_children(true):
		if c is MeshInstance3D:
			return c.material_override
	return null


func _check(p_ok: bool, p_what: String) -> void:
	print("[flowing_wind] %s: %s" % ["ok" if p_ok else "FAIL", p_what])
	_pass = _pass and p_ok


# How much the brightness changes from pixel to pixel over the middle of the view (the water fills it): waves make it
# glint and vary; the sky's smooth gradient across flat water barely does.
func _measure(p_name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_root().get_texture().get_image()
	if OS.get_environment("SAVE") != "":
		img.save_png("res://excluded/sw/wind_test_%s.png" % p_name)
	var w := img.get_width()
	var h := img.get_height()
	var sum := 0.0
	var n := 0
	for y in range(int(h * 0.3), int(h * 0.9), 3):
		for x in range(int(w * 0.2), int(w * 0.8) - 2, 3):
			sum += absf(img.get_pixel(x, y).get_luminance() - img.get_pixel(x + 2, y).get_luminance())
			n += 1
	_spread[p_name] = sum / n


func _physics() -> void:
	_t += 1
	if _t == 100:
		_cam.look_at_from_position(_windy.position + Vector3(0, 8, 14), _windy.position + Vector3(0, 2, -6))
	if _t == 110:
		await _measure("windy")
	if _t == 115:
		_cam.look_at_from_position(_calm.position + Vector3(0, 8, 14), _calm.position + Vector3(0, 2, -6))
	if _t == 125:
		await _measure("calm")
	if _t != 130:
		return
	var m := _material(_windy)
	_check(m != null and m.get_shader_parameter("wind_deriv_tex") != null, "the windy lake's material has the wind's slopes")
	var mc := _material(_calm)
	_check(mc != null and mc.get_shader_parameter("wind_deriv_tex") == null, "no wind, no wind waves in the material")
	_check(_spread["windy"] > 2.5 * _spread["calm"] and _spread["windy"] > 0.002, "the wind's waves show: brightness varies %.4f between pixels, %.4f without wind" % [_spread["windy"], _spread["calm"]])
	print("[flowing_wind] %s" % ("PASS" if _pass else "FAIL"))
	quit(0 if _pass else 1)
