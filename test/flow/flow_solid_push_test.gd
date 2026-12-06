extends SceneTree

# PhysXFlow3D: moving solids push the gas (Discord question: a fan didn't move the smoke). Two gas setups 50 m apart,
# both with StaticBody3D solids moved by setting their transform, which report no velocity:
#   A. a box swept sideways at 3 m/s through a smoke slab carries smoke ahead of it (before: it cut through the slab
#      and carried none, 0.000 ahead);
#   B. a paddle spinning about its own center turns the smoke cloud with it (before: one velocity per shape, its
#      center's, which a shape spinning about its own center has none of; the cloud stayed as emitted, at -90 deg).
# The velocity comes from how the body moved (none reported); a spinning box goes in slices, each with its own.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/flow/flow_solid_push_test.gd

const SPEED := 3.0
const SPIN := 540.0 # deg/s
const B_ORIGIN := Vector3(50, 0, 0)
var _flow_a: Node3D
var _flow_b: Node3D
var _box: StaticBody3D
var _paddle: StaticBody3D
var _tick := 0
var _pass := true


func _initialize() -> void:
	create_timer(40.0).timeout.connect(func() -> void:
		print("[flow_push] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlow3D"):
		print("[flow_push] SKIP: this build has no Flow support (flow_sdk=)")
		quit(0)
		return
	var root := Node3D.new()
	get_root().add_child(root)
	_flow_a = _setup(root, Vector3.ZERO)
	_flow_b = _setup(root, B_ORIGIN)
	_box = _solid(root, Vector3(0.4, 1.0, 1.6), Vector3(-2.0, 0.6, 0))
	_paddle = _solid(root, Vector3(1.8, 0.8, 0.2), B_ORIGIN + Vector3(0, 0.6, 0))
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(25, 6, 30), Vector3(25, 0.5, 0))


func _setup(p_root: Node3D, p_at: Vector3) -> Node3D:
	var flow: Node3D = ClassDB.instantiate("PhysXFlow3D")
	flow.set("floor_enabled", true)
	flow.set("buoyancy", 0.0)
	flow.set("smoke_fade", 0.0)
	flow.set("cpu_readback", true)
	flow.position = p_at
	p_root.add_child(flow)
	var e: Node3D = ClassDB.instantiate("PhysXFlowEmitter3D")
	e.set("shape", 1)
	e.set("size", Vector3(1.0, 1.0, 2.0))
	e.set("temperature", 0.0)
	e.set("smoke", 1.0)
	e.set("couple_rate", 0.5)
	e.position = p_at + Vector3(0, 0.6, 0)
	p_root.add_child(e)
	e.set("flow", e.get_path_to(flow))
	return flow


func _solid(p_root: Node3D, p_size: Vector3, p_at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = p_size
	cs.shape = box
	body.add_child(cs)
	body.position = p_at
	p_root.add_child(body)
	return body


func _check(label: String, ok: bool, detail: String) -> void:
	print("  [%s] %-58s %s" % ["ok" if ok else "FAIL", label, detail])
	if not ok:
		_pass = false


func _physics_process(delta: float) -> bool:
	if _flow_a == null:
		return true
	_tick += 1
	# 2 s to fill the slabs, then A's sweep from x = -2 to +2 (1.33 s) while B's paddle turns; 1 s to settle.
	if _tick > 120:
		if _box.position.x < 2.0:
			_box.position.x += SPEED * delta
		_paddle.rotate_y(deg_to_rad(SPIN) * delta)
	if _tick == 260:
		var ahead := 0.0
		for x in [0.9, 1.3, 1.7]:
			for z in [-0.5, 0.0, 0.5]:
				ahead += _flow_a.sample_smoke(Vector3(x, 0.6, z))
		ahead /= 9.0
		# Which way B's cloud lies: the principal axis of its smoke over a grid (the slab is emitted lengthwise along
		# z, -90 deg).
		var sxx := 0.0
		var szz := 0.0
		var sxz := 0.0
		for gx in range(-6, 7):
			for gz in range(-6, 7):
				var px := gx * 0.2
				var pz := gz * 0.2
				var w: float = _flow_b.sample_smoke(B_ORIGIN + Vector3(px, 0.6, pz))
				sxx += w * px * px
				szz += w * pz * pz
				sxz += w * px * pz
		var axis := rad_to_deg(0.5 * atan2(2.0 * sxz, sxx - szz))
		var turned := minf(absf(axis + 90.0), absf(axis - 90.0))
		print("[flow_push] smoke carried ahead of the swept box %.3f; spun cloud's axis %.1f deg (turned %.1f deg)" % [ahead, axis, turned])
		_check("a box moved by its transform carries smoke ahead of it", ahead > 0.03, "(before: 0.000)")
		_check("a paddle spun by its transform turns the cloud with it", turned > 30.0, "(before: under 1 deg)")
		print("[flow_push] ", "PASS" if _pass else "FAIL")
		quit(0 if _pass else 1)
		return true
	return false
