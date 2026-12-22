extends SceneTree

# A skinned cloth hides its source mesh while it draws in its place, and shows it again when it goes -- only if it was
# the one that hid it: a source the user had hidden stays hidden.
#   1. a visible one-surface source: hidden while the cloth is there, shown again when the cloth is freed;
#   2. the same source hidden by the user, a new cloth built on it and freed: the source is still hidden.
# Needs a window (the cloth solver is a compute shader):
#   godot --path . --script res://test/gpu/skinned_cloth_hidden_source_test.gd

var _sk: Skeleton3D
var _mi: MeshInstance3D
var _cloth: Node3D
var _t := 0
var _ok := true


func _check(cond: bool, msg: String) -> void:
	print("[cloth_hidden_source] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _strip_mesh() -> ArrayMesh:
	const ROWS := 5
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	for r in ROWS:
		for c in 2:
			verts.append(Vector3(c * 0.2, 1.0 + float(r) / (ROWS - 1), 0))
			normals.append(Vector3(0, 0, 1))
			bones.append_array([0, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
	for r in ROWS - 1:
		var a := r * 2
		idx.append_array([a, a + 2, a + 1, a + 1, a + 2, a + 3])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _add_cloth() -> void:
	_cloth = ClassDB.instantiate("PhysXSkinnedCloth3D")
	_sk.add_child(_cloth)
	_cloth.set("mesh_instance_path", _cloth.get_path_to(_mi))


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXSkinnedCloth3D"):
		print("[cloth_hidden_source] SKIP: no PhysXSkinnedCloth3D")
		quit(0)
		return
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.look_at_from_position(Vector3(2, 1.5, 2), Vector3(0, 1.4, 0))
	_sk = Skeleton3D.new()
	_sk.add_bone("root")
	get_root().add_child(_sk)
	var skin := Skin.new()
	skin.add_bind(0, Transform3D())
	_mi = MeshInstance3D.new()
	_mi.name = "Strip"
	_mi.mesh = _strip_mesh()
	_mi.skin = skin
	_sk.add_child(_mi)
	_mi.skeleton = _mi.get_path_to(_sk)
	_add_cloth()
	physics_frame.connect(_tick)


func _tick() -> void:
	_t += 1
	if _t == 20:
		_check(_cloth.call("get_particle_count") > 0, "the cloth is built (%d particles)" % _cloth.call("get_particle_count"))
		_check(not _mi.visible, "a visible source is hidden while the cloth draws in its place")
		_cloth.queue_free()
	if _t == 25:
		_check(_mi.visible, "the cloth gone: the source is shown again")
		_mi.visible = false # the user hides it
		_add_cloth()
	if _t == 45:
		_check(_cloth.call("get_particle_count") > 0, "a cloth on the hidden source is built")
		_cloth.queue_free()
	if _t == 50:
		_check(not _mi.visible, "the cloth gone: the source the user hid stays hidden")
		print("[cloth_hidden_source] ", "PASS" if _ok else "FAIL")
		quit(0 if _ok else 1)
