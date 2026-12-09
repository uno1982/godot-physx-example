extends SceneTree

# PhysXFlowingWater3D.baked_state: a river channel (1 in 33, 10 m wide) fed 20 m3/s runs for 6 s, capture_state()
# takes it; a second water over the same ground, starting from that image (and its own source), is a running river
# from its first steps: the same volume of water and the current already flowing, not filling from dry.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_bake_test.gd

const N := 128
const CELL := 0.5

var _t := 0
var _pass := true
var _first: Node3D
var _second: Node3D
var _baked: Image
var _baked_volume := 0.0
var _baked_speed := 0.0


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flowing_bake] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D"):
		print("[flowing_bake] FAIL: PhysXFlowingWater3D not registered")
		quit(1)
		return
	_first = _water(Vector3(0, 0, 0))
	physics_frame.connect(_physics)


func _bed() -> PackedFloat32Array:
	var bed := PackedFloat32Array()
	bed.resize(N * N)
	for z in N:
		for x in N:
			var px := (x + 0.5) * CELL - N * CELL * 0.5
			var pz := (z + 0.5) * CELL - N * CELL * 0.5
			bed[z * N + x] = -0.03 * px + (3.0 if absf(pz) > 5.0 else 0.0)
	return bed


func _water(p_at: Vector3) -> Node3D:
	var w: Node3D = ClassDB.instantiate("PhysXFlowingWater3D")
	w.grid_resolution = N
	w.cell_size = CELL
	w.water_level = -100.0
	w.fill_on_start = false
	w.edge_mode = 2 # open
	w.position = p_at
	w.set_terrain_heights(_bed())
	get_root().add_child(w)
	w.add_source(p_at + Vector3(-28, 0, 0), 4.0, 20.0)
	return w


func _check(p_what: String, p_ok: bool, p_detail: String) -> void:
	print("[flowing_bake] %s %s: %s" % ["ok  " if p_ok else "FAIL", p_what, p_detail])
	if not p_ok:
		_pass = false


func _speed(p_water: Node3D) -> float:
	return p_water.sample_velocity(p_water.position + Vector3(-20, 0, 0)).x


func _physics() -> void:
	_t += 1
	if _t == 10 and not _first.is_simulating():
		print("[flowing_bake] SKIP: no RenderingDevice (run with a window)")
		quit(0)
		return
	if _t == 360:
		if not _first.has_method("capture_state"):
			_check("capture_state() exists", false, "no such method")
			print("[flowing_bake] FAIL")
			quit(1)
			return
		_baked = _first.capture_state()
		_baked_volume = _first.get_total_volume()
		_baked_speed = _speed(_first)
		_check("the first river runs", _baked_speed > 2.0 and _baked_volume > 30.0, "%.2f m/s, %.1f m3" % [_baked_speed, _baked_volume])
		_check("capture_state() gives the grid", _baked != null and _baked.get_width() == N, "%s" % [_baked.get_size() if _baked != null else "null"])
		_second = ClassDB.instantiate("PhysXFlowingWater3D")
		_second.grid_resolution = N
		_second.cell_size = CELL
		_second.water_level = -100.0
		_second.fill_on_start = false
		_second.edge_mode = 2
		_second.position = Vector3(100, 0, 0)
		_second.set("baked_state", _baked)
		_second.set_terrain_heights(_bed())
		get_root().add_child(_second)
		_second.add_source(_second.position + Vector3(-28, 0, 0), 4.0, 20.0)
	if _t == 370: # a few ticks in: the readback trails the start
		var volume: float = _second.get_total_volume()
		var speed := _speed(_second)
		_check("starts with the baked water", absf(volume - _baked_volume) < _baked_volume * 0.05, "%.1f m3 (baked %.1f)" % [volume, _baked_volume])
		_check("starts with the current running", speed > _baked_speed * 0.8, "%.2f m/s (baked %.2f)" % [speed, _baked_speed])
		print("[flowing_bake] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
