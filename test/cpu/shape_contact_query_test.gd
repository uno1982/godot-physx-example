extends SceneTree

# Where shape queries say two shapes touch: collide_shape gives pairs of a point on the shape and one on the collider (and
# nothing else), get_rest_info a point on the collider and the way out, and a ShapeCast3D finds what its cast met. Every
# convex shape, 0.1 m into every kind of collider and cast at each. The expectations are Godot Physics' and Jolt's
# results; run on any engine:
#   godot --headless --path . --script res://test/cpu/shape_contact_query_test.gd

const FACE := 0.4 # the colliders' near face, z: the shapes' far side is at 0.5

var failures := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		print("[shape-contact] FAIL ", what)
		failures += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	print("[shape-contact] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine", "?"))
	var sphere := SphereShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.5
	capsule.height = 2.0
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.5
	cylinder.height = 1.0
	var box := BoxShape3D.new()
	var box_mesh := BoxMesh.new()
	var hull := box_mesh.create_convex_shape()
	var ground := HeightMapShape3D.new()
	ground.map_width = 5
	ground.map_depth = 5
	var shapes := {"sphere": sphere, "box": box, "capsule": capsule, "cylinder": cylinder, "hull": hull}
	var colliders := {"sphere": sphere, "box": box, "capsule": capsule, "hull": hull, "mesh": box_mesh.create_trimesh_shape(), "height map": ground, "plane": WorldBoundaryShape3D.new()}
	var bodies := {}
	var casts := []
	for c: String in colliders:
		var body := StaticBody3D.new()
		var node := CollisionShape3D.new()
		node.shape = colliders[c]
		body.add_child(node)
		body.position = Vector3(50 * bodies.size(), 0, 0.9)
		if c in ["height map", "plane"]:
			body.rotation.x = -PI / 2 # up is toward the shapes
			body.position.z = FACE
		body.collision_layer = 2 if c == "plane" else 1
		root.add_child(body)
		bodies[c] = body
		for k: String in shapes:
			var cast := ShapeCast3D.new()
			cast.shape = shapes[k]
			cast.collision_mask = body.collision_layer
			cast.target_position = Vector3(0, 0, 4)
			cast.position = Vector3(body.position.x, 0, -2)
			root.add_child(cast)
			casts.push_back([k, c, cast])
	for i in 5:
		await physics_frame
	var space := root.get_world_3d().direct_space_state
	for c: String in colliders:
		for k: String in shapes:
			var name := "%s on %s" % [k, c]
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = shapes[k]
			q.transform.origin = Vector3(bodies[c].position.x, 0, 0)
			q.collision_mask = bodies[c].collision_layer
			var points := space.collide_shape(q)
			_check(points.size() >= 2 and points.size() % 2 == 0, "%s: pairs of points (%d)" % [name, points.size()])
			var deepest := 0.0
			for i in points.size():
				var local: Vector3 = points[i] - q.transform.origin
				# A round side's contacts may be a little around its curve.
				_check(local.z > FACE - 0.03 and local.z < 0.53 and absf(local.x) < 0.8 and absf(local.y) < 1.1, "%s: point %d is where they touch: %s" % [name, i, local])
				if i % 2:
					deepest = maxf(deepest, (points[i - 1] - points[i]).length())
			_check(absf(deepest - 0.1) < 0.01, "%s: 0.1 m deep (%.3f)" % [name, deepest])
			var rest := space.get_rest_info(q)
			_check(not rest.is_empty() and absf(rest.point.z - FACE) < 0.01 and rest.normal.z < -0.95 and rest.rid == bodies[c].get_rid(), "%s: get_rest_info %s" % [name, rest])
	for entry: Array in casts:
		var cast: ShapeCast3D = entry[2]
		var name := "%s cast at %s" % [entry[0], entry[1]]
		# From 2 m back, 1.9 m to where they meet.
		_check(absf(cast.get_closest_collision_safe_fraction() * 4.0 - 1.9) < 0.02, "%s stops there (%.3f m)" % [name, cast.get_closest_collision_safe_fraction() * 4.0])
		_check(cast.is_colliding() and cast.get_collider(0) == bodies[entry[1]] and absf(cast.get_collision_point(0).z - FACE) < 0.01 and cast.get_collision_normal(0).z < -0.95, "%s finds it" % name)
	print("[shape-contact] %d pairs, %d failures" % [casts.size(), failures])
	print("[shape-contact] %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
