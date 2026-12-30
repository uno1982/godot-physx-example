extends SceneTree

# A body's callback that takes other bodies out of the world mid-notification: the bodies taken out send nothing
# more, and the rest still get their landing in the same step.

const N := 24
var _frames := 0
var _bodies: Array[RigidBody3D] = []
var _removed: Array[RigidBody3D] = []
var _done := false
var _stray := 0
var _landed := {}
var _first_frame := -1


func _initialize() -> void:
	print("[cb-remove] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	var floor_body := StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(200, 1, 200)
	fcs.shape = fb
	floor_body.add_child(fcs)
	floor_body.position = Vector3(0, -0.5, 0)
	get_root().add_child(floor_body)
	for i in N:
		var b := RigidBody3D.new()
		b.contact_monitor = true
		b.max_contacts_reported = 4
		var cs := CollisionShape3D.new()
		var s := SphereShape3D.new()
		s.radius = 0.5
		cs.shape = s
		b.add_child(cs)
		b.position = Vector3(i * 2.0, 0.52, 0)
		b.body_entered.connect(_on_entered.bind(b))
		get_root().add_child(b)
		_bodies.append(b)


func _on_entered(_other: Node, p_body: RigidBody3D) -> void:
	if not p_body.is_inside_tree():
		_stray += 1
		return
	_landed[p_body.get_instance_id()] = _frames
	if _done:
		return
	_done = true
	_first_frame = _frames
	# Keep every fourth body; take the rest out of the tree.
	for i in N:
		var b := _bodies[i]
		if b == p_body or i % 4 == 0:
			continue
		b.get_parent().remove_child(b)
		_removed.append(b)


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames < 30:
		return false
	var late := 0
	for i in N:
		if i % 4 != 0:
			continue
		var id := _bodies[i].get_instance_id()
		if not _landed.has(id) or _landed[id] != _first_frame:
			late += 1
	print("[cb-remove] first landing frame %d, kept bodies landing late %d, signals from removed bodies %d" % [_first_frame, late, _stray])
	for b in _removed:
		b.free()
	var ok := _first_frame > 0 and late == 0 and _stray == 0
	print("[cb-remove] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return true
