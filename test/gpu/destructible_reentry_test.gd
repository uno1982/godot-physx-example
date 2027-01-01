extends SceneTree

# A fractured PhysXDestructible3D taken out of the tree and added back must bring
# its debris back: the same pieces, colliding and drawn. It used to come back with
# nothing (exit freed every piece; enter only spawned the intact body).
# Windowed: counts drawn objects. Rendering info is only per-frame in a window.

var _w
var _cam: Camera3D
var _t := 0
var _pieces := 0
var _bodies := 0
var _drawn := 0
var _drawn_out := 0

func _initialize() -> void:
	if not ClassDB.class_exists("PhysXDestructible3D"):
		print("SKIP: PhysXDestructible3D not registered (build without blast_sdk=)")
		quit(0)
		return
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(400, 1, 400)
	cs.shape = b
	floor_body.add_child(cs)
	floor_body.position = Vector3(0, -0.5, 0)
	get_root().add_child(floor_body)
	_cam = Camera3D.new()
	var eye := Vector3(0, 3, 8)
	_cam.transform = Transform3D(Basis.looking_at(Vector3(0, 0.5, 0) - eye), eye)
	get_root().add_child(_cam)
	_w = ClassDB.instantiate("PhysXDestructible3D")
	var asset: Resource = load("res://demo/common/blast/MeshInstance3D3_blast.tres")
	_w.blast_asset = asset
	_w.auto_mass = false
	_w.mass = 1.317
	_w.dynamic = true
	# Chunk 0 is the whole mesh: rest its lowest point on the floor (starting inside it launches the body).
	var bottom := INF
	for p: Vector3 in asset.get_chunk_points()[0]:
		bottom = minf(bottom, p.y)
	_w.position = Vector3(0, 0.01 - bottom, 0)
	get_root().add_child(_w)

func _bodies_of_w() -> int:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(40, 20, 40)
	q.shape = box
	q.transform = Transform3D(Basis(), Vector3(0, 5, 0))
	var seen := {}
	var hits: Array = _cam.get_world_3d().direct_space_state.intersect_shape(q, 512)
	for r in hits:
		if r.collider == _w:
			seen[r.rid] = true
	return seen.size()

func _drawn_objects() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)

func _fail(msg: String) -> void:
	print("[reentry] FAIL: " + msg)
	quit(1)

func _physics_process(_delta: float) -> bool:
	_t += 1
	if _t == 60:
		_w.apply_radial_damage(_w.global_position, 4.0, 0.05, 2.6)
		if not _w.is_fractured():
			_fail("the hit did not fracture (test setup)")
	elif _t == 240:
		_pieces = _w.get_piece_count()
		_bodies = _bodies_of_w()
		_drawn = _drawn_objects()
		print("[reentry] fractured: pieces=%d bodies=%d drawn=%d" % [_pieces, _bodies, _drawn])
		if _pieces < 2 or _bodies < 2:
			_fail("too few pieces to test with (test setup)")
		get_root().remove_child(_w)
	elif _t == 260:
		_drawn_out = _drawn_objects()
		var out_bodies := _bodies_of_w()
		print("[reentry] out of the tree: bodies=%d drawn=%d" % [out_bodies, _drawn_out])
		if out_bodies != 0:
			_fail("debris still collides while the node is out of the tree")
		elif _drawn_out >= _drawn:
			_fail("debris still drawn while the node is out of the tree")
		get_root().add_child(_w)
	elif _t == 300:
		var pieces: int = _w.get_piece_count()
		var bodies := _bodies_of_w()
		var drawn := _drawn_objects()
		print("[reentry] back in the tree: pieces=%d bodies=%d drawn=%d" % [pieces, bodies, drawn])
		if pieces != _pieces:
			_fail("piece count %d after re-entry, was %d" % [pieces, _pieces])
		elif bodies != _bodies:
			_fail("%d colliding pieces after re-entry, was %d" % [bodies, _bodies])
		elif drawn != _drawn:
			_fail("%d objects drawn after re-entry, was %d" % [drawn, _drawn])
		else:
			# The debris that came back still breaks further.
			var spawned: int = _w.apply_radial_damage(_w.global_position, 6.0, 0.05, 6.0)
			print("[reentry] second hit: spawned=%d pieces=%d" % [spawned, _w.get_piece_count()])
			if spawned == 0 or _w.get_piece_count() <= pieces:
				_fail("a hit after re-entry broke nothing")
			else:
				print("[reentry] PASS -- the debris comes back, colliding, drawn and breakable")
				quit(0)
	return false
