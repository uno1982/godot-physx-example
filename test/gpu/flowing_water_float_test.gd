extends SceneTree

# PhysXBuoyancy3D on a PhysXFlowingWater3D (through PhysXWaterBody3D, the water both water nodes are):
#   lake   a 1 x 0.5 x 1 m box of 250 kg in a still lake 2 m deep floats exactly as the same box does on a still
#          PhysXWaterSurface3D, and doesn't drift;
#   river  a 125 kg box dropped into a river running down a 1 in 33 channel 10 m wide (about 0.5 m deep): the
#          current carries it downstream (the buoyancy's drag works on the speed through the water; before, a river
#          slid under a floating box and left it where it was). The drag is linear, 60 N per m/s per m2 at the
#          box's draft: it takes up the water's speed slowly, about 40% of it 8 s after it lands.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_float_test.gd

const N := 128
const CELL := 0.5

var _t := 0
var _pass := true
var _lake: Node3D
var _river: Node3D
var _lake_box: RigidBody3D
var _still_box: RigidBody3D
var _river_box: RigidBody3D


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flowing_float] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D"):
		print("[flowing_float] FAIL: PhysXFlowingWater3D not registered")
		quit(1)
		return
	_lake = _water(Vector3(0, -2, 0), 0.0, PackedFloat32Array())
	var bed := PackedFloat32Array()
	bed.resize(N * N)
	for z in N:
		for x in N:
			var px := (x + 0.5) * CELL - N * CELL * 0.5
			var pz := (z + 0.5) * CELL - N * CELL * 0.5
			bed[z * N + x] = -0.03 * px + (3.0 if absf(pz) > 5.0 else 0.0)
	_river = _water(Vector3(100, 0, 0), -100.0, bed)
	_river.edge_mode = 2 # open
	_lake_box = _box(_lake, Vector3(0, 0.5, 0), 250.0)
	var still: Node3D = ClassDB.instantiate("PhysXWaterSurface3D")
	still.wave_amplitude = 0.0
	still.wind_speed = 0.0
	still.position = Vector3(-100, 0, 0)
	get_root().add_child(still)
	_still_box = _box(still, Vector3(-100, 0.5, 0), 250.0)
	physics_frame.connect(_physics)


func _water(p_at: Vector3, p_level: float, p_bed: PackedFloat32Array) -> Node3D:
	var w: Node3D = ClassDB.instantiate("PhysXFlowingWater3D")
	w.grid_resolution = N
	w.cell_size = CELL
	w.water_level = p_level
	w.fill_on_start = p_level > -50.0
	w.position = p_at
	if not p_bed.is_empty():
		w.set_terrain_heights(p_bed)
	get_root().add_child(w)
	return w


func _box(p_water: Node3D, p_at: Vector3, p_mass: float) -> RigidBody3D:
	var body := RigidBody3D.new()
	body.mass = p_mass
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1, 0.5, 1)
	cs.shape = shape
	body.add_child(cs)
	body.position = p_at
	var buoy: Node3D = ClassDB.instantiate("PhysXBuoyancy3D")
	buoy.set("disturb_water", false)
	body.add_child(buoy)
	get_root().add_child(body)
	buoy.set("water_surface_path", buoy.get_path_to(p_water))
	return body


func _check(p_label: String, p_ok: bool, p_detail: String) -> void:
	print("  [%s] %-52s %s" % ["ok" if p_ok else "FAIL", p_label, p_detail])
	if not p_ok:
		_pass = false


func _physics() -> void:
	_t += 1
	if _t == 2 and not _lake.is_simulating():
		print("[flowing_float] SKIP: no RenderingDevice (run with a window)")
		quit(0)
		return
	if _t == 5:
		_river.add_source(_river.position + Vector3(-28, 0, 0), 4.0, 20.0)
	if _t == 360:
		var at := _river.position + Vector3(-25, 0, 0)
		_river_box = _box(_river, Vector3(at.x, _river.sample_height(at) + 0.3, at.z), 125.0)
	if _t == 840:
		var y := _lake_box.global_position.y
		var still_y := _still_box.global_position.y
		_check("lake: floats as on PhysXWaterSurface3D", absf(y - still_y) < 0.01, "center %.3f m (%.3f there)" % [y, still_y])
		var drift := Vector2(_lake_box.global_position.x, _lake_box.global_position.z).length()
		_check("lake: no drift in still water", drift < 0.05, "%.3f m off" % drift)
		var p := _river_box.global_position
		var water: Vector3 = _river.sample_velocity(p)
		var v := _river_box.linear_velocity.x
		_check("river: the current carries the box downstream", water.x > 2.0 and v > water.x * 0.3, "box %.2f m/s, water %.2f m/s, %.1f m downstream" % [v, water.x, p.x - _river.position.x + 25.0])
		_check("river: the box stays afloat", p.y > _river.sample_height(p) - 0.5, "%.2f m above the surface" % (p.y - _river.sample_height(p)))
		print("[flowing_float] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
