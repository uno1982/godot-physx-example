extends SceneTree

# MPM fluid reactions reach the bodies however many physics steps land in one
# drawn frame. Each step's reaction comes back from the GPU as its own readback;
# several land together when the physics steps faster than the frames are drawn,
# and each replaced the last, so only one step's push per frame was applied: at
# 20 fps with 60 physics steps a second, bodies got about a third of the fluid's
# push. A weightless ball is driven around a circle inside a pool at a steady
# speed; each step its slowdown (the fluid's drag) is read and its speed reset.
# The drag over 4 s with the frame rate unlimited and capped at 20 fps must match.
# Needs a windowed run (headless has no compute RenderingDevice, so MPM skips).

const TANK := 2.0
const SPEED := 1.2
const RADIUS := 0.45

var _fluid: PhysXParticleFluid3D
var _ball: RigidBody3D
var _floor_y := 0.0
var _tick := 0
var _angle := 0.0
var _driving := false
var _drag := 0.0
var _phase := ""
var _drags := {}


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXParticleFluid3D"):
		print("[mpm_slow_frames] PhysXParticleFluid3D not registered -> SKIP")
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

	_ball = RigidBody3D.new()
	var bcs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 0.15
	bcs.shape = sph
	_ball.add_child(bcs)
	_ball.mass = 1.0
	_ball.gravity_scale = 0.0
	_ball.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_ball.linear_damp = 0.0
	_ball.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	_ball.angular_damp = 0.0
	_ball.can_sleep = false
	_ball.position = Vector3(0, _floor_y + 8, 0)
	root.add_child(_ball)

	var cam := Camera3D.new()
	root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 4, 5), Vector3(0, _floor_y + 0.5, 0))
	call_deferred("_wire_walls")


func _wire_walls() -> void:
	var paths: Array[NodePath] = []
	for n in get_root().get_child(0).get_children():
		if n is StaticBody3D:
			paths.append(n.get_path())
	_fluid.mpm_colliders = paths


func _drive(p_delta: float) -> void:
	var dir := Vector3(-sin(_angle), 0, cos(_angle))
	if _driving and _phase != "":
		# What the fluid took off the speed set last step (no gravity, no damping: only the fluid acts on it).
		_drag += (SPEED - _ball.linear_velocity.dot(dir))
	_angle += SPEED / RADIUS * p_delta
	dir = Vector3(-sin(_angle), 0, cos(_angle))
	_ball.global_position = Vector3(RADIUS * cos(_angle), _floor_y + 0.25, RADIUS * sin(_angle))
	_ball.linear_velocity = dir * SPEED
	_ball.angular_velocity = Vector3.ZERO
	_driving = true


func _physics_process(p_delta: float) -> bool:
	_tick += 1
	if _tick == 10 and _fluid.get_live_particle_count() == 0:
		print("[mpm_slow_frames] 0 live particles (no compute RenderingDevice) -> SKIP")
		quit(0)
		return true
	if _tick < 240:
		return false # the pool settles
	_drive(p_delta)
	# Unlimited frames: drive 2 s, sum the drag over 4 s. Then 20 fps: drive 2 s, sum 4 s.
	if _tick == 360:
		_phase = "unlimited"
	elif _tick == 600:
		_drags[_phase] = _drag
		_drag = 0.0
		_phase = ""
		Engine.max_fps = 20
	elif _tick == 720:
		_phase = "20fps"
	elif _tick == 960:
		_drags[_phase] = _drag
		Engine.max_fps = 0
		var a: float = _drags["unlimited"]
		var b: float = _drags["20fps"]
		print("[mpm_slow_frames] speed the fluid took off the ball over 4 s: unlimited %.2f m/s, 20 fps %.2f m/s" % [a, b])
		var ok := a > 1.0 and b > a * 0.75 and b < a * 1.33
		print("[mpm_slow_frames] %s the fluid pushes as hard at 20 fps as unlimited" % ("ok  " if ok else "FAIL"))
		quit(0 if ok else 1)
		return true
	return false
