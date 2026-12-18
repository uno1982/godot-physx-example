extends SceneTree

# Space queries with a SeparationRayShape3D (a 1 m ray along its +Z): cast_motion, intersect_shape, collide_shape,
# get_rest_info, and the nodes that use them (a SpringArm3D, as a third-person camera's, stops at a wall; a ShapeCast3D
# finds it). Against a box and the same box as a triangle mesh. The expectations are Godot Physics' results (Jolt's are
# the same, but its cast of a ray straight at a triangle mesh goes through); run on any engine:
#   godot --headless --path . --script res://test/cpu/separation_ray_query_test.gd

const WALL_Z := 5.0 # the walls' near face

var failures := 0
var space: PhysicsDirectSpaceState3D


func _check(ok: bool, what: String) -> void:
	print("[sepray-query] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _wall(shape: Shape3D, x: float) -> StaticBody3D:
	var body := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	body.add_child(c)
	body.position = Vector3(x, 0, WALL_Z + 0.5)
	root.add_child(body)
	return body


func _ray(length: float, slide := false) -> SeparationRayShape3D:
	var ray := SeparationRayShape3D.new()
	ray.length = length
	ray.slide_on_slope = slide
	return ray


func _query(shape: Shape3D, transform: Transform3D, motion := Vector3.ZERO) -> PhysicsShapeQueryParameters3D:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = transform
	q.motion = motion
	return q


func _cast(shape: Shape3D, from: Vector3, motion: Vector3) -> float:
	var r := space.cast_motion(_query(shape, Transform3D(Basis(), from), motion))
	return r[0] if r.size() == 2 else -1.0


func _run() -> void:
	print("[sepray-query] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine", "?"))
	var box := BoxShape3D.new()
	box.size = Vector3(4, 4, 1)
	var mesh := BoxMesh.new()
	mesh.size = box.size
	var walls := [_wall(box, 0), _wall(mesh.create_trimesh_shape(), 20)]
	var arms: Array[SpringArm3D] = []
	var casts: Array[ShapeCast3D] = []
	for k in 2:
		var arm := SpringArm3D.new()
		arm.shape = _ray(1.0)
		arm.spring_length = 8.0
		arm.position = Vector3(20 * k, 0, 0)
		root.add_child(arm)
		arms.push_back(arm)
		var cast := ShapeCast3D.new()
		cast.shape = _ray(1.0)
		cast.target_position = Vector3(8, 0, 0)
		cast.position = Vector3(20 * k - 6, 1, 4.5)
		root.add_child(cast)
		casts.push_back(cast)
	for i in 5:
		await physics_frame
	space = root.get_world_3d().direct_space_state

	var ray := _ray(1.0)
	for k in 2:
		var wall: StaticBody3D = walls[k]
		var at := Vector3(20 * k, 0, 0)
		var name := "mesh" if k else "box"
		# Moving: the tip (1 m ahead) meets the wall 4 m on; the ray's side meets the wall's side.
		_check(absf(_cast(ray, at, Vector3(0, 0, 8)) - 0.5) < 0.01, "%s: cast ahead stops at the wall" % name)
		_check(absf(_cast(ray, at + Vector3(-6, 0, 4.5), Vector3(8, 0, 0)) - 0.5) < 0.01, "%s: cast sideways stops at the wall" % name)
		_check(_cast(ray, at + Vector3(0, 3, 0), Vector3(0, 0, 8)) == 1.0, "%s: cast past the wall is free" % name)
		_check(_cast(ray, at + Vector3(0, 0, 4.4), Vector3(0, 0, -4)) == 1.0, "%s: cast away from a wall it touches is free" % name)
		# In place: 0.4 m into the wall, clear of it, starting inside it, through a scaled transform.
		var q := _query(ray, Transform3D(Basis(), at + Vector3(0, 0, 4.4)))
		var found := space.intersect_shape(q)
		_check(found.size() == 1 and found[0].collider == wall and found[0].shape == 0, "%s: intersect_shape finds the wall" % name)
		var points := space.collide_shape(q)
		_check(points.size() == 2 and points[0].is_equal_approx(at + Vector3(0, 0, 5.4)) and (points[1] as Vector3).distance_to(at + Vector3(0, 0, WALL_Z)) < 0.01, "%s: collide_shape gives the tip and the wall: %s" % [name, points])
		var rest := space.get_rest_info(q)
		_check(not rest.is_empty() and (rest.point as Vector3).distance_to(at + Vector3(0, 0, WALL_Z)) < 0.01 and (rest.normal as Vector3).distance_to(Vector3(0, 0, -1)) < 0.01 and rest.rid == wall.get_rid(), "%s: get_rest_info: %s" % [name, rest])
		q.transform.origin = at + Vector3(0, 0, 3.0)
		_check(space.intersect_shape(q).is_empty() and space.get_rest_info(q).is_empty(), "%s: clear of the wall, nothing" % name)
		q.transform.origin = at + Vector3(0, 0, 5.4)
		_check(space.intersect_shape(q).is_empty(), "%s: from inside the wall, nothing" % name)
		q.transform = Transform3D(Basis().scaled(Vector3(2, 2, 2)), at + Vector3(0, 0, 3.4))
		_check(space.intersect_shape(q).size() == 1, "%s: a ray scaled to 2 m reaches the wall" % name)
		q.exclude = [wall.get_rid()]
		_check(space.intersect_shape(q).is_empty() and space.get_rest_info(q).is_empty(), "%s: an excluded wall isn't found" % name)
		# Tilted 30 degrees: pushed back along the ray, or along the wall's normal with slide_on_slope.
		var tilted := Transform3D(Basis(Vector3.UP, deg_to_rad(30)), at + Vector3(0, 0, 4.4))
		rest = space.get_rest_info(_query(ray, tilted))
		_check(not rest.is_empty() and (rest.normal as Vector3).distance_to(-tilted.basis.z) < 0.01, "%s: tilted, the normal is along the ray" % name)
		rest = space.get_rest_info(_query(_ray(1.0, true), tilted))
		_check(not rest.is_empty() and (rest.normal as Vector3).distance_to(Vector3(0, 0, -1)) < 0.01, "%s: tilted with slide_on_slope, the normal is the wall's" % name)
		_check(absf(arms[k].get_hit_length() - 4.0) < 0.05, "%s: a spring arm stops at the wall (%.3f m)" % [name, arms[k].get_hit_length()])
		_check(casts[k].is_colliding() and casts[k].get_collider(0) == wall, "%s: a ShapeCast3D finds the wall" % name)
	print("[sepray-query] %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
