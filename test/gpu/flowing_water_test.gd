extends SceneTree

# PhysXFlowingWater3D: water flowing over a HeightMapShape3D terrain, five grids side by side (128 cells of 0.5 m):
#   slosh   a column of water dropped into a walled pool: the total stays the same while it sloshes;
#   rest    a lake over a bumpy bed with an island: it stays still and level;
#   dig     water in a basin behind a ridge; a channel is dug through the ridge (the shape's map_data edited): the
#           water runs through into the dry pit beyond (0.6 m deep through a 6 m gap: a broad-crested weir passes
#           1.7 H^1.5 m3/s a meter of width, about 4.7 m3/s, some 52 m3 by the end), and none is made or lost;
#   raise   ground raised under a lake, above its surface: the water runs off it (all but a thin film the bed's
#           friction holds on the flat top), and none is lost;
#   source  a source of 2 m3/s for 2 s into a dry pool: 4 m3;
#   dam     a dam break over a dry, flat bed (no friction): a wall holding water 1 m deep is lowered. Ritter's solution:
#           the depth at the dam stays 4/9 m, the front runs at 2 sqrt(g h) (the depth 1 cm deep a little behind it,
#           at 5.96 m/s). On 0.5 m cells the scheme (first order) spreads the thin tip: about 4.3 m after 1 s. One
#           that doesn't carry the water's momentum along (virtual pipes) ran at a third of Ritter's, piled up behind
#           a wall of water;
#   slope   a river down a straight channel, 1 in 10, from a source at its head (friction 0.003, the edges open):
#           once steady, the water runs as fast as the bed's friction lets it, sqrt(g slope depth / friction) at the
#           depth it has (uniform flow; 5 m/s here). A linear damping caps the speed at g slope / damping (it did:
#           4.9 m/s at the old default 0.2).
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_test.gd

const N := 128
const CELL := 0.5
const MAP := 129 # the terrain's samples a side, 1 m apart: 128 m, past the 64 m grid

var _t := 0
var _pass := true
var _water := {}
var _shape := {}
var _v := {}


func _initialize() -> void:
	create_timer(90.0).timeout.connect(func() -> void:
		print("[flowing_water] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D"):
		print("[flowing_water] FAIL: PhysXFlowingWater3D not registered")
		quit(1)
		return
	var root := Node3D.new()
	get_root().add_child(root)
	_add("slosh", 0, func(_x: float, _z: float) -> float: return 0.0, 1.0, true)
	_add("rest", 1, func(x: float, z: float) -> float:
		var island := 2.5 - 0.15 * Vector2(x - 8.0, z).length_squared() * 0.1
		return maxf(-1.0 + 0.6 * sin(x * 0.4) * cos(z * 0.3), island), 1.0, true)
	_add("dig", 2, func(x: float, _z: float) -> float:
		return 2.0 if absf(x - 1.0) < 1.0 else -2.0, 0.0, false)
	_add("raise", 3, func(_x: float, _z: float) -> float: return 0.0, 1.0, true)
	_add("source", 4, func(_x: float, _z: float) -> float: return 0.0, 0.0, false)
	_add("dam", 5, func(x: float, _z: float) -> float: return 2.0 if x >= 0.0 else 0.0, 1.0, true)
	_w("dam").friction = 0.0
	_w("dam").damping = 0.0
	_add("slope", 6, func(x: float, z: float) -> float: return -0.1 * x + (3.0 if absf(z) > 2.0 else 0.0), -100.0, false)
	_w("slope").friction = 0.003
	_w("slope").edge_mode = 2 # open


func _add(p_name: String, p_slot: int, p_height: Callable, p_level: float, p_fill: bool) -> void:
	var at := Vector3(p_slot * 100.0, 0, 0)
	var body := StaticBody3D.new()
	body.position = at
	get_root().add_child(body)
	var cs := CollisionShape3D.new()
	var shape := HeightMapShape3D.new()
	shape.map_width = MAP
	shape.map_depth = MAP
	var data := PackedFloat32Array()
	data.resize(MAP * MAP)
	for z in MAP:
		for x in MAP:
			data[z * MAP + x] = p_height.call(x - (MAP - 1) * 0.5, z - (MAP - 1) * 0.5)
	shape.map_data = data
	cs.shape = shape
	body.add_child(cs)
	var water: Node3D = ClassDB.instantiate("PhysXFlowingWater3D")
	water.grid_resolution = N
	water.cell_size = CELL
	water.water_level = p_level
	water.fill_on_start = p_fill
	water.position = at
	get_root().add_child(water)
	water.terrain = water.get_path_to(cs)
	_water[p_name] = water
	_shape[p_name] = shape


func _check(p_label: String, p_ok: bool, p_detail: String) -> void:
	print("  [%s] %-58s %s" % ["ok" if p_ok else "FAIL", p_label, p_detail])
	if not p_ok:
		_pass = false


# Sets the terrain's height to p_h over the x, z box (local meters) of one grid.
func _edit(p_name: String, p_min: Vector2, p_max: Vector2, p_h: float) -> void:
	var shape: HeightMapShape3D = _shape[p_name]
	var data := shape.map_data
	for z in MAP:
		for x in MAP:
			var p := Vector2(x - (MAP - 1) * 0.5, z - (MAP - 1) * 0.5)
			if p.x >= p_min.x and p.x <= p_max.x and p.y >= p_min.y and p.y <= p_max.y:
				data[z * MAP + x] = p_h
	shape.map_data = data


func _w(p_name: String) -> Node3D:
	return _water[p_name]


func _at(p_name: String, p_x: float, p_z: float) -> Vector3:
	return _w(p_name).position + Vector3(p_x, 0, p_z)


# The water beyond the ridge (m3, sampled every meter).
func _pit_volume() -> float:
	var v := 0.0
	for z in range(-31, 32):
		for x in range(3, 32):
			v += _w("dig").sample_depth(_at("dig", x, z))
	return v


func _max_speed(p_name: String) -> float:
	var m := 0.0
	for z in range(-30, 31, 2):
		for x in range(-30, 31, 2):
			m = maxf(m, _w(p_name).sample_velocity(_at(p_name, x, z)).length())
	return m


func _physics() -> void:
	_t += 1
	if _t == 2 and not _w("slosh").is_simulating():
		print("[flowing_water] SKIP: no RenderingDevice (run with a window)")
		quit(0)
		return
	if _t == 5:
		_w("slosh").add_water(_at("slosh", -15, 0), 4.0, 3.0)
		_w("dig").add_water(_at("dig", -16, 0), 14.0, 2.0)
		_v["source_id"] = _w("source").add_source(_at("source", 0, 0), 2.0, 2.0)
	if _t == 5:
		_w("slope").add_source(_at("slope", -28, 0), 1.5, 2.0)
	if _t == 125:
		_w("source").remove_source(_v["source_id"])
	if _t == 60:
		_edit("dam", Vector2(-1, -64), Vector2(64, 64), 0.0)
	if _t == 120:
		_v["dam_depth"] = _w("dam").sample_depth(_at("dam", -0.5, 0)) # the wall's foot (bilinear between samples 1 m apart)
		var front := 0.0
		for i in 64:
			if _w("dam").sample_depth(_at("dam", i * 0.5 + 0.25, 0)) > 0.01:
				front = i * 0.5 + 0.25
		_v["dam_front"] = front
	if _t == 40:
		_v["slosh"] = _w("slosh").get_total_volume()
		_v["slosh_speed"] = _max_speed("slosh")
	if _t == 100:
		_v["raise"] = _w("raise").get_total_volume()
		_edit("raise", Vector2(-4, -4), Vector2(4, 4), 3.0)
	if _t == 240:
		_v["dig"] = _w("dig").get_total_volume()
		_v["pit_before"] = _pit_volume()
		_edit("dig", Vector2(-1, -3), Vector2(3, 3), -2.5)
	if _t == 900:
		_check("slosh: the dropped water moves", _v["slosh_speed"] > 0.2, "fastest %.2f m/s at 40" % _v["slosh_speed"])
		var s: float = _w("slosh").get_total_volume()
		_check("slosh: the total stays the same", absf(s - _v["slosh"]) < _v["slosh"] * 0.001, "%.2f m3 at 40, %.2f at 900" % [_v["slosh"], s])
		var speed := _max_speed("rest")
		_check("rest: the lake stays still", speed < 0.01, "fastest %.4f m/s" % speed)
		var worst := 0.0
		for p in [Vector2(-20, -20), Vector2(-10, 15), Vector2(20, -10), Vector2(25, 25)]:
			worst = maxf(worst, absf(_w("rest").sample_height(_at("rest", p.x, p.y)) - 1.0))
		_check("rest: the lake stays level", worst < 0.005, "surface off by %.4f m at most" % worst)
		_check("rest: the island stays dry", not _w("rest").is_wet(_at("rest", 8, 0)), "depth %.3f m on top" % _w("rest").sample_depth(_at("rest", 8, 0)))
		var pit := _pit_volume()
		_check("dig: water runs through the channel into the pit", _v["pit_before"] < 0.01 and pit > 35.0 and pit < 75.0, "%.1f m3 in the pit before, %.1f after (a weir: ~52)" % [_v["pit_before"], pit])
		var d: float = _w("dig").get_total_volume()
		_check("dig: none made or lost", absf(d - _v["dig"]) < _v["dig"] * 0.002, "%.2f m3 before the dig, %.2f after" % [_v["dig"], d])
		var top: float = _w("raise").sample_depth(_at("raise", 0, 0))
		_check("raise: the water runs off the raised ground", top < 0.05, "depth %.3f m on it" % top)
		var r: float = _w("raise").get_total_volume()
		_check("raise: none lost", absf(r - _v["raise"]) < _v["raise"] * 0.002, "%.2f m3 before, %.2f after" % [_v["raise"], r])
		var src: float = _w("source").get_total_volume()
		_check("source: 2 m3/s for 2 s", absf(src - 4.0) < 0.12, "%.3f m3" % src)
		_check("dam: the depth at the dam is 4/9 of the water's", absf(_v["dam_depth"] - 0.444) < 0.03, "%.3f m (Ritter 0.444)" % _v["dam_depth"])
		_check("dam: the front runs out over the dry bed", _v["dam_front"] > 3.25 and _v["dam_front"] < 6.5, "1 cm deep %.2f m out after 1 s (Ritter 5.96)" % _v["dam_front"])
		var h := 0.0
		var v := 0.0
		for x in [10.0, 14.0, 18.0]:
			h += _w("slope").sample_depth(_at("slope", x, 0)) / 3.0
			v += _w("slope").sample_velocity(_at("slope", x, 0)).x / 3.0
		var uniform := sqrt(9.81 * 0.1 * h / 0.003)
		_check("slope: the river runs as fast as friction lets it", h > 0.02 and absf(v - uniform) < uniform * 0.15, "%.2f m/s at %.3f m deep (uniform flow %.2f m/s)" % [v, h, uniform])
		print("[flowing_water] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)


func _process(_delta: float) -> bool:
	return false


func _init() -> void:
	physics_frame.connect(_physics)
