extends SceneTree

# PhysXCloth3D draws its cloth by rewriting the vertex data of one mesh surface each tick (no longer rebuilding the
# surface, which freed and allocated its GPU buffers every tick). Windowed: the drawn vertices are read back.
# - CPU and GPU solvers: the drawn mesh has one surface whose vertices are where the cloth's vertices are, after
#   the cloth has moved and again later.
# - The cloth keeps the same mesh (the node's base doesn't change).
# - A new grid size rebuilds it, and the drawn surface follows the new vertex count.

const TOLERANCE := 0.001

var _ok := true
var _cloths: Array = [] # [name, cloth, base at the first check, drawn vertices at the first check]


func _check(cond: bool, msg: String) -> void:
	print("[cloth_mesh_update] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _cloth(name: String, mode: int, x: float) -> void:
	var c: GeometryInstance3D = ClassDB.instantiate("PhysXCloth3D")
	c.set("simulation_mode", mode)
	c.set("grid_columns", 20)
	c.set("grid_rows", 14)
	c.set("pin_mode", 0) # unpinned: it keeps falling, so it moves between the checks
	c.position = Vector3(x, 3, 0)
	get_root().add_child(c)
	_cloths.append([name, c, RID(), PackedVector3Array()])


func _initialize() -> void:
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.position = Vector3(0, 2, 8)
	cam.current = true
	_cloth("CPU solver", 2, -2.0)
	_cloth("GPU solver", 0, 2.0)
	_run.call_deferred()


func _drawn(c: GeometryInstance3D) -> PackedVector3Array:
	var base: RID = c.get_base()
	if not base.is_valid() or RenderingServer.mesh_get_surface_count(base) != 1:
		return PackedVector3Array()
	var arrays := RenderingServer.mesh_surface_get_arrays(base, 0)
	var local: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var world := PackedVector3Array()
	world.resize(local.size())
	for i in local.size():
		world[i] = c.global_transform * local[i]
	return world


func _compare(entry: Array, when: String) -> PackedVector3Array:
	var c: GeometryInstance3D = entry[1]
	var drawn := _drawn(c)
	var live: PackedVector3Array = c.get_vertex_positions()
	var worst := INF
	if drawn.size() == live.size() and drawn.size() > 0:
		worst = 0.0
		for i in drawn.size():
			worst = maxf(worst, drawn[i].distance_to(live[i]))
	print("[cloth_mesh_update]      %s %s: %d drawn, %d live, worst %.6f m" % [entry[0], when, drawn.size(), live.size(), worst])
	_check(worst < TOLERANCE, "%s %s: the drawn mesh is where the cloth is" % [entry[0], when])
	return drawn


func _run() -> void:
	for i in 60:
		await physics_frame
	await process_frame
	for e in _cloths:
		e[2] = (e[1] as GeometryInstance3D).get_base()
		e[3] = _compare(e, "after 1 s")
	for i in 60:
		await physics_frame
	await process_frame
	var gpu_cloth: GeometryInstance3D = _cloths[1][1]
	print("[cloth_mesh_update]      GPU solver in use: %s" % gpu_cloth.is_gpu_accelerated())
	for e in _cloths:
		var later := _compare(e, "after 2 s")
		var moved := 0.0
		if later.size() == (e[3] as PackedVector3Array).size():
			for i in later.size():
				moved = maxf(moved, later[i].distance_to(e[3][i]))
		_check(moved > 0.01, "%s: the drawn mesh moved between the checks (%.3f m)" % [e[0], moved])
		_check((e[1] as GeometryInstance3D).get_base() == e[2], "%s: still the same mesh" % e[0])
	# A new size rebuilds the cloth: the drawn surface follows the new vertex count.
	for e in _cloths:
		(e[1] as GeometryInstance3D).set("grid_columns", 9)
	for i in 30:
		await physics_frame
	await process_frame
	for e in _cloths:
		_compare(e, "after a size change")
	print("[cloth_mesh_update] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
