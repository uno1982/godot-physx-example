extends SceneTree

# A Screen Space PhysXParticleFluid3D draws only into the world it is in, with
# its own look. The main world and a SubViewport with its own World3D get the
# same scene and camera; the main world pours a green stream on the left, the
# other world a red one on the right. Each world must show its own stream, in
# its own color, and not the other's.
# MPM, so no CUDA needed; needs a window:
#   godot --path . --script res://test/gpu/fluid_screen_space_world_isolation_test.gd

const LEFT := Vector3(-0.6, 0.9, 0)
const RIGHT := Vector3(0.6, 0.9, 0)
const BG := Color(0.7, 0.75, 0.8)

var _t := 0
var _sub: SubViewport
var _main_cam: Camera3D
var _sub_cam: Camera3D


func _initialize() -> void:
	if not ClassDB.class_exists("PhysXParticleFluid3D"):
		print("[ss_world] SKIP: no PhysXParticleFluid3D")
		quit(0)
		return
	var main_root := Node3D.new()
	get_root().add_child(main_root)
	_main_cam = _world(main_root)
	_fluid(main_root, LEFT, Color(0.1, 0.8, 0.2, 0.9))
	_sub = SubViewport.new()
	_sub.size = Vector2i(640, 360)
	_sub.own_world_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_sub)
	var sub_root := Node3D.new()
	_sub.add_child(sub_root)
	_sub_cam = _world(sub_root)
	_fluid(sub_root, RIGHT, Color(0.9, 0.1, 0.1, 0.9))
	process_frame.connect(_frame)


func _world(p_parent: Node) -> Camera3D:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	p_parent.add_child(sun)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position = Vector3(0, -0.5, 0)
	p_parent.add_child(floor_body)
	var cam := Camera3D.new()
	cam.environment = env
	cam.current = true
	p_parent.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.1, 2.6), Vector3(0, 0.8, 0))
	return cam


func _fluid(p_parent: Node, p_at: Vector3, p_color: Color) -> void:
	var f: Node3D = ClassDB.instantiate("PhysXParticleFluid3D")
	f.set("solver", 2)
	f.set("render_mode", 2) # Screen Space
	f.set("particle_size", 0.03)
	f.set("particle_count", 20000)
	f.set("spawn_on_ready", false)
	f.set("emitting", true)
	f.set("emission_rate", 6000.0)
	f.set("emission_radius", 0.1)
	f.set("emission_velocity", Vector3(0, -2, 0))
	f.set("mpm_domain_size", Vector3(2, 4.4, 2))
	var m := StandardMaterial3D.new()
	m.albedo_color = p_color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	f.set("material_override", m)
	f.position = Vector3(p_at.x, 2.2, p_at.z)
	p_parent.add_child(f)


# The pixel in a 41 x 41 block around where p is that's furthest from the background.
func _most(p_img: Image, p_cam: Camera3D, p_view_size: Vector2, p: Vector3) -> Color:
	var at := Vector2i(p_cam.unproject_position(p) * Vector2(p_img.get_size()) / p_view_size)
	var best := BG
	var best_d := -1.0
	for y in range(-20, 21, 2):
		for x in range(-20, 21, 2):
			var q := at + Vector2i(x, y)
			if q.x < 0 or q.y < 0 or q.x >= p_img.get_width() or q.y >= p_img.get_height():
				continue
			var c := p_img.get_pixelv(q)
			var d := absf(c.r - BG.r) + absf(c.g - BG.g) + absf(c.b - BG.b)
			if d > best_d:
				best_d = d
				best = c
	return best


func _off_bg(c: Color) -> float:
	return absf(c.r - BG.r) + absf(c.g - BG.g) + absf(c.b - BG.b)


func _frame() -> void:
	_t += 1
	if _t != 90:
		return
	var main_img := get_root().get_texture().get_image()
	var sub_img := _sub.get_texture().get_image()
	var main_size := get_root().get_visible_rect().size
	var sub_size := Vector2(_sub.size)
	var main_own := _most(main_img, _main_cam, main_size, LEFT)
	var main_other := _most(main_img, _main_cam, main_size, RIGHT)
	var sub_own := _most(sub_img, _sub_cam, sub_size, RIGHT)
	var sub_other := _most(sub_img, _sub_cam, sub_size, LEFT)
	var checks := [
		[_off_bg(main_own) > 0.3, "main world shows its stream (%.2f off the background)" % _off_bg(main_own)],
		[main_own.g > main_own.r, "in its own green (r %.2f g %.2f)" % [main_own.r, main_own.g]],
		[_off_bg(main_other) < 0.1, "and not the other world's (%.2f)" % _off_bg(main_other)],
		[_off_bg(sub_own) > 0.3, "other world shows its stream (%.2f)" % _off_bg(sub_own)],
		[sub_own.r > sub_own.g, "in its own red (r %.2f g %.2f)" % [sub_own.r, sub_own.g]],
		[_off_bg(sub_other) < 0.1, "and not the main world's (%.2f)" % _off_bg(sub_other)],
	]
	var ok := true
	for c in checks:
		print("[ss_world] %s %s" % ["ok  " if c[0] else "FAIL", c[1]])
		ok = ok and c[0]
	print("[ss_world] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
