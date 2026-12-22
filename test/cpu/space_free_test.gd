extends SceneTree

# Freeing a space takes what's in it out first, as on Godot Physics and Jolt: its bodies and areas are left in no
# space, and can join another or be freed afterward.

var _t := 0
var _ok := true
var _body: RID
var _body2: RID
var _area: RID
var _shape: RID


func _check(cond: bool, msg: String) -> void:
	print("[space_free] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	print("[space_free] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine", "?"))
	var ps := PhysicsServer3D
	var space := ps.space_create()
	ps.space_set_active(space, true)
	_shape = ps.box_shape_create()
	ps.shape_set_data(_shape, Vector3(0.5, 0.5, 0.5))
	_body = ps.body_create()
	ps.body_set_mode(_body, PhysicsServer3D.BODY_MODE_RIGID)
	ps.body_add_shape(_body, _shape)
	ps.body_set_space(_body, space)
	ps.body_set_state(_body, PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), Vector3(0, 5, 0)))
	_body2 = ps.body_create()
	ps.body_set_mode(_body2, PhysicsServer3D.BODY_MODE_STATIC)
	ps.body_add_shape(_body2, _shape)
	ps.body_set_space(_body2, space)
	_area = ps.area_create()
	ps.area_add_shape(_area, _shape)
	ps.area_set_space(_area, space)
	ps.area_set_monitorable(_area, true)
	physics_frame.connect(_tick.bind(space))


func _tick(space: RID) -> void:
	_t += 1
	var ps := PhysicsServer3D
	if _t == 3:
		ps.free_rid(space)
		_check(ps.body_get_space(_body) == RID(), "a rigid body is in no space once its space is freed")
		_check(ps.body_get_space(_body2) == RID(), "a static body too")
		_check(ps.area_get_space(_area) == RID(), "an area too")
	if _t == 5:
		# Into the main world's space, where it falls.
		var world := get_root().get_world_3d().space
		ps.body_set_space(_body, world)
		ps.area_set_space(_area, world)
		_check(ps.body_get_space(_body) == world, "the body joins another space")
	if _t == 40:
		var y: float = (ps.body_get_state(_body, PhysicsServer3D.BODY_STATE_TRANSFORM) as Transform3D).origin.y
		_check(y < 4.5, "and simulates there (y %.2f)" % y)
		ps.free_rid(_body)
		ps.free_rid(_body2)
		ps.free_rid(_area)
		ps.free_rid(_shape)
	if _t == 45:
		print("[space_free] ", "PASS" if _ok else "FAIL")
		quit(0 if _ok else 1)
