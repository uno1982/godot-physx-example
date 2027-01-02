extends SceneTree

# PhysXCloth3D settings changed while it runs act as if it had been built with
# them, on the GPU solver and on the CPU one. Per setting, three cloths: one
# left at the start value, one built with the new value, one changed to it on
# tick 2. The changed one must end up with the built one, not the start one.

# name, start value, new value, kind of scene
const CASES := [
	["stiffness", 1.0, 0.0, "hang"],
	["bend_stiffness", 0.0, 1.0, "ledge"],
	["damping", 0.0, 4.0, "fall"],
	["density", 0.1, 2.0, "wind"],
	["collision_enabled", true, false, "floor"],
	["collision_mask", 1, 2, "floor"],
	["collision_friction", 1.0, 0.0, "slope"],
]
const TICKS := 90
const WIND_AT := 300 # long after the cloth left on the floor settled

var _modes := [PhysXCloth3D.SIM_GPU, PhysXCloth3D.SIM_CPU]
var _mode := 0
var _root: Node3D
var _cloths := [] # per case: [start, built, changed]
var _resets: PhysXCloth3D
var _freezes: PhysXCloth3D
var _rests: PhysXCloth3D
var _settled: PhysXCloth3D
var _frozen_at := Vector3()
var _t := 0
var _ok := true

func _cloth(kind: String, at: Vector3) -> PhysXCloth3D:
	var c := PhysXCloth3D.new()
	c.simulation_mode = _modes[_mode]
	c.grid_columns = 12
	c.grid_rows = 12
	c.grid_size = Vector2(1, 1)
	c.drag = 0.0
	c.lift = 0.0
	c.position = at
	c.pin_mode = PhysXCloth3D.PIN_NONE
	match kind:
		"hang":
			c.pin_mode = PhysXCloth3D.PIN_TOP_EDGE
			c.density = 5.0
		"ledge": # two rows held: clamped, not hinged
			c.pinned_vertices = PackedInt32Array(range(24))
			c.rotation_degrees.x = -90
		"wind":
			c.drag = 1.0
			c.wind_enabled = true
			c.wind = Vector3(0, 0, 8)
		"floor":
			c.rotation_degrees.x = -90
			c.position.y = 0.3
		"slope":
			c.rotation_degrees.x = -90 + 25
			c.position.y = 20.15
	return c

func _start() -> void:
	_root = Node3D.new()
	var slab := func(at: Vector3, tilt: float) -> void:
		var b := StaticBody3D.new()
		var s := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(400, 1, 12)
		s.shape = box
		b.add_child(s)
		b.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(tilt)), at)
		b.transform.origin -= b.transform.basis.y * 0.5
		_root.add_child(b)
	slab.call(Vector3(0, 0, 0), 0.0)
	slab.call(Vector3(0, 20, 0), 25.0)
	_cloths.clear()
	for i in CASES.size():
		var three := []
		for k in 3:
			var c := _cloth(CASES[i][3], Vector3(i * 9.0 + k * 3.0, 60, 0))
			c.set(CASES[i][0], CASES[i][2] if k == 1 else CASES[i][1])
			_root.add_child(c)
			three.append(c)
		_cloths.append(three)
	# Two more fall freely: one is put back with reset(), one frozen for a while with simulating.
	_resets = _cloth("fall", Vector3(-9, 60, 0))
	_freezes = _cloth("fall", Vector3(-15, 60, 0))
	_root.add_child(_resets)
	_root.add_child(_freezes)
	_rests = _cloth("floor", Vector3(-21, 0, 0))
	_root.add_child(_rests)
	_settled = _cloth("floor", Vector3(-27, 0, 0))
	_settled.drag = 1.0
	_root.add_child(_settled)
	get_root().add_child(_root)
	_t = 0

# Where the cloth has gone: the mean of its vertices.
func _mean(c: PhysXCloth3D) -> Vector3:
	var m := Vector3()
	var all := c.get_vertex_positions()
	for v in all:
		m += v
	return m / all.size() - Vector3(c.global_position.x, 0, 0)

func _check(what: String, good: bool) -> void:
	print("[cloth_set] %s %s: %s" % ["gpu" if _modes[_mode] == PhysXCloth3D.SIM_GPU else "cpu", what, "ok" if good else "FAIL"])
	_ok = _ok and good

func _initialize() -> void:
	_start()

func _physics_process(_d: float) -> bool:
	_t += 1
	if _t == 1 and _modes[_mode] == PhysXCloth3D.SIM_GPU and not _cloths[0][0].is_gpu_accelerated():
		print("SKIP: no CUDA device, GPU half not run")
		_next()
	elif _t == 2:
		for i in CASES.size():
			_cloths[i][2].set(CASES[i][0], CASES[i][2])
	elif _t == 30:
		_resets.reset()
		_freezes.simulating = false
	elif _t == 32:
		_frozen_at = _mean(_freezes)
		_check("reset() put it back (%.3f m from its start)" % absf(_mean(_resets).y - 60.0), absf(_mean(_resets).y - 60.0) < 0.05)
	elif _t == 60:
		_check("rests on the floor", absf(_mean(_rests).y) < 0.15)
		_rests.collision_enabled = false
		_check("simulating off holds it (moved %.3f m)" % _mean(_freezes).distance_to(_frozen_at), _mean(_freezes).distance_to(_frozen_at) < 0.001)
		_freezes.simulating = true
	elif _t == 62:
		var went := _mean(_freezes).distance_to(_frozen_at)
		_check("and on again carries on from there (%.3f m in 2 ticks)" % went, went > 0.05 and went < 0.5)
	elif _t == TICKS:
		_check("collision off drops it through the floor it lay on (y %.2f)" % _mean(_rests).y, _mean(_rests).y < -0.5)
		for i in CASES.size():
			var a := _mean(_cloths[i][0])
			var b := _mean(_cloths[i][1])
			var c := _mean(_cloths[i][2])
			var apart := a.distance_to(b)
			var off := c.distance_to(b)
			var good := apart > 0.005 and off < 0.35 * apart
			_ok = _ok and good
			print("[cloth_set] %s %s: start and built end %.3f m apart, changed one %.3f m from built: %s" % [
				"gpu" if _modes[_mode] == PhysXCloth3D.SIM_GPU else "cpu", CASES[i][0], apart, off, "ok" if good else "FAIL"])
	elif _t == WIND_AT:
		_frozen_at = _mean(_settled)
		_settled.wind = Vector3(0, 8, 0)
	elif _t == WIND_AT + 40:
		_check("wind wakes a settled cloth (moved %.3f m)" % _mean(_settled).distance_to(_frozen_at), _mean(_settled).distance_to(_frozen_at) > 0.1)
		return _next()
	return false

func _next() -> bool:
	_root.free()
	_mode += 1
	if _mode < _modes.size():
		_start()
		return false
	print("PASS" if _ok else "FAIL")
	quit(0 if _ok else 1)
	return true
