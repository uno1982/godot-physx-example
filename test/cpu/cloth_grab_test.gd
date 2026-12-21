extends SceneTree

# A PhysXCloth3D sheet settles on a floor; a PhysXClothGrabber3D at its middle
# picks it up, lifts it to 1.5 m, then lets go. Checks the grab holds (the sheet
# hangs from the grabber) and the release drops it back on the floor.

const LIFT := 1.5

var mode := PhysXCloth3D.SIM_CPU
var _cloth: PhysXCloth3D
var _grabber: Node3D
var _tick := 0
var _grabbed_signal := 0
var _released_signal := 0
var _start := Vector3()

func _initialize() -> void:
	if not ClassDB.class_exists("PhysXClothGrabber3D"):
		print("[cloth_grab] FAIL: PhysXClothGrabber3D not registered")
		quit(1)
		return
	var root := Node3D.new()
	get_root().add_child(root)

	var floor_body := StaticBody3D.new()
	var fc := CollisionShape3D.new()
	var fs := BoxShape3D.new()
	fs.size = Vector3(10, 1, 10)
	fc.shape = fs
	floor_body.add_child(fc)
	floor_body.position = Vector3(0, -0.5, 0)
	root.add_child(floor_body)

	_cloth = PhysXCloth3D.new()
	_cloth.simulation_mode = mode
	_cloth.grid_columns = 18
	_cloth.grid_rows = 18
	_cloth.grid_size = Vector2(1.4, 1.4)
	_cloth.pin_mode = PhysXCloth3D.PIN_NONE
	_cloth.wind_enabled = false
	_cloth.rotation_degrees = Vector3(-90, 0, 0)
	_cloth.position = Vector3(0, 0.3, 0)
	root.add_child(_cloth)

	_grabber = ClassDB.instantiate("PhysXClothGrabber3D")
	_grabber.set("radius", 0.15)
	root.add_child(_grabber)
	_grabber.set("cloth", _grabber.get_path_to(_cloth))
	_grabber.connect("grabbed", func(_n: int) -> void: _grabbed_signal += 1)
	_grabber.connect("released", func() -> void: _released_signal += 1)

func _world_box() -> AABB:
	return _cloth.global_transform * _cloth.get_aabb()

func _fail(msg: String) -> void:
	print("[cloth_grab] FAIL: ", msg)
	quit(1)

func _physics_process(_d: float) -> bool:
	_tick += 1
	if _cloth == null:
		return true
	if _tick == 2:
		print("[cloth_grab] gpu = ", _cloth.is_gpu_accelerated())
	if _tick == 120:
		var box := _world_box()
		_start = Vector3(box.get_center().x, box.position.y + 0.1, box.get_center().z)
		_grabber.global_position = _start
		_grabber.set("grabbing", true)
		var held: int = _grabber.call("get_held_vertex_count")
		var verts: PackedInt32Array = _cloth.get_grabbed_vertices(_grabber)
		print("[cloth_grab] held %d at %s" % [held, _start])
		if held < 3 or verts.size() != held:
			_fail("grab held %d vertices (list %d)" % [held, verts.size()])
			return true
	if _tick > 120 and _tick <= 180:
		_grabber.global_position = _start.lerp(Vector3(_start.x, LIFT, _start.z), (_tick - 120) / 60.0)
	if _tick == 300:
		var box := _world_box()
		var top := box.end.y
		print("[cloth_grab] lifted: top %.3f bottom %.3f" % [top, box.position.y])
		if absf(top - LIFT) > 0.2:
			_fail("lifted sheet top at %.3f, grabber at %.2f" % [top, LIFT])
			return true
		if box.size.y < 0.6:
			_fail("sheet does not hang (height %.3f)" % box.size.y)
			return true
		_grabber.set("grabbing", false)
		if _cloth.get_grabbed_vertices(_grabber).size() != 0:
			_fail("still held after release")
			return true
	if _tick == 480:
		var box := _world_box()
		print("[cloth_grab] dropped: top %.3f" % box.end.y)
		if box.end.y > 0.8:
			_fail("released sheet did not fall (top %.3f)" % box.end.y)
			return true
		if _grabbed_signal != 1 or _released_signal != 1:
			_fail("signals grabbed %d released %d" % [_grabbed_signal, _released_signal])
			return true
		print("[cloth_grab] PASS")
		quit(0)
	return false
