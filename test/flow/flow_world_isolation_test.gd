extends SceneTree

# A PhysXFlow3D draws only into the world it is in. The main world has a smoking
# emitter in front of its camera; a SubViewport with its own World3D has a Flow
# too (so the gas effect runs there) but no emitter, and a camera in the same
# place. The SubViewport must show none of the main world's smoke.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/flow/flow_world_isolation_test.gd

const CAM_POS := Vector3(0, 1.5, 5)
const BG := Color(0.6, 0.7, 0.9)

var _main_flow: Node3D
var _sub: SubViewport
var _tick := 0


func _initialize() -> void:
	create_timer(30.0).timeout.connect(func() -> void:
		print("[flow_world] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlow3D"):
		print("[flow_world] SKIP: this build has no Flow support (flow_sdk=)")
		quit(0)
		return
	# Main world: smoke in front of the camera.
	var root := Node3D.new()
	get_root().add_child(root)
	_main_flow = ClassDB.instantiate("PhysXFlow3D")
	root.add_child(_main_flow)
	var e: Node3D = ClassDB.instantiate("PhysXFlowEmitter3D")
	e.radius = 0.5
	e.velocity = Vector3(0, 1, 0)
	e.temperature = 1.0
	e.smoke = 1.0
	root.add_child(e)
	e.flow = e.get_path_to(_main_flow) # two flows in the tree: say which one
	root.add_child(_camera(_plain_env()))
	root.add_child(_sun())

	# Second world: a Flow with nothing emitting, same camera.
	_sub = SubViewport.new()
	_sub.size = Vector2i(256, 256)
	_sub.own_world_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_sub)
	var sub_root := Node3D.new()
	_sub.add_child(sub_root)
	sub_root.add_child(ClassDB.instantiate("PhysXFlow3D"))
	sub_root.add_child(_camera(_plain_env()))
	sub_root.add_child(_sun())


func _sun() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	return sun


func _plain_env() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	return env


func _camera(p_env: Environment) -> Camera3D:
	var cam := Camera3D.new()
	cam.position = CAM_POS
	cam.environment = p_env
	cam.current = true
	cam.look_at_from_position(CAM_POS, Vector3(0, 1.0, 0))
	return cam


# Largest difference from the background over the middle of the image.
func _smoke_in(p_img: Image) -> float:
	var w := p_img.get_width()
	var h := p_img.get_height()
	var most := 0.0
	for y in range(h / 4, h * 3 / 4, 4):
		for x in range(w / 4, w * 3 / 4, 4):
			var c := p_img.get_pixel(x, y)
			most = maxf(most, absf(c.r - BG.r) + absf(c.g - BG.g) + absf(c.b - BG.b))
	return most


func _physics_process(_delta: float) -> bool:
	if _main_flow == null:
		return false
	_tick += 1
	if _tick == 150:
		var main_img := get_root().get_texture().get_image()
		var sub_img := _sub.get_texture().get_image()
		var in_main := _smoke_in(main_img)
		var in_sub := _smoke_in(sub_img)
		var ok_main := in_main > 0.1
		var ok_sub := in_sub < 0.02
		print("  [%s] main world shows its smoke            %.3f" % ["ok" if ok_main else "FAIL", in_main])
		print("  [%s] other world shows none of it          %.3f" % ["ok" if ok_sub else "FAIL", in_sub])
		var ok := ok_main and ok_sub
		print("[flow_world] ", "PASS" if ok else "FAIL")
		quit(0 if ok else 1)
	return false
