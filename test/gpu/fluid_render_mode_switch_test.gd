extends SceneTree

# Switching an MPM fluid's render_mode while it runs. A switch doesn't rebuild an
# MPM fluid, and its isosurface mesh was only made or freed by a rebuild: leaving
# Isosurface left the last marched mesh on screen, frozen, over the new mode, and
# a fluid started in another mode showed no surface at all in Isosurface.
# Counted as objects drawn in a frame, for a fluid started in Particles and one
# started in Isosurface: Particles draws the same either way (no surface left
# over), Isosurface draws one object more (the surface mesh) either way, and
# Screen Space draws the same either way.
# Needs a window (the MPM solver runs on the GPU).

var _root: Node3D
var _fluid: PhysXParticleFluid3D
var _t := 0
var _ok := true
var _n := {}


func _check(cond: bool, msg: String) -> void:
	print("[render_mode_switch] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXParticleFluid3D"):
		print("[render_mode_switch] PhysXParticleFluid3D not registered -> SKIP")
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
	_add_fluid(PhysXParticleFluid3D.RENDER_MODE_PARTICLES)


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


func _drawn() -> int:
	return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)


func _process(_d: float) -> bool:
	_t += 1
	if _t == 6 and _fluid.get_live_particle_count() == 0:
		print("[render_mode_switch] 0 live particles (no compute RenderingDevice) -> SKIP")
		quit(0)
		return true
	match _t:
		# Started in Particles.
		60:
			_n["a_particles"] = _drawn()
			_fluid.render_mode = PhysXParticleFluid3D.RENDER_MODE_ISOSURFACE
		120:
			_n["a_isosurface"] = _drawn()
			_fluid.render_mode = PhysXParticleFluid3D.RENDER_MODE_SCREEN_SPACE
		180:
			_n["a_screen_space"] = _drawn()
			_fluid.queue_free()
		182:
			_add_fluid(PhysXParticleFluid3D.RENDER_MODE_ISOSURFACE)
		# Started in Isosurface, as demo/editor/fluid/fluid.tscn.
		240:
			_n["b_isosurface"] = _drawn()
			_fluid.render_mode = PhysXParticleFluid3D.RENDER_MODE_PARTICLES
		300:
			_n["b_particles"] = _drawn()
			_fluid.render_mode = PhysXParticleFluid3D.RENDER_MODE_SCREEN_SPACE
		360:
			_n["b_screen_space"] = _drawn()
		361:
			print("[render_mode_switch] objects drawn: %s" % _n)
			_check(_n["b_particles"] == _n["a_particles"], "Particles after Isosurface draws no frozen surface")
			_check(_n["b_screen_space"] == _n["a_screen_space"], "Screen Space after Isosurface draws no frozen surface")
			_check(_n["a_isosurface"] == _n["a_particles"] + 1, "Isosurface draws a surface mesh in a fluid started in Particles")
			_check(_n["b_isosurface"] == _n["a_isosurface"], "Isosurface draws the same however the fluid started")
			quit(0 if _ok else 1)
	return false
