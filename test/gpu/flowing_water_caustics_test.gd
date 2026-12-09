extends SceneTree

# Caustics of a PhysXFlowingWater3D (caustics_enabled), read back from get_caustics_texture() (R light, G water):
#   default  a new node has caustics off (the pass draws every frame, so it's opt-in, as on PhysXWaterSurface3D);
#   windy    a pool 2 m deep and 16 m square with a wind sea: light is focused under the water, none lands farther
#            than the waves can bend it (0.4 m) outside it, and the water mask covers the pool's area as seen from
#            the sun;
#   calm     the same pool without wind is flat: no focus at all, until a body circling in it makes ripples, which
#            focus light.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_caustics_test.gd

const N := 64
const CELL := 0.5
const POOL := 8.0 # half width
const SUN := Vector3(-0.35, -1.0, -0.25)

var _t := 0
var _pass := true
var _windy: Node3D
var _calm: Node3D
var _flat_top := -1.0


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flowing_caustics] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D"):
		print("[flowing_caustics] FAIL: PhysXFlowingWater3D not registered")
		quit(1)
		return
	var fresh: Node = ClassDB.instantiate("PhysXFlowingWater3D")
	_check("a new node has caustics off", fresh.get("caustics_enabled") == false)
	fresh.free()
	_windy = _pool(Vector3(0, 0, 0), 6.0)
	_calm = _pool(Vector3(100, 0, 0), 0.0)
	physics_frame.connect(_physics)


func _pool(p_at: Vector3, p_wind: float) -> Node3D:
	var bed := PackedFloat32Array()
	bed.resize(N * N)
	for z in N:
		for x in N:
			var px := (x + 0.5) * CELL - N * CELL * 0.5
			var pz := (z + 0.5) * CELL - N * CELL * 0.5
			bed[z * N + x] = 0.0 if absf(px) < POOL and absf(pz) < POOL else 3.0
	var w: Node3D = ClassDB.instantiate("PhysXFlowingWater3D")
	w.grid_resolution = N
	w.cell_size = CELL
	w.water_level = 2.0
	w.fill_on_start = true
	w.position = p_at
	w.wind_speed = p_wind
	w.set_terrain_heights(bed)
	w.caustics_sun_direction = SUN
	w.caustics_enabled = true
	get_root().add_child(w)
	return w


func _physics() -> void:
	_t += 1
	var t := _t / 60.0
	if _t == 2 and not _windy.is_simulating():
		print("[flowing_caustics] SKIP: no RenderingDevice (run with a window)")
		quit(0)
		return
	if _t == 120:
		var w := _read(_windy)
		var c := _read(_calm)
		if w.is_empty() or c.is_empty():
			_fail("no caustics texture")
			_finish()
			return
		print("[flowing_caustics] windy: brightest %.3f, mean under water %.4f, brightest beyond 0.4 m outside %.4f, water %.3f of the map" % [w.top, w.mean_wet, w.top_dry, w.wet_fraction])
		_check("windy: light focused under the water", w.top > 0.1 and w.mean_wet > 0.005)
		_check("windy: no light beyond 0.4 m outside the water", w.top_dry < 0.001)
		# The pool's area as the sun sees it, over the map's.
		var he: float = _windy.get_caustics_half_extent()
		var expect := 4.0 * POOL * POOL * absf(SUN.normalized().y) / (4.0 * he * he)
		print("[flowing_caustics] windy: water mask %.3f of the map, expected %.3f" % [w.wet_fraction, expect])
		_check("windy: water mask matches the pool", absf(w.wet_fraction - expect) < 0.25 * expect)
		print("[flowing_caustics] calm: brightest %.4f" % c.top)
		_flat_top = c.top
		_check("calm: flat water focuses nothing", c.top < 0.02)
	# Calm pool: a body circling 3 m around the center from 2 s.
	if t >= 2.0:
		var a := (t - 2.0) * 1.5
		_calm.submit_sphere(1, _calm.position + Vector3(3.0 * cos(a), 2.0, 3.0 * sin(a)), 0.5, 1.0)
	if _t == 300:
		var c := _read(_calm)
		print("[flowing_caustics] calm with a body: brightest %.3f, mean under water %.4f" % [c.get("top", 0.0), c.get("mean_wet", 0.0)])
		_check("calm: a body's ripples focus light", not c.is_empty() and c.top > 0.05)
		_finish()


func _finish() -> void:
	print("[flowing_caustics] %s" % ("PASS" if _pass else "FAIL"))
	quit(0 if _pass else 1)


# Statistics of the map, every 4th texel: brightest light, mean light where water (G > 0.5), brightest light where
# no water is within 0.4 m (light refracted near a shore lands a little beyond it, as the waves tilt it), and the
# fraction of texels with water.
func _read(p_water: Node3D) -> Dictionary:
	var tex = p_water.get_caustics_texture()
	if not (tex is Texture2DRD):
		return {}
	var rd := RenderingServer.get_rendering_device()
	var rid: RID = (tex as Texture2DRD).texture_rd_rid
	if rd == null or not rid.is_valid():
		return {}
	var n := rd.texture_get_format(rid).width
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RGBAH, rd.texture_get_data(rid, 0))
	var top := 0.0
	var top_dry := 0.0
	var sum_wet := 0.0
	var wet := 0
	var all := 0
	for y in range(0, n, 4):
		for x in range(0, n, 4):
			var px := img.get_pixel(x, y)
			all += 1
			top = maxf(top, px.r)
			if px.g > 0.5:
				wet += 1
				sum_wet += px.r
			elif px.r > top_dry and not _water_near(img, x, y, ceili(0.4 / (2.0 * p_water.get_caustics_half_extent() / n))):
				top_dry = px.r
	return {top = top, top_dry = top_dry, mean_wet = sum_wet / maxf(wet, 1), wet_fraction = float(wet) / all}


func _water_near(p_img: Image, p_x: int, p_y: int, p_r: int) -> bool:
	var n := p_img.get_width()
	for dy in range(-p_r, p_r + 1, 2):
		for dx in range(-p_r, p_r + 1, 2):
			if p_img.get_pixel(clampi(p_x + dx, 0, n - 1), clampi(p_y + dy, 0, n - 1)).g > 0.0:
				return true
	return false


func _check(p_what: String, p_ok: bool) -> void:
	print("[flowing_caustics]   %s: %s" % [p_what, "ok" if p_ok else "FAILED"])
	if not p_ok:
		_pass = false


func _fail(p_msg: String) -> void:
	print("[flowing_caustics] FAIL: %s" % p_msg)
	_pass = false
