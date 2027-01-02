extends SceneTree

# GPU soft bodies (PxDeformableVolume): an impulse moves the body by its momentum
# wherever it lands, awake or asleep; total_mass, collision_mask and a removed
# or moved floor take effect while it runs; a pin holds the point it names; a body
# at rest falls asleep and wakes when something lands on it.

const IMPULSE := 4.0 # N s on 2 kg: 2 m/s

var _b := {}
var _floors := {}
var _y := {}
var _t := 0
var _hit_awake := false
var _pin_at := Vector3()
var _ok := true

func _blob(key: String, at: Vector3) -> void:
	var sb := SoftBody3D.new()
	var m := BoxMesh.new()
	m.size = Vector3.ONE * 0.8
	m.subdivide_width = 3
	m.subdivide_height = 3
	m.subdivide_depth = 3
	sb.mesh = m
	sb.total_mass = 2.0
	sb.simulation_precision = 10
	sb.pressure_coefficient = 50.0
	sb.linear_stiffness = 0.8
	sb.position = at
	get_root().add_child(sb)
	_b[key] = sb

func _rid(key: String) -> RID:
	return _b[key].get_physics_rid()

func _count() -> int:
	return _b["central"].mesh.surface_get_array_len(0)

func _height(key: String) -> float:
	return PhysicsServer3D.soft_body_get_bounds(_rid(key)).get_center().y

func _asleep(key: String) -> bool:
	return PhysicsServer3D.soft_body_get_state(_rid(key), PhysicsServer3D.BODY_STATE_SLEEPING)

func _check(what: String, good: bool) -> void:
	print("[sbgpu_run] %s: %s" % [what, "ok" if good else "FAIL"])
	_ok = _ok and good

func _initialize() -> void:
	ProjectSettings.set_setting("physics/physx_3d/soft_body/mode", 2) # force GPU
	var x := -60.0
	for key in ["central", "spread", "heavy", "one", "mask", "floor", "moved", "pin", "hit", "still"]:
		var fl := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(10, 1, 10)
		cs.shape = box
		fl.add_child(cs)
		fl.position = Vector3(x, -0.5, 0)
		get_root().add_child(fl)
		_floors[key] = fl
		_blob(key, Vector3(x, 0.45, 0))
		x += 20.0

# How fast a body pushed up at 300 left the floor, from its rise 15 ticks on.
func _launch(key: String) -> float:
	var time := 15.0 / Engine.physics_ticks_per_second
	return (_height(key) - _y[key]) / time + 0.5 * 9.8 * time

func _physics_process(_d: float) -> bool:
	_t += 1
	if _t == 2 and RenderingServer.get_rendering_device() == null and not ClassDB.class_exists("PhysXCloth3D"):
		print("SKIP")
		quit(0)
		return true
	if _t == 300:
		for key in _b:
			_check("%s asleep after 5 s" % key, _asleep(key))
			_y[key] = _height(key)
		_b["heavy"].total_mass = 8.0
		_b["mask"].collision_mask = 0
		_b["mask"].collision_layer = 0
		_floors["floor"].queue_free()
		_floors["moved"].position.y -= 3.0
		_pin_at = PhysicsServer3D.soft_body_get_point_global_position(_rid("pin"), _count() - 1)
		PhysicsServer3D.soft_body_pin_point(_rid("pin"), _count() - 1, true)
		_floors["pin"].queue_free()
		var ball := RigidBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = SphereShape3D.new()
		ball.add_child(cs)
		ball.mass = 5.0
		ball.position = Vector3(_floors["hit"].position.x, 1.6, 0)
		get_root().add_child(ball)
		var up := Vector3(0, IMPULSE, 0)
		for key in ["central", "heavy"]:
			PhysicsServer3D.soft_body_apply_central_impulse(_rid(key), up)
		for i in _count():
			PhysicsServer3D.soft_body_apply_point_impulse(_rid("spread"), i, up / _count())
		# One point near the middle of the top.
		var best := 0
		var top := Vector3(_floors["one"].position.x, 0.9, 0)
		for i in _count():
			if PhysicsServer3D.soft_body_get_point_global_position(_rid("one"), i).distance_to(top) < PhysicsServer3D.soft_body_get_point_global_position(_rid("one"), best).distance_to(top):
				best = i
		PhysicsServer3D.soft_body_apply_point_impulse(_rid("one"), best, up)
	elif _t == 315:
		_check("central impulse: left at %.2f m/s (want 2)" % _launch("central"), absf(_launch("central") - 2.0) < 0.4)
		_check("the same spread over the points: %.2f m/s" % _launch("spread"), absf(_launch("spread") - 2.0) < 0.4)
		_check("the same on one point: %.2f m/s" % _launch("one"), absf(_launch("one") - 2.0) < 0.6)
		_check("four times the mass hardly leaves (%.3f m)" % (_height("heavy") - _y["heavy"]), _height("heavy") - _y["heavy"] < 0.1)
	elif _t > 315 and _t < 360:
		_hit_awake = _hit_awake or not _asleep("hit")
	elif _t == 360:
		_check("collision_mask 0 drops it through the floor (y %.2f)" % _height("mask"), _height("mask") < -1.0)
		_check("floor removed: it falls (y %.2f)" % _height("floor"), _height("floor") < -1.0)
		_check("floor moved down 3 m: it falls (y %.2f)" % _height("moved"), _height("moved") < -1.0)
		var off := PhysicsServer3D.soft_body_get_point_global_position(_rid("pin"), _count() - 1).distance_to(_pin_at)
		_check("the pinned point stays (%.3f m off)" % off, off < 0.01 and _height("pin") > -1.0)
		_check("a ball landing on it wakes it", _hit_awake)
		_check("the one left alone sleeps on", _asleep("still") and absf(_height("still") - _y["still"]) < 0.001)
		print("PASS" if _ok else "FAIL")
		quit(0 if _ok else 1)
	return false
