extends SceneTree

# A collision shape off its body's center moves with the body's scale: Godot places it at body_xform * shape_xform,
# so a body scaled 2x with a shape at (0, 1, 0) has it at 2 m, twice the size. Static bodies, areas and test_move.

var _frames := 0
var _fails := 0
var _floor_body: StaticBody3D
var _stretched: StaticBody3D
var _area: Area3D
var _mover: CharacterBody3D


func _initialize() -> void:
	print("[offset] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	var root := get_root()

	# 1. Scaled 2x, a unit box at (0, 1, 0): world center y = 2, top y = 3.
	_floor_body = StaticBody3D.new()
	_floor_body.transform = Transform3D(Basis().scaled(Vector3(2, 2, 2)), Vector3(0, 0, 0))
	_floor_body.add_child(_box_shape(Vector3(1, 1, 1), Vector3(0, 1, 0)))
	root.add_child(_floor_body)

	# 2. Scaled (3, 1, 1), a unit box at (1, 0, 0): world center x = 23, spanning 21.5..24.5.
	_stretched = StaticBody3D.new()
	_stretched.transform = Transform3D(Basis().scaled(Vector3(3, 1, 1)), Vector3(20, 0, 0))
	_stretched.add_child(_box_shape(Vector3(1, 1, 1), Vector3(1, 0, 0)))
	root.add_child(_stretched)

	# 3. Area scaled 2x, a sphere of radius 0.5 at (0, 2, 0): world center y = 4, radius 1.
	_area = Area3D.new()
	_area.transform = Transform3D(Basis().scaled(Vector3(2, 2, 2)), Vector3(40, 0, 0))
	var acs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.5
	acs.shape = sphere
	acs.position = Vector3(0, 2, 0)
	_area.add_child(acs)
	root.add_child(_area)

	# 4. Character scaled 2x, a unit box at (0, 1, 0): its bottom is 1 m above its origin. Floor top at y = -1, so
	#    a move straight down from y = 0 travels 2 m.
	var ground := StaticBody3D.new()
	ground.position = Vector3(60, -1.5, 0)
	ground.add_child(_box_shape(Vector3(10, 1, 10), Vector3.ZERO))
	root.add_child(ground)
	_mover = CharacterBody3D.new()
	_mover.transform = Transform3D(Basis().scaled(Vector3(2, 2, 2)), Vector3(60, 0, 0))
	_mover.add_child(_box_shape(Vector3(1, 1, 1), Vector3(0, 1, 0)))
	root.add_child(_mover)


func _box_shape(p_size: Vector3, p_pos: Vector3) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = p_size
	cs.shape = box
	cs.position = p_pos
	return cs


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 4:
		return false
	var space := _floor_body.get_world_3d().direct_space_state

	var hit := _ray(space, Vector3(0, 10, 0), Vector3(0, -10, 0))
	_check("scaled body top at y = 3", not hit.is_empty() and absf(hit.position.y - 3.0) < 0.05, hit.get("position"))

	hit = _ray(space, Vector3(24, 10, 0), Vector3(24, -10, 0))
	_check("stretched body reaches x = 24", not hit.is_empty() and absf(hit.position.y - 0.5) < 0.05, hit.get("position"))
	hit = _ray(space, Vector3(21, 10, 0), Vector3(21, -10, 0))
	_check("stretched body clear of x = 21", hit.is_empty(), hit.get("position"))

	var q := PhysicsPointQueryParameters3D.new()
	q.position = Vector3(40, 4.6, 0)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var found := false
	for r in space.intersect_point(q):
		if r.collider == _area:
			found = true
	_check("scaled area sphere at y = 4", found, null)

	var col := KinematicCollision3D.new()
	var moved := _mover.test_move(_mover.global_transform, Vector3(0, -5, 0), col, 0.001)
	var travel := col.get_travel().length() if moved else -1.0
	_check("scaled character falls 2 m", moved and absf(travel - 2.0) < 0.05, travel)

	print("[offset] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
	return true


func _ray(p_space: PhysicsDirectSpaceState3D, p_from: Vector3, p_to: Vector3) -> Dictionary:
	return p_space.intersect_ray(PhysicsRayQueryParameters3D.create(p_from, p_to))


func _check(p_name: String, p_ok: bool, p_value: Variant) -> void:
	print("[offset] %s %s (%s)" % ["ok  " if p_ok else "FAIL", p_name, str(p_value)])
	if not p_ok:
		_fails += 1
