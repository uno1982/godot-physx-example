extends SceneTree

# PhysXSkinnedCloth3D runtime grabs (issue #43): a strip pinned along its top, with only 5 cm of room elsewhere. A
# Marker3D grabs its bottom row while the game runs and carries it up and out; the held particles stay on it and the
# strip near them follows past its max distances. Released, the strip falls back onto its animated pose. Then a
# PhysXClothGrabber3D does the same from its grabbing property.
# Needs a window (the cloth solver is a compute shader):
#   godot --path . --script res://test/gpu/skinned_cloth_grab_test.gd

const ROWS := 9

var _cloth: Node3D
var _strip: MeshInstance3D
var _marker: Marker3D
var _ok := true


func _check(cond: bool, msg: String) -> void:
	print("[cloth_grab] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


# A two-bone skeleton with a 0.2 x 1 m strip skinned to bone 1, from y 1 to y 2; the top row pinned, the rest free
# within 5 cm of the animation.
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
			dist.append(0.0 if r == ROWS - 1 else 0.05)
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
	_marker = Marker3D.new()
	_marker.position = Vector3(0.1, 1.0, 0)
	get_root().add_child(_marker)
	_cloth = ClassDB.instantiate("PhysXSkinnedCloth3D")
	_cloth.set("max_distances", dist)
	sk.add_child(_cloth)
	_cloth.set("mesh_instance_path", _cloth.get_path_to(_strip))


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


# Farthest any free particle is from its place on the strip at rest, past its 5 cm of room.
func _past_room(p: PackedVector3Array) -> float:
	var worst := 0.0
	for i in p.size():
		var rest := Vector3((i % 2) * 0.2, 1.0 + float(i / 2) / (ROWS - 1), 0.0)
		worst = maxf(worst, p[i].distance_to(rest) - 0.05)
	return worst


func _carry(node: Node3D, by: Vector3) -> void:
	var start := node.global_position
	for f in 60:
		node.global_position = start + by * float(f + 1) / 60.0
		await process_frame
	await _frames(90)


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXSkinnedCloth3D"):
		print("[cloth_grab] SKIP: no PhysXSkinnedCloth3D")
		quit(0)
		return
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.look_at_from_position(Vector3(0.1, 1.3, 4), Vector3(0.1, 1.3, 0))
	_rig()
	await _frames(60)
	if not _cloth.has_method("grab"):
		_check(false, "PhysXSkinnedCloth3D has grab()")
		quit(1)
		return
	var p := _positions()
	if p.is_empty():
		_check(false, "positions readable")
		quit(1)
		return
	var count: int = _cloth.call("grab", _marker, 0.12)
	var held: PackedInt32Array = _cloth.call("get_grabbed_particles", _marker)
	_check(count == 2 and held.size() == 2, "the marker grabs the bottom row's 2 particles (grabbed %d)" % count)
	if held.size() != 2:
		quit(1)
		return
	var offsets := []
	for i in held:
		offsets.append(p[i] - _marker.global_position)
	var middle := 8 # row 4 of 9, the strip's middle
	var middle_start := p[middle]
	await _carry(_marker, Vector3(0.0, 0.5, 0.4))
	p = _positions()
	var worst := 0.0
	for k in held.size():
		worst = maxf(worst, p[held[k]].distance_to(_marker.global_position + offsets[k]))
	_check(worst < 0.01, "the held particles stay on the marker (off by %.4f m)" % worst)
	_check(p[middle].z > middle_start.z + 0.1, "the strip near them follows past its 5 cm (its middle moved %.3f m toward the marker)" % (p[middle].z - middle_start.z))
	var top_off := maxf(p[2 * ROWS - 2].distance_to(Vector3(0.0, 2.0, 0.0)), p[2 * ROWS - 1].distance_to(Vector3(0.2, 2.0, 0.0)))
	_check(top_off < 0.01, "the top row stays pinned to the animation (off by %.4f m)" % top_off)

	_cloth.call("release", _marker)
	_check((_cloth.call("get_grabbed_particles", _marker) as PackedInt32Array).is_empty(), "released: nothing held")
	await _frames(15)
	p = _positions()
	_check(_past_room(p) > 0.05, "let go, it eases back instead of snapping (%.3f m out after 1/4 s)" % _past_room(p))
	await _frames(180)
	p = _positions()
	var finite := true
	for v in p:
		finite = finite and v.is_finite()
	_check(finite and _past_room(p) < 0.01, "3 s later it's back within its room (%.4f m past it)" % _past_room(p))

	# The grabber node: switched on at the bottom edge, carried, switched off.
	var grabber: Node3D = ClassDB.instantiate("PhysXClothGrabber3D")
	grabber.set("radius", 0.12)
	get_root().add_child(grabber)
	grabber.global_position = Vector3(0.1, 1.0, 0)
	grabber.set("cloth", grabber.get_path_to(_cloth))
	p = _positions()
	var edge_offset := (p[0] + p[1]) * 0.5 - grabber.global_position
	grabber.set("grabbing", true)
	_check(int(grabber.call("get_held_vertex_count")) == 2, "PhysXClothGrabber3D takes hold of a skinned cloth (holds %d)" % int(grabber.call("get_held_vertex_count")))
	await _carry(grabber, Vector3(0.3, 0.3, 0.0))
	p = _positions()
	var bottom_off := ((p[0] + p[1]) * 0.5).distance_to(grabber.global_position + edge_offset)
	_check(bottom_off < 0.01, "it carries the bottom edge (%.4f m off)" % bottom_off)
	grabber.set("grabbing", false)
	_check(not bool(grabber.call("is_holding")), "switched off, it lets go")

	# A node jumped onto the cloth and grabbing in the same frame (physics interpolation on): it holds what's under where
	# it is now, not under where it's drawn (still partway from where it was).
	await _frames(120)
	var jumper := Marker3D.new()
	get_root().add_child(jumper)
	jumper.global_position = Vector3(3.0, 3.0, 3.0)
	await _frames(10)
	p = _positions()
	jumper.global_position = p[0]
	var jumped: int = _cloth.call("grab", jumper, 0.03)
	_check(jumped > 0, "a node jumped onto the cloth grabs it at once (holds %d)" % jumped)
	_cloth.call("release", jumper)

	# Pulled far past what the cloth allows (the bottom row hangs at most ~1.03 m from the pinned top), the grabber stops
	# at the limit and the held particles with it, instead of stretching the strip after it.
	await _frames(120)
	grabber.global_position = Vector3(0.1, 1.0, 0.0)
	grabber.set("grabbing", true)
	await _carry(grabber, Vector3(0.0, 0.0, 1.5))
	p = _positions()
	var reach := maxf(p[0].distance_to(Vector3(0.0, 2.0, 0.0)), p[1].distance_to(Vector3(0.2, 2.0, 0.0)))
	_check(grabber.global_position.z < 1.2, "the grabber stops at the cloth's limit (at z %.2f m of the 1.5 m it was moved)" % grabber.global_position.z)
	_check(reach < 1.06, "the held row isn't stretched past its tethers (%.3f m from the top, rest 1.0)" % reach)
	grabber.set("grabbing", false)
	print("[cloth_grab] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
