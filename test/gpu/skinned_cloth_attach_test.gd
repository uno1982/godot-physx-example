extends SceneTree

# PhysXSkinnedCloth3D attachments (issue #43): a Marker3D on the bottom edge of a strip pinned along its top holds the
# bottom row; moved up and sideways, those particles stay on it (their offset to it kept) and the strip between hangs
# from both ends. get_attached_particles lists the held row.
# Needs a window (the cloth solver is a compute shader):
#   godot --path . --script res://test/gpu/skinned_cloth_attach_test.gd

const ROWS := 9

var _cloth: Node3D
var _strip: MeshInstance3D
var _marker: Marker3D
var _ok := true


func _check(cond: bool, msg: String) -> void:
	print("[cloth_attach] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


# A two-bone skeleton with a 0.2 x 1 m strip skinned to bone 1, from y 1 to y 2; the top row pinned, the rest free.
func _rig() -> void:
	var sk := Skeleton3D.new()
	sk.add_bone("root")
	sk.add_bone("tip")
	sk.set_bone_parent(1, 0)
	sk.set_bone_rest(1, Transform3D(Basis(), Vector3(0, 1, 0)))
	sk.reset_bone_poses()
	get_root().add_child(sk)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var idx := PackedInt32Array()
	var dist := PackedFloat32Array()
	for r in ROWS:
		for c in 2:
			verts.append(Vector3(c * 0.2, 1.0 + float(r) / (ROWS - 1), 0))
			normals.append(Vector3(0, 0, 1))
			bones.append_array([0, 0, 0, 0])
			weights.append_array([1.0, 0.0, 0.0, 0.0])
			dist.append(0.0 if r == ROWS - 1 else 2.0)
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
	mesh.surface_set_material(0, StandardMaterial3D.new())
	var skin := Skin.new()
	skin.add_bind(1, Transform3D(Basis(), Vector3(0, -1, 0)))
	_strip = MeshInstance3D.new()
	_strip.name = "Strip"
	_strip.mesh = mesh
	_strip.skin = skin
	sk.add_child(_strip)
	_strip.skeleton = _strip.get_path_to(sk)
	# On the bottom edge, between its two corners: holds the bottom row (0.1 m from each).
	_marker = Marker3D.new()
	_marker.position = Vector3(0.1, 1.0, 0)
	get_root().add_child(_marker)
	_cloth = ClassDB.instantiate("PhysXSkinnedCloth3D")
	_cloth.set("max_distances", dist)
	sk.add_child(_cloth)
	_cloth.set("mesh_instance_path", _cloth.get_path_to(_strip))
	_cloth.set("attachment_radius", 0.12)
	_cloth.set("attachments", [_cloth.get_path_to(_marker)])


# Particle positions in the world (the solver writes them in the strip mesh's space).
func _positions() -> PackedVector3Array:
	var out := PackedVector3Array()
	for n in _strip.get_parent().get_children(true):
		if n is MeshInstance3D and n != _strip:
			var mat: ShaderMaterial = (n as MeshInstance3D).get_surface_override_material(0)
			var tex: Texture2DRD = mat.get_shader_parameter("cloth_positions") if mat else null
			if tex == null:
				continue
			var f := RenderingServer.get_rendering_device().texture_get_data(tex.texture_rd_rid, 0).to_float32_array()
			for i in int(_cloth.call("get_particle_count")):
				out.append(_strip.global_transform * Vector3(f[i * 4], f[i * 4 + 1], f[i * 4 + 2]))
	return out


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXSkinnedCloth3D"):
		print("[cloth_attach] SKIP: no PhysXSkinnedCloth3D")
		quit(0)
		return
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.look_at_from_position(Vector3(0.1, 1.3, 4), Vector3(0.1, 1.3, 0))
	_rig()
	await _frames(60)
	if not _cloth.has_method("get_attached_particles"):
		_check(false, "PhysXSkinnedCloth3D has attachments")
		quit(1)
		return
	var held: PackedInt32Array = _cloth.call("get_attached_particles", 0)
	_check(held.size() == 2, "the marker holds the bottom row's 2 particles (holds %d)" % held.size())
	var p := _positions()
	if held.size() != 2 or p.is_empty():
		_check(false, "positions readable")
		quit(1)
		return
	# Where the held particles sit relative to the marker at the start: their offsets, kept as it moves.
	var offsets := []
	for i in held:
		offsets.append(p[i] - _marker.global_position)
	var middle := -1
	var best := 1e9
	for i in p.size():
		var d := absf(p[i].y - 1.5) + absf(p[i].x)
		if d < best:
			best = d
			middle = i
	var middle_start := p[middle]
	# Up and out of the strip's plane, over a second; then held there.
	var start := _marker.global_position
	for f in 60:
		_marker.global_position = start + Vector3(0.0, 0.5, 0.4) * float(f + 1) / 60.0
		await process_frame
	await _frames(90)
	p = _positions()
	var worst := 0.0
	for k in held.size():
		worst = maxf(worst, p[held[k]].distance_to(_marker.global_position + offsets[k]))
	_check(worst < 0.01, "the held particles stay on the marker (off by %.4f m)" % worst)
	_check(p[middle].z > middle_start.z + 0.05, "the strip between follows (its middle moved %.3f m toward the marker)" % (p[middle].z - middle_start.z))
	# The strip has no seams: particle i is vertex i, the top row the last two.
	var top_off := maxf(p[2 * ROWS - 2].distance_to(Vector3(0.0, 2.0, 0.0)), p[2 * ROWS - 1].distance_to(Vector3(0.2, 2.0, 0.0)))
	_check(top_off < 0.01, "the top row stays pinned to the animation (off by %.4f m)" % top_off)
	print("[cloth_attach] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
