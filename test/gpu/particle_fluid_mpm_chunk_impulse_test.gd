extends SceneTree

# MPM fluid reaction impulses go to the debris chunks they were computed for.
# A push comes back a few frames after its step and was applied by the chunk's
# place in the emitter's list; recycling the oldest chunk moves every later one
# down the list, so a push meant for one chunk landed on the next. Chunks sit in
# a stirred pool, more rest on a platform away from the fluid, and new chunks
# spawned off to the side keep recycling the oldest (at 30 fps, so a push comes
# back steps after its own): the chunks on the platform must stay still.
# Needs a windowed run (headless has no compute RenderingDevice, so MPM skips).

const TANK := 2.0
const JUNK := Vector3(60, 3, 0)
const PLATFORM := Vector3(8, 0, 0)

var _fluid: PhysXParticleFluid3D
var _emitter: PhysXChunkEmitter3D
var _paddle: AnimatableBody3D
var _floor_y := 0.0
var _tick := 0
var _platform_bodies: Array[RID] = []
var _max_speed := 0.0


func _box(p_pos: Vector3, p_size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = p_size
	cs.shape = box
	b.add_child(cs)
	b.position = p_pos
	return b


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXParticleFluid3D") or not ClassDB.class_exists("PhysXChunkEmitter3D"):
		print("[mpm_chunk_impulse] PhysXParticleFluid3D not registered -> SKIP")
		quit(0)
		return
	var root := Node3D.new()
	get_root().add_child(root)
	_fluid = PhysXParticleFluid3D.new()
	_fluid.solver = PhysXParticleFluid3D.SOLVER_MPM
	_fluid.particle_count = 40000
	_fluid.particle_size = 0.05
	_fluid.mpm_domain_size = Vector3(3, 3, 3)
	_fluid.spawn_region_size = Vector3(1.8, 0.7, 1.8)
	_fluid.mpm_auto_colliders = true
	_fluid.position = Vector3(0, 3, 0)
	root.add_child(_fluid)
	_floor_y = _fluid.position.y - _fluid.mpm_domain_size.y * 0.5
	for side in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var size := Vector3(0.2, 3.0, TANK + 0.4) if side.x != 0.0 else Vector3(TANK + 0.4, 3.0, 0.2)
		root.add_child(_box(Vector3(0, _floor_y + 1.5, 0) + side * (TANK * 0.5 + 0.1), size))
	root.add_child(_box(Vector3(0, _floor_y - 0.1, 0), Vector3(TANK + 0.4, 0.2, TANK + 0.4)))
	root.add_child(_box(PLATFORM + Vector3(0, -0.1, 0), Vector3(4, 0.2, 4)))
	root.add_child(_box(JUNK + Vector3(0, -3.1, 0), Vector3(20, 0.2, 20)))

	_paddle = AnimatableBody3D.new()
	_paddle.sync_to_physics = false
	var pcs := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(0.15, 0.8, 1.2)
	pcs.shape = pbox
	_paddle.add_child(pcs)
	_paddle.position = Vector3(0, _floor_y + 0.4, -0.3)
	root.add_child(_paddle)

	_emitter = PhysXChunkEmitter3D.new()
	_emitter.emitting = false
	_emitter.impulse_min = 0.0
	_emitter.impulse_max = 0.0
	_emitter.spin_impulse = 0.0
	_emitter.spread_degrees = 0.0
	_emitter.chunk_size_min = 0.1
	_emitter.chunk_size_max = 0.16
	_emitter.lifetime = 30.0
	_emitter.chunk_count = 60
	_emitter.max_active = 240 + 8 + 8
	root.add_child(_emitter)

	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(4, 5, 7), Vector3(4, 0.5, 0))
	call_deferred("_wire_walls")


func _wire_walls() -> void:
	var paths: Array[NodePath] = []
	for n in get_root().get_child(0).get_children():
		if n is StaticBody3D and (n as StaticBody3D).position.x == 0.0:
			paths.append(n.get_path())
	paths.append(_emitter.get_path()) # its chunks couple with the fluid
	_fluid.mpm_colliders = paths


func _find_platform_chunks() -> void:
	var q := PhysicsShapeQueryParameters3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.8, 1.0, 3.8)
	q.shape = box
	q.transform = Transform3D(Basis(), PLATFORM + Vector3(0, 0.5, 0))
	for hit in get_root().get_world_3d().direct_space_state.intersect_shape(q, 64):
		if hit.collider == null:
			_platform_bodies.append(hit.rid)


func _physics_process(_d: float) -> bool:
	_tick += 1
	if _fluid == null:
		return false
	if _tick == 6 and _fluid.get_live_particle_count() == 0:
		print("[mpm_chunk_impulse] 0 live particles (no compute RenderingDevice) -> SKIP")
		quit(0)
		return true
	_paddle.position.x = 0.6 * sin(_tick / 60.0 * PI)
	match _tick:
		10, 12, 14, 16:
			_emitter.spawn_at(JUNK + Vector3((_tick - 10) * 2.0, 0, 0), Vector3.UP, 60)
		150:
			_emitter.spawn_at(Vector3(0.3, _floor_y + 0.9, 0.3), Vector3.UP, 8)
		152:
			_emitter.spawn_at(PLATFORM + Vector3(0, 0.6, 0), Vector3.UP, 8)
		300:
			_find_platform_chunks()
			Engine.max_fps = 30 # a push then comes back steps after its own
	# Keep recycling the oldest (junk) chunks: two new ones off to the side every step.
	if _tick >= 300 and _tick < 400:
		_emitter.spawn_at(JUNK + Vector3(-4, 0, 0), Vector3.UP, 2)
	if _tick > 302 and _tick < 430:
		for rid in _platform_bodies:
			var v: Vector3 = PhysicsServer3D.body_get_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY)
			_max_speed = maxf(_max_speed, v.length())
	if _tick == 430:
		Engine.max_fps = 0
		print("[mpm_chunk_impulse] %d chunks on the platform, fastest %.3f m/s" % [_platform_bodies.size(), _max_speed])
		var ok := _platform_bodies.size() >= 4 and _max_speed < 0.3
		print("[mpm_chunk_impulse] %s chunks away from the fluid stay still" % ("ok  " if ok else "FAIL"))
		quit(0 if ok else 1)
		return true
	return false
