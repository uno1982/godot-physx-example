extends SceneTree

# PhysXFlowingWater3D with no terrain shape takes its ground from the static collision under it (any terrain system:
# mesh terrains, a plugin's collision, CSG, buildings). A 32 m grid filled to 1 m over:
#   floor    a static box, its top at 0 m: 1 m of water;
#   block    a static box topped at 2 m over a quarter of the grid: dry (above the water);
#   pillar   a static box on collision layer 2, outside terrain_collision_mask: not ground, 1 m of water there;
#   rigid    a rigid box hanging over the floor (gravity off): moves, so not ground, 1 m of water under it;
#   step     a static box topped at 0.6 m: 0.4 m of water.
# The water and the floor are added BEFORE the bodies: the ground is read once they're all in the physics space.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_collision_test.gd

const N := 64
const CELL := 0.5

var _t := 0
var _pass := true
var _water: Node3D


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flowing_collision] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D"):
		print("[flowing_collision] FAIL: PhysXFlowingWater3D not registered")
		quit(1)
		return
	_water = ClassDB.instantiate("PhysXFlowingWater3D")
	_water.grid_resolution = N
	_water.cell_size = CELL
	_water.water_level = 1.0
	_water.fill_on_start = true
	_water.set("terrain_collision_mask", 1) # set(): an old build without it fails the checks, not the script
	_water.position = Vector3(0, 0.5, 0)
	get_root().add_child(_water)
	_static_box(Vector3(0, -0.5, 0), Vector3(40, 1, 40), 1) # floor, top at 0
	_static_box(Vector3(8, 1.0, 8), Vector3(16, 2, 16), 1) # block, top at 2 over x, z in 0..16
	_static_box(Vector3(-8, 2.0, 8), Vector3(2, 4, 2), 2) # pillar, layer 2
	_static_box(Vector3(8, 0.3, -8), Vector3(4, 0.6, 4), 1) # step, top at 0.6
	var rigid := RigidBody3D.new()
	rigid.gravity_scale = 0.0
	rigid.position = Vector3(-8, 3.0, -8)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3, 1, 3)
	cs.shape = box
	rigid.add_child(cs)
	get_root().add_child(rigid)
	physics_frame.connect(_physics)


func _static_box(p_center: Vector3, p_size: Vector3, p_layer: int) -> void:
	var body := StaticBody3D.new()
	body.position = p_center
	body.collision_layer = 1 << (p_layer - 1)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = p_size
	cs.shape = box
	body.add_child(cs)
	get_root().add_child(body)


func _check(p_what: String, p_ok: bool, p_detail: String) -> void:
	print("[flowing_collision] %s %s: %s" % ["ok  " if p_ok else "FAIL", p_what, p_detail])
	if not p_ok:
		_pass = false


func _depth(p_x: float, p_z: float) -> float:
	return _water.sample_depth(Vector3(p_x, 0, p_z))


func _physics() -> void:
	_t += 1
	if _t == 10 and not _water.is_simulating():
		print("[flowing_collision] SKIP: no RenderingDevice (run with a window)")
		quit(0)
		return
	if _t == 30:
		var floor_d := _depth(-8, 0)
		_check("floor: 1 m of water", absf(floor_d - 1.0) < 0.05, "%.3f m" % floor_d)
		var block_d := _depth(8, 8)
		_check("block above the water: dry", block_d < 0.01, "%.3f m" % block_d)
		var pillar_d := _depth(-8, 8)
		_check("pillar on another layer: not ground", absf(pillar_d - 1.0) < 0.05, "%.3f m" % pillar_d)
		var rigid_d := _depth(-8, -8)
		_check("rigid body: not ground", absf(rigid_d - 1.0) < 0.05, "%.3f m" % rigid_d)
		var step_d := _depth(8, -8)
		_check("step: 0.4 m of water", absf(step_d - 0.4) < 0.05, "%.3f m" % step_d)
		print("[flowing_collision] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
