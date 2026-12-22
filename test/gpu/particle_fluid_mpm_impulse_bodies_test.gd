extends SceneTree

# MPM fluid reaction impulses go to the bodies they were computed for. The
# impulses come back from the GPU a few frames late, in the collider order of
# the step that made them, while the collider list is rebuilt (auto colliders
# re-sorted by distance) every frame: they used to be applied by index to the
# current list, so a body that just entered the domain took another body's push.
# A paddle (AnimatableBody3D) sweeps a tank of fluid and a ball drops into it;
# a weightless ball keeps entering the air at the domain center, where it is the
# nearest body (index 0 of the auto colliders), never touching the fluid. It must
# stay still; a ball dropped onto the pool must still be pushed up (the reaction
# still reaches the right body: dropped from rest, only the fluid can lift it).
# Needs a windowed run (headless has no compute RenderingDevice, so MPM skips).

const TANK := 2.0
const IN_POS := Vector3(0, 3.6, 0)
const OUT_POS := Vector3(0, 12, 0)

var _fluid: PhysXParticleFluid3D
var _walls: Array[StaticBody3D] = []
var _paddle: AnimatableBody3D
var _floater: RigidBody3D
var _probe: RigidBody3D
var _floor_y := 0.0
var _tick := 0
var _probe_in := false
var _max_probe_speed := 0.0
var _floater_rise := 0.0
var _exit_code := 1


func _ball(radius: float, mass: float) -> RigidBody3D:
	var b := RigidBody3D.new()
	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = radius
	cs.shape = sph
	b.add_child(cs)
	b.mass = mass
	b.can_sleep = false
	return b


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXParticleFluid3D"):
		print("[mpm_impulse_bodies] PhysXParticleFluid3D not registered -> SKIP")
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
		var wall := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.2, 3.0, TANK + 0.4) if side.x != 0.0 else Vector3(TANK + 0.4, 3.0, 0.2)
		cs.shape = box
		wall.add_child(cs)
		wall.position = Vector3(0, _floor_y + 1.5, 0) + side * (TANK * 0.5 + 0.1)
		root.add_child(wall)
		_walls.append(wall)

	_paddle = AnimatableBody3D.new()
	_paddle.sync_to_physics = false
	var pcs := CollisionShape3D.new()
	var pbox := BoxShape3D.new()
	pbox.size = Vector3(0.15, 0.8, 1.2)
	pcs.shape = pbox
	_paddle.add_child(pcs)
	_paddle.position = Vector3(0, _floor_y + 0.4, -0.3)
	root.add_child(_paddle)

	_floater = _ball(0.15, 2.0)
	_floater.freeze = true # set on the settled pool's surface at tick 150
	_floater.position = OUT_POS + Vector3(3, 0, 0)
	root.add_child(_floater)

	_probe = _ball(0.15, 1.0)
	_probe.gravity_scale = 0.0
	_probe.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_probe.linear_damp = 0.0
	_probe.position = OUT_POS
	root.add_child(_probe)
	call_deferred("_wire_walls")


func _wire_walls() -> void:
	var paths: Array[NodePath] = []
	for w in _walls:
		paths.append(w.get_path())
	_fluid.mpm_colliders = paths


func _move_probe(p_in: bool) -> void:
	_probe_in = p_in
	_probe.global_position = IN_POS if p_in else OUT_POS
	_probe.linear_velocity = Vector3.ZERO
	_probe.angular_velocity = Vector3.ZERO


func _physics_process(_d: float) -> bool:
	_tick += 1
	if _fluid == null:
		if _tick >= 4:
			quit(_exit_code)
		return false
	if _tick == 6 and _fluid.get_live_particle_count() == 0:
		print("[mpm_impulse_bodies] 0 live particles (no compute RenderingDevice) -> SKIP")
		quit(0)
		return true

	var t := _tick / 60.0
	_paddle.position.x = 0.6 * sin(t * PI)

	# The probe's speed, read before it is moved: what the fluid's impulses did to it while it sat in the air.
	if _probe_in and _tick > 2:
		_max_probe_speed = maxf(_max_probe_speed, _probe.linear_velocity.length())
	if _tick > 150:
		_floater_rise = maxf(_floater_rise, _floater.linear_velocity.y)
	if _tick == 150:
		_floater.global_position = Vector3(-0.7, _floor_y + 0.8, 0.7)
		_floater.freeze = false
	if _tick >= 200 and _tick < 440 and _tick % 20 == 0:
		_move_probe(not _probe_in)

	if _tick == 460:
		var still := _max_probe_speed < 0.05
		var pushed := _floater_rise > 0.5
		print("[mpm_impulse_bodies] probe max speed %.3f (in the air, nothing touching it)  floater max upward speed %.2f" % [_max_probe_speed, _floater_rise])
		var ok := still and pushed
		print("[mpm_impulse_bodies] %s" % ("PASS" if ok else "FAIL"))
		_exit_code = 0 if ok else 1
		_fluid.get_parent().free()
		_fluid = null
		_tick = 0
	return false
