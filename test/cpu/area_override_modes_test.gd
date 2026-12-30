extends SceneTree

# Area gravity and damping combine as on Godot Physics and Jolt: from the highest priority down, COMBINE adds,
# REPLACE replaces and stops, COMBINE_REPLACE adds and stops, REPLACE_COMBINE replaces and goes on; the world's
# gravity is added when nothing stopped. A custom integrator's state reports the totals.

const PROBE := """
extends RigidBody3D
var gravity_seen := Vector3()
var linear_damp_seen := -1.0
func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	gravity_seen = state.total_gravity
	linear_damp_seen = state.total_linear_damp
"""

var _frames := 0
var _fails := 0
var _bodies := {}
var _start := {}
var _probe: RigidBody3D


func _initialize() -> void:
	print("[modes] engine = ", ProjectSettings.get_setting("physics/3d/physics_engine"))
	# Each case: [name, [[mode, gravity y, priority], ...], expected acceleration y]
	var g := -9.8
	var cases := [
		["combine_replace", [[Area3D.SPACE_OVERRIDE_COMBINE_REPLACE, -2.0, 0]], -2.0],
		["replace_combine", [[Area3D.SPACE_OVERRIDE_REPLACE_COMBINE, -2.0, 0]], -2.0 + g],
		["combine_over_replace", [[Area3D.SPACE_OVERRIDE_COMBINE, -1.0, 2], [Area3D.SPACE_OVERRIDE_REPLACE, -3.0, 1]], -3.0],
		["replace_over_combine", [[Area3D.SPACE_OVERRIDE_REPLACE, -1.0, 2], [Area3D.SPACE_OVERRIDE_COMBINE, -5.0, 1]], -1.0],
		["combine", [[Area3D.SPACE_OVERRIDE_COMBINE, -2.0, 0]], -2.0 + g],
	]
	for k in cases.size():
		var c: Array = cases[k]
		var x := k * 30.0
		for a in c[1]:
			var area := Area3D.new()
			area.position = Vector3(x, 0, 0)
			area.priority = a[2]
			area.gravity_space_override = a[0]
			area.gravity_direction = Vector3.DOWN
			area.gravity = -a[1]
			area.add_child(_shape(20.0))
			get_root().add_child(area)
		var b := RigidBody3D.new()
		b.position = Vector3(x, 0, 0)
		b.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		b.linear_damp = 0.0
		b.can_sleep = false
		b.add_child(_shape(0.3))
		get_root().add_child(b)
		_bodies[c[0]] = [b, c[2]]

	# A custom integrator inside a REPLACE area with gravity 2 and linear damp 3 (REPLACE).
	var area := Area3D.new()
	area.position = Vector3(200, 0, 0)
	area.gravity_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	area.gravity_direction = Vector3.DOWN
	area.gravity = 2.0
	area.linear_damp_space_override = Area3D.SPACE_OVERRIDE_REPLACE
	area.linear_damp = 3.0
	area.add_child(_shape(20.0))
	get_root().add_child(area)
	var script := GDScript.new()
	script.source_code = PROBE
	script.reload()
	_probe = RigidBody3D.new()
	_probe.set_script(script)
	_probe.custom_integrator = true
	_probe.can_sleep = false
	_probe.position = Vector3(200, 0, 0)
	_probe.add_child(_shape(0.3))
	get_root().add_child(_probe)


func _shape(p_radius: float) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var s := SphereShape3D.new()
	s.radius = p_radius
	cs.shape = s
	return cs


func _physics_process(_delta: float) -> bool:
	_frames += 1
	if _frames == 10:
		for n in _bodies:
			_start[n] = _bodies[n][0].linear_velocity.y
	if _frames < 40:
		return false
	var dt := 30.0 / Engine.physics_ticks_per_second
	for n in _bodies:
		var accel: float = (_bodies[n][0].linear_velocity.y - _start[n]) / dt
		var want: float = _bodies[n][1]
		_check("%s gravity %.2f, want %.2f" % [n, accel, want], absf(accel - want) < 0.15)
	_check("custom integrator total_gravity %s, want (0, -2, 0)" % _probe.gravity_seen, _probe.gravity_seen.is_equal_approx(Vector3(0, -2, 0)))
	_check("custom integrator total_linear_damp %.2f, want 3" % _probe.linear_damp_seen, absf(_probe.linear_damp_seen - 3.0) < 0.01)
	print("[modes] ", "PASS" if _fails == 0 else "FAIL (%d)" % _fails)
	quit(1 if _fails > 0 else 0)
	return true


func _check(p_what: String, p_ok: bool) -> void:
	print("[modes] %s %s" % ["ok  " if p_ok else "FAIL", p_what])
	if not p_ok:
		_fails += 1
