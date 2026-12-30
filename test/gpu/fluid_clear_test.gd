extends SceneTree

# clear() on a running MPM fluid takes its surface with it. Nothing redraws the
# surface once the fluid stops, so the last isosurface mesh (and the last Screen
# Space snapshot) stayed on screen, frozen, with no particles left. Isosurface:
# triangles drawn after clear() against before. Screen Space: sampled pixels that
# differ from the empty scene after clear().
# Needs a window (the MPM solver runs on the GPU).

var _root: Node3D
var _fluid: PhysXParticleFluid3D
var _t := 0
var _ok := true
var _n := {}
var _empty: Image


func _check(cond: bool, msg: String) -> void:
	print("[fluid_clear] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXParticleFluid3D"):
		print("[fluid_clear] PhysXParticleFluid3D not registered -> SKIP")
		quit(0)
		return
	_root = Node3D.new()
	get_root().add_child(_root)
	var cam := Camera3D.new()
	_root.add_child(cam)
	cam.look_at_from_position(Vector3(0, 2.5, 4), Vector3(0, 0.5, 0))
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	_root.add_child(sun)


func _add_fluid(p_mode: PhysXParticleFluid3D.RenderMode) -> void:
	_fluid = PhysXParticleFluid3D.new()
	_fluid.solver = PhysXParticleFluid3D.SOLVER_MPM
	_fluid.render_mode = p_mode
	_fluid.particle_count = 20000
	_fluid.particle_size = 0.05
	_fluid.mpm_domain_size = Vector3(2, 2, 2)
	_fluid.spawn_region_size = Vector3(1.2, 0.6, 1.2)
	_fluid.position = Vector3(0, 1, 0)
	_root.add_child(_fluid)


func _prims() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)


func _changed() -> int:
	var img := get_root().get_texture().get_image()
	var n := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var a := img.get_pixel(x, y)
			var b := _empty.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
				n += 1
	return n


func _process(_d: float) -> bool:
	_t += 1
	match _t:
		30:
			_empty = get_root().get_texture().get_image()
			_add_fluid(PhysXParticleFluid3D.RENDER_MODE_ISOSURFACE)
		36:
			if _fluid.get_live_particle_count() == 0:
				print("[fluid_clear] 0 live particles (no compute RenderingDevice) -> SKIP")
				quit(0)
				return true
		120:
			_n["iso_running"] = _prims()
			_fluid.clear()
		180:
			_n["iso_cleared"] = _prims()
			_n["iso_live"] = _fluid.get_live_particle_count()
			_fluid.spawn()
		240:
			_n["iso_respawned"] = _prims()
			_fluid.queue_free()
		242:
			_add_fluid(PhysXParticleFluid3D.RENDER_MODE_SCREEN_SPACE)
		330:
			_n["ss_running"] = _changed()
			_fluid.clear()
		390:
			_n["ss_cleared"] = _changed()
			_n["ss_live"] = _fluid.get_live_particle_count()
			_fluid.spawn()
		450:
			_n["ss_respawned"] = _changed()
			print("[fluid_clear] %s" % _n)
			_check(_n["iso_running"] > 1000, "Isosurface draws a surface while running")
			_check(_n["iso_live"] == 0 and _n["iso_cleared"] < 100, "Isosurface draws no surface after clear()")
			_check(_n["ss_running"] > 500, "Screen Space draws the fluid while running")
			_check(_n["ss_live"] == 0 and _n["ss_cleared"] < 50, "Screen Space draws nothing after clear()")
			_check(_n["iso_respawned"] > 1000, "Isosurface draws a surface again after spawn()")
			_check(_n["ss_respawned"] > 500, "Screen Space draws the fluid again after spawn()")
			quit(0 if _ok else 1)
	return false
