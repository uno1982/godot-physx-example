extends SceneTree

# A disabled CollisionShape3D is no obstacle to its CharacterBody3D's motion, as on Godot Physics and Jolt:
# move_and_slide and test_move ignore it. And a slide collision names the shape of the body that hit.

var _t := 0
var _ok := true
var _slider: CharacterBody3D
var _front: CharacterBody3D


func _check(cond: bool, msg: String) -> void:
	print("[char_disabled] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _shape(body: CollisionObject3D, shape: Shape3D, pos: Vector3, disabled := false) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = pos
	cs.disabled = disabled
	body.add_child(cs)
	return cs


func _capsule() -> CapsuleShape3D:
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	return cap


func _box(size: Vector3) -> BoxShape3D:
	var b := BoxShape3D.new()
	b.size = size
	return b


func _wall(pos: Vector3) -> void:
	var w := StaticBody3D.new()
	_shape(w, _box(Vector3(0.2, 3, 3)), Vector3())
	w.position = pos
	get_root().add_child(w)


func _initialize() -> void:
	print("[char_disabled] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine", "?"))
	var floor_body := StaticBody3D.new()
	_shape(floor_body, _box(Vector3(200, 1, 200)), Vector3())
	floor_body.position = Vector3(0, -0.5, 0)
	get_root().add_child(floor_body)

	# A capsule, and a disabled box a meter ahead of it, walking into a wall: the capsule must reach the wall.
	_slider = CharacterBody3D.new()
	_shape(_slider, _capsule(), Vector3())
	_shape(_slider, _box(Vector3(0.5, 0.5, 0.5)), Vector3(1.2, 0, 0), true)
	_slider.position = Vector3(0, 0.91, 0)
	get_root().add_child(_slider)
	_wall(Vector3(5, 1.5, 0))

	# Two enabled shapes: a capsule behind, a box ahead. The box hits the wall: the collision names the box.
	_front = CharacterBody3D.new()
	_shape(_front, _capsule(), Vector3())
	_shape(_front, _box(Vector3(0.5, 0.5, 0.5)), Vector3(1.2, 0, 0))
	_front.position = Vector3(0, 0.91, 10)
	get_root().add_child(_front)
	_wall(Vector3(5, 1.5, 10))

	# A disabled box overlapping a wall from the start.
	_wall(Vector3(2, 1.5, 20))
	physics_frame.connect(_tick)


func _tick() -> void:
	_t += 1
	if _t == 2:
		var c := CharacterBody3D.new()
		_shape(c, _capsule(), Vector3())
		_shape(c, _box(Vector3(1, 1, 1)), Vector3(1.5, 0, 0), true) # inside the wall at x = 2
		c.position = Vector3(0, 0.91, 20)
		get_root().add_child(c)
		_check(not c.test_move(c.global_transform, Vector3(0.3, 0, 0)), "test_move: a disabled shape inside a wall doesn't block")
		_check(c.test_move(c.global_transform, Vector3(1.8, 0, 0)), "test_move: the enabled capsule still hits it")
		c.queue_free()
	if _t >= 3 and _t <= 120:
		for c in [_slider, _front]:
			c.velocity = Vector3(4, c.velocity.y - 9.8 / 60.0, 0)
			c.move_and_slide()
	if _t == 60:
		var local := ""
		for i in _front.get_slide_collision_count():
			var col := _front.get_slide_collision(i)
			if col.get_normal().x < -0.5:
				local = (col.get_local_shape() as Node).name if col.get_local_shape() else "<null>"
		print("[char_disabled] front local shape: ", local)
		_check(local == _front.get_child(1).name, "the slide collision names the box that hit the wall (got %s)" % local)
	if _t == 121:
		# The capsule's front reaches the wall's face at x = 4.9 (center 4.5); the disabled box ahead would stop it at 3.45.
		var x := _slider.global_position.x
		print("[char_disabled] slider x = %.3f, front x = %.3f" % [x, _front.global_position.x])
		_check(x > 4.4 and x < 4.55, "move_and_slide: the capsule reaches the wall, the disabled box ahead isn't in the way")
		_check(_front.global_position.x < 3.5, "an enabled box ahead still stops its body (front x %.3f)" % _front.global_position.x)
		print("[char_disabled] ", "PASS" if _ok else "FAIL")
		quit(0 if _ok else 1)
