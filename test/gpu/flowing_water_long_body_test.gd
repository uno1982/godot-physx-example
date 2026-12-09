extends SceneTree

# A long floater (a capsule with a PhysXBuoyancy3D) disturbs a PhysXFlowingWater3D along its whole length: held still and
# turned 30 degrees on a calm lake, the water is pressed down near its ends, and not as far away beside it. (As a sphere in
# its middle it was the same all round.)
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_long_body_test.gd

const AT := Transform3D(Vector3(0.866, 0, -0.5), Vector3.UP, Vector3(0.5, 0, 0.866), Vector3.ZERO)

var _t := 0
var _water: Node3D
var _log: RigidBody3D


func _initialize() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		print("[long_body] FAIL: timed out")
		quit(1))
	_water = ClassDB.instantiate("PhysXFlowingWater3D")
	_water.grid_resolution = 64
	_water.water_level = 0.0
	_water.fill_on_start = true
	_water.position = Vector3(0, -2, 0)
	_water.wind_speed = 0.0
	get_root().add_child(_water)
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.position = Vector3(0, 10, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	cam.make_current()
	_log = RigidBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = CapsuleShape3D.new()
	cs.shape.radius = 0.3
	cs.shape.height = 2.6
	cs.rotation_degrees = Vector3(0, 0, 90) # along the body's X
	_log.add_child(cs)
	var buoyancy: Node = ClassDB.instantiate("PhysXBuoyancy3D")
	buoyancy.ripple_rest_strength = 0.6
	_log.add_child(buoyancy)
	_log.transform = AT
	get_root().add_child(_log)
	buoyancy.water_surface_path = buoyancy.get_path_to(_water)
	physics_frame.connect(_physics)


func _physics() -> void:
	_t += 1
	# Held, not frozen: a frozen body is ground to the water.
	_log.global_transform = AT
	_log.linear_velocity = Vector3.ZERO
	_log.angular_velocity = Vector3.ZERO
	if _t == 5 and not _water.is_simulating():
		print("[long_body] SKIP: no RenderingDevice (run with a window)")
		quit(0)
		return
	if _t != 180:
		return
	var mat: ShaderMaterial = null
	for c in _water.get_children(true):
		if c is MeshInstance3D:
			mat = (c as MeshInstance3D).material_override as ShaderMaterial
	var rid: RID = (mat.get_shader_parameter("ripple_tex") as Texture2DRD).texture_rd_rid
	var rd := RenderingServer.get_rendering_device()
	var n := rd.texture_get_format(rid).width
	var data := rd.texture_get_data(rid, 0).to_float32_array()
	var at := func(p_local: Vector3) -> float:
		var p := _log.global_transform * p_local
		var c := Vector2i((Vector2(p.x, p.z) - (mat.get_shader_parameter("ripple_origin") as Vector2)) / float(mat.get_shader_parameter("ripple_cell")))
		return data[(c.y * n + c.x) * 4]
	var ends: float = maxf(at.call(Vector3(0.9, 0, 0)), at.call(Vector3(-0.9, 0, 0)))
	var beside: float = minf(at.call(Vector3(0, 0, 0.9)), at.call(Vector3(0, 0, -0.9)))
	var ok := ends < -0.03 and beside > ends * 0.6
	print("[long_body] 0.9 m from the middle: %.3f m along the log, %.3f m beside it -> %s" % [ends, beside, "PASS" if ok else "FAIL"])
	quit(0 if ok else 1)
