extends SceneTree

# Visible Collision Shapes draws the contact points (space_set_debug_contacts() / space_get_contacts() /
# space_get_contact_count(), which scripts can't call: the viewport does, as on Jolt). Windowed.
# - With the collision hint on, a box resting on a floor shows contact markers (red-orange, Godot's default color) at its bottom corners.
# (On a build without them the viewport draws none.)

const MIN_PIXELS := 30

var _ok := true


func _check(cond: bool, msg: String) -> void:
	print("[debug_contacts] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	# Before the root viewport enters the tree: it asks the space for contacts then.
	debug_collisions_hint = true
	_run.call_deferred()


func _box(pos: Vector3, size: Vector3, dynamic: bool) -> void:
	var body: CollisionObject3D = RigidBody3D.new() if dynamic else StaticBody3D.new()
	if dynamic:
		(body as RigidBody3D).can_sleep = false # a sleeping body reports no contacts (on Jolt too)
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	cs.shape = b
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var m := BoxMesh.new()
	m.size = size
	mi.mesh = m
	body.add_child(mi)
	body.position = pos
	get_root().add_child(body)


func _contact_colored(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.r > 0.6 and c.g < 0.35 and c.b < 0.3:
				n += 1
	return n


func _run() -> void:
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.position = Vector3(0, 1.6, 2.6)
	cam.look_at(Vector3(0, 0.2, 0))
	cam.current = true
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	get_root().add_child(sun)
	_box(Vector3(0, -0.5, 0), Vector3(10, 1, 10), false)
	_box(Vector3(0, 0.5, 0), Vector3.ONE, true)

	for i in 90:
		await physics_frame
	for i in 3:
		await process_frame
	var with_hint := _contact_colored(get_root().get_texture().get_image())
	print("[debug_contacts]      contact-colored pixels: %d" % with_hint)
	_check(with_hint >= MIN_PIXELS, "a box on a floor shows contact markers")
	print("[debug_contacts] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
