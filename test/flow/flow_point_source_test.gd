extends SceneTree

# PhysXFlowPointEmitter3D.source (#40): the emitter takes its points from a PhysXParticleFluid3D (MPM) by itself each
# step. A block of fluid settles at x = 3; the emitter node sits at x = 1 (the fluid's world positions must still land
# on the fluid, not 1 m off) and carries cold smoke. After 2 s:
#   - the emitter has points, at most source_max_points, and they lie on the fluid (in world space);
#   - smoke where the fluid is, none at the mirrored spot (x = -3);
#   - a source path to something other than a fluid leaves the emitter with no points;
#   - with source cleared, set_points() works again.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/flow/flow_point_source_test.gd

const MAX_POINTS := 500

var _flow: Node3D
var _fluid: PhysXParticleFluid3D
var _emitter: Node3D
var _tick := 0
var _pass := true


func _initialize() -> void:
	# A broken test must fail and close its window, not hang.
	create_timer(40.0).timeout.connect(func() -> void:
		print("[flow_source] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlow3D"):
		print("[flow_source] SKIP: this build has no Flow support (flow_sdk=)")
		quit(0)
		return
	if not ClassDB.class_exists("PhysXFlowPointEmitter3D"):
		print("[flow_source] FAIL: Flow without PhysXFlowPointEmitter3D")
		quit(1)
		return
	var root := Node3D.new()
	get_root().add_child(root)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 3, 10), Vector3(0, 0.5, 0))

	var floor := StaticBody3D.new()
	floor.name = "Floor"
	var fs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(20, 0.4, 20)
	fs.shape = fb
	floor.add_child(fs)
	floor.position = Vector3(0, -0.2, 0)
	root.add_child(floor)

	_fluid = PhysXParticleFluid3D.new()
	_fluid.name = "Fluid"
	_fluid.solver = PhysXParticleFluid3D.SOLVER_MPM
	_fluid.particle_count = 8000
	_fluid.particle_size = 0.03
	_fluid.mpm_domain_size = Vector3(2, 2, 2)
	_fluid.spawn_region_size = Vector3(0.6, 0.6, 0.6)
	_fluid.spawn_on_ready = true
	_fluid.position = Vector3(3, 0.4, 0)
	_fluid.mpm_colliders = [NodePath("../Floor")]
	root.add_child(_fluid)

	_flow = ClassDB.instantiate("PhysXFlow3D")
	_flow.cpu_readback = true
	root.add_child(_flow)
	_emitter = ClassDB.instantiate("PhysXFlowPointEmitter3D")
	_emitter.name = "Points"
	_emitter.position = Vector3(1, 0, 0)
	_emitter.temperature = 0.0
	_emitter.smoke = 2.0
	_emitter.source_max_points = MAX_POINTS
	root.add_child(_emitter)
	_emitter.source = _emitter.get_path_to(_fluid)


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-52s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


func _physics_process(_delta: float) -> bool:
	if _flow == null:
		return true # skipped: no Flow in this build
	_tick += 1
	if _tick == 30 and _fluid.get_live_particle_count() == 0:
		print("[flow_source] SKIP: no fluid particles (no compute device)")
		quit(0)
		return true
	if _tick == 120:
		var s: Dictionary = _flow.get_stats()
		_check("Flow running", s.running, str(s.error))
		_check("source resolves", _emitter.get_source() == _fluid, str(_emitter.get_source()))
		var n: int = _emitter.get_point_count()
		_check("points taken, at most source_max_points", n > 50 and n <= MAX_POINTS, str(n))
		# The points are in the emitter's space: back to world, they must lie on the fluid.
		var pts: PackedVector3Array = _emitter.get_points()
		var off := 0
		var center := Vector3()
		for p in pts:
			var w: Vector3 = _emitter.to_global(p)
			center += w
			if absf(w.x - 3.0) > 1.2 or w.y < -0.3 or w.y > 1.2 or absf(w.z) > 1.2:
				off += 1
		center /= maxi(pts.size(), 1)
		var fc := Vector3()
		var all := _fluid.get_particle_positions()
		for p in all:
			fc += p
		fc /= maxi(all.size(), 1)
		# The node sits 1 m off: a missed world-to-node conversion would put the center 1 m away.
		_check("points lie on the fluid (world space)", off == 0 and pts.size() > 0 and center.distance_to(fc) < 0.15,
				"%d off, center %s, fluid center %s" % [off, center, fc])
		var at_fluid := 0.0
		for i in range(0, pts.size(), maxi(1, pts.size() / 20)):
			at_fluid = maxf(at_fluid, _flow.sample_smoke(_emitter.to_global(pts[i])))
		var mirrored: float = _flow.sample_smoke(Vector3(-center.x, center.y, center.z))
		_check("smoke where the fluid is", at_fluid > 0.2, "%.3f" % at_fluid)
		_check("no smoke at the mirrored spot", mirrored < 0.1 * at_fluid, "%.3f" % mirrored)
		_emitter.source = NodePath("../Floor")
	if _tick == 122:
		_check("non-fluid source: no points", _emitter.get_point_count() == 0, str(_emitter.get_point_count()))
		_emitter.source = NodePath()
		_emitter.set_points(PackedVector3Array([Vector3(0, 1, 0), Vector3(0, 1.1, 0)]))
	if _tick == 124:
		_check("source cleared: set_points() kept", _emitter.get_point_count() == 2, str(_emitter.get_point_count()))
		print("[flow_source] ", "PASS" if _pass else "FAIL")
		quit(0 if _pass else 1)
		return true
	return false
