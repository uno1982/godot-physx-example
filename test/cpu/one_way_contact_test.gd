extends SceneTree

# One-way contact response (#47), as in Godot Physics and Jolt: a body takes the push of a contact only when its
# collision mask includes the other body's layer. A sphere A (layer 1) moving at 4 m/s meets a sphere B (layer 2) at
# rest; each row sets which of the two masks scans the other. Also a kinematic A moving into a rigid B, and a rigid A
# moving into a static B. Headless.

const SPEED := 4.0

var failures := 0
var rows: Array[Dictionary] = []
var frame := 0


func _check(ok: bool, what: String) -> void:
	print("[one_way] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _body(kind: String, layer: int, mask: int, at: Vector3) -> PhysicsBody3D:
	var b: PhysicsBody3D
	if kind == "static":
		b = StaticBody3D.new()
	else:
		var r := RigidBody3D.new()
		r.gravity_scale = 0.0
		r.can_sleep = false
		r.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		r.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		if kind == "kinematic":
			r.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			r.freeze = true
		b = r
	b.position = at
	b.collision_layer = layer
	b.collision_mask = mask
	var s := CollisionShape3D.new()
	s.shape = SphereShape3D.new()
	b.add_child(s)
	root.add_child(b)
	return b


func _row(a_kind: String, b_kind: String, a_scans: bool, b_scans: bool) -> void:
	var y := 4.0 * rows.size()
	var a := _body(a_kind, 1, 2 if a_scans else 0, Vector3(-1.5, y, 0))
	var b := _body(b_kind, 2, 1 if b_scans else 0, Vector3(0, y, 0))
	rows.append({"a": a, "b": b, "a_kind": a_kind, "b_kind": b_kind, "a_scans": a_scans, "b_scans": b_scans})


func _initialize() -> void:
	for a_scans in [false, true]:
		for b_scans in [false, true]:
			_row("rigid", "rigid", a_scans, b_scans)
	_row("kinematic", "rigid", true, false)
	_row("kinematic", "rigid", false, true)
	_row("rigid", "static", true, false)
	_row("rigid", "static", false, true)


func _name(r: Dictionary) -> String:
	var scans := "both scan" if r.a_scans and r.b_scans else "only A scans" if r.a_scans else "only B scans" if r.b_scans else "neither scans"
	return "%s A into %s B, %s" % [r.a_kind, r.b_kind, scans]


func _physics_process(delta: float) -> bool:
	frame += 1
	for r in rows:
		if r.a_kind == "kinematic":
			r.a.position.x += SPEED * delta
		elif frame == 2:
			r.a.linear_velocity = Vector3(SPEED, 0, 0)
	if frame < 40:
		return false
	for r in rows:
		var va: float = r.a.linear_velocity.x
		var vb: float = 0.0 if r.b_kind == "static" else r.b.linear_velocity.x
		var what := "%s: A %.2f m/s, B %.2f m/s" % [_name(r), va, vb]
		if r.a_kind == "kinematic":
			# B is pushed along only when its mask scans A.
			_check(vb > 1.0 if r.b_scans else absf(vb) < 0.05, what)
		elif r.b_kind == "static":
			# A stops against B only when its mask scans B.
			_check(absf(va) < 0.5 if r.a_scans else absf(va - SPEED) < 0.05, what)
		elif r.a_scans and r.b_scans:
			_check(absf(va - SPEED * 0.5) < 0.5 and absf(vb - SPEED * 0.5) < 0.5, what)
		elif r.a_scans:
			_check(absf(va) < 0.5 and absf(vb) < 0.05, what)
		elif r.b_scans:
			_check(absf(va - SPEED) < 0.05 and vb > SPEED - 0.5, what)
		else:
			_check(absf(va - SPEED) < 0.05 and absf(vb) < 0.05, what)
	print("[one_way] %s" % ("PASS" if failures == 0 else "FAIL: %d" % failures))
	quit(0 if failures == 0 else 1)
	return true
