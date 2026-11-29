extends SceneTree

# PhysXFlowPointEmitter3D (#40): 41 points on an arc (an arcing stream) feed smoke into a PhysXFlow3D, read back with
# cpu_readback after 2 s. The node sits at z = 5, so the points (in its space) are there too. Per-point smoke: 2 on
# the left half of the arc, 0 on the right half. Cold smoke, no velocity: the gas stays where the points put it.
#   - smoke along the left half of the arc (at every 4th point);
#   - none along the right half (its points carry smoke 0) and none under the arc (no points there);
#   - none at z = 0 (the node's offset is applied);
#   - a second cloud (the same arc, all smoke, 5 m behind) feeds too: each cloud has its own SDK luid, which they
#     once shared, so only the last one fed the gas;
#   - clear_points() leaves the emitter with no points.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/flow/flow_point_emitter_test.gd

const N := 41
const OFFSET := Vector3(0, 0, 5)
const OFFSET2 := Vector3(0, 0, -5)

var _flow: Node3D
var _emitter: Node3D
var _emitter2: Node3D
var _tick := 0
var _pass := true


func _arc(t: float) -> Vector3:
	# x 0..4 m, y 1 m at both ends, 3 m at the top.
	var x := 4.0 * t
	return Vector3(x, 1.0 + 2.0 * (1.0 - pow(2.0 * t - 1.0, 2.0)), 0.0)


func _initialize() -> void:
	# A broken test must fail and close its window, not hang.
	create_timer(30.0).timeout.connect(func() -> void:
		print("[flow_points] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlow3D"):
		print("[flow_points] SKIP: this build has no Flow support (flow_sdk=)")
		quit(0)
		return
	if not ClassDB.class_exists("PhysXFlowPointEmitter3D"):
		print("[flow_points] FAIL: Flow without PhysXFlowPointEmitter3D")
		quit(1)
		return
	var root := Node3D.new()
	get_root().add_child(root)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(2, 2, 12), Vector3(2, 2, 5))
	_flow = ClassDB.instantiate("PhysXFlow3D")
	_flow.cpu_readback = true
	root.add_child(_flow)
	_emitter = ClassDB.instantiate("PhysXFlowPointEmitter3D")
	_emitter.position = OFFSET
	_emitter.temperature = 0.0
	_emitter.smoke = 2.0
	root.add_child(_emitter)
	var pts := PackedVector3Array()
	var smokes := PackedFloat32Array()
	for i in N:
		pts.append(_arc(float(i) / float(N - 1)))
		smokes.append(2.0 if i < N / 2 else 0.0)
	_emitter.set_points(pts)
	_emitter.set_point_smokes(smokes)
	_emitter2 = ClassDB.instantiate("PhysXFlowPointEmitter3D")
	_emitter2.position = OFFSET2
	_emitter2.temperature = 0.0
	_emitter2.smoke = 2.0
	root.add_child(_emitter2)
	_emitter2.set_points(pts)


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-52s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


func _physics_process(_delta: float) -> bool:
	if _flow == null:
		return true # skipped: no Flow in this build
	_tick += 1
	if _tick == 120:
		var s: Dictionary = _flow.get_stats()
		_check("Flow running", s.running, str(s.error))
		_check("41 points", _emitter.get_point_count() == N, str(_emitter.get_point_count()))
		var left_min := 1e9
		var right_max := 0.0
		# At the points: each one writes only the voxels around it (5 cm cells here, the points ~10 cm apart).
		for i in range(2, N / 2 - 1, 4):
			left_min = minf(left_min, _flow.sample_smoke(OFFSET + _arc(float(i) / float(N - 1))))
		for i in range(N / 2 + 2, N, 4):
			right_max = maxf(right_max, _flow.sample_smoke(OFFSET + _arc(float(i) / float(N - 1))))
		var under: float = _flow.sample_smoke(OFFSET + Vector3(2, 1.2, 0))
		var unshifted: float = _flow.sample_smoke(_arc(0.25))
		_check("smoke at every sampled point of the left half", left_min > 0.2, "min %.3f" % left_min)
		_check("no smoke along the right half (per-point smoke 0)", right_max < 0.1 * left_min, "max %.3f" % right_max)
		_check("no smoke under the arc", under < 0.1 * left_min, "%.3f" % under)
		_check("nothing at z = 0 (node offset applied)", unshifted < 0.1 * left_min, "%.3f" % unshifted)
		var second_min := 1e9
		for i in range(2, N - 1, 4):
			second_min = minf(second_min, _flow.sample_smoke(OFFSET2 + _arc(float(i) / float(N - 1))))
		_check("a second cloud feeds too (own luid)", second_min > 0.2, "min %.3f" % second_min)
		_emitter.clear_points()
		_check("clear_points()", _emitter.get_point_count() == 0, str(_emitter.get_point_count()))
		print("[flow_points] ", "PASS" if _pass else "FAIL")
		quit(0 if _pass else 1)
		return true
	return false
