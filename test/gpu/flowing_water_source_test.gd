extends SceneTree

# PhysXWaterSource3D feeding PhysXFlowingWater3D, three walled 16 m basins (flat ground), 5 s of flow:
#   child    a source under its water, 2 m3/s: 10 m3 in;
#   over     a source next to its water in the tree, over its grid (found by position), 1 m3/s, plus a disabled
#            10 m3/s one: 5 m3 in;
#   drain    a drain picked by its water path, -1 m3/s, on a basin filled 0.5 m deep (128 m3): 5 m3 out; it's moved
#            across the basin halfway through, and drains there just the same.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_source_test.gd

const N := 32
const CELL := 0.5
const RUN := 300 # ticks at 60 Hz: 5 s

var _t := 0
var _pass := true
var _child: Node3D
var _over: Node3D
var _drain_water: Node3D
var _drain: Node3D
var _start := {}


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flowing_source] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXWaterSource3D"):
		print("[flowing_source] FAIL: PhysXWaterSource3D not registered")
		quit(1)
		return
	_child = _water(Vector3(0, 0, 0), -1.0)
	_source(_child, Vector3(0, 0, 0), 2.0, true, NodePath())
	_over = _water(Vector3(40, 0, 0), -1.0)
	_source(get_root(), Vector3(41, 0, 1), 1.0, true, NodePath())
	_source(get_root(), Vector3(39, 0, -1), 10.0, false, NodePath())
	_drain_water = _water(Vector3(80, 0, 0), 0.5)
	_drain = _source(get_root(), Vector3(77, 0, -3), -1.0, true, NodePath("/root/Drain"))
	physics_frame.connect(_physics)


func _water(p_at: Vector3, p_level: float) -> Node3D:
	var w: Node3D = ClassDB.instantiate("PhysXFlowingWater3D")
	w.grid_resolution = N
	w.cell_size = CELL
	w.water_level = p_level
	w.fill_on_start = p_level > 0.0
	w.terrain_collision_mask = 0 # flat at the node's height
	w.position = p_at
	if p_level > 0.0:
		w.name = "Drain"
	get_root().add_child(w)
	return w


func _source(p_parent: Node, p_at: Vector3, p_rate: float, p_enabled: bool, p_water: NodePath) -> Node3D:
	var s: Node3D = ClassDB.instantiate("PhysXWaterSource3D")
	s.rate = p_rate
	s.radius = 1.5
	s.enabled = p_enabled
	s.water = p_water
	p_parent.add_child(s)
	s.position = p_at # the root and the child test's water are at the origin
	return s


func _check(p_what: String, p_ok: bool, p_detail: String) -> void:
	print("[flowing_source] %s %s: %s" % ["ok  " if p_ok else "FAIL", p_what, p_detail])
	if not p_ok:
		_pass = false


func _physics() -> void:
	_t += 1
	if _t == 10:
		if not _child.is_simulating():
			print("[flowing_source] SKIP: no RenderingDevice (run with a window)")
			quit(0)
			return
		for w in [_child, _over, _drain_water]:
			_start[w] = w.get_total_volume()
	if _t == 10 + RUN / 2:
		_drain.global_position = Vector3(83, 0, 3)
	if _t == 10 + RUN + 6: # the readback trails a few ticks
		var child_in: float = _child.get_total_volume() - _start[_child]
		_check("child: 2 m3/s for 5 s", absf(child_in - 10.0) < 0.6, "%.2f m3" % child_in)
		var over_in: float = _over.get_total_volume() - _start[_over]
		_check("over the grid: 1 m3/s, the disabled one adds nothing", absf(over_in - 5.0) < 0.4, "%.2f m3" % over_in)
		var drained: float = _start[_drain_water] - _drain_water.get_total_volume()
		_check("drain by path, moved halfway: 1 m3/s out", absf(drained - 5.0) < 0.4, "%.2f m3 (of %.0f)" % [drained, _start[_drain_water]])
		var near: float = _drain_water.sample_depth(Vector3(83, 0, 3))
		var far: float = _drain_water.sample_depth(Vector3(77, 0, 3))
		_check("the drain works where it is now", near < far, "%.3f m there, %.3f m across" % [near, far])
		print("[flowing_source] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
