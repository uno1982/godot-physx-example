extends SceneTree

# PhysXLensDirt3D, PhysXLensFlare3D and PhysXLightShafts3D draw only into the
# world they are in. For each, the main world and a SubViewport with its own
# World3D get the same scene (sky, a low sun ahead, a bright light quad, a box)
# and a node of the kind. The main world's node draws strongly and wins on
# priority; the other world's is set to draw nothing. Turning the main world's
# node off must change the main frame and leave the other world's alone.
# Needs a window (the effects are compositor effects):
#   godot --path . --script res://test/gpu/lens_effects_world_isolation_test.gd

const KINDS := ["dirt", "flare", "shafts"]
const SETTLE := 25

var _case := 0
var _t := 0
var _ok := true
var _main_root: Node3D
var _sub: SubViewport
var _main_node: Node3D
var _shot_main: Image
var _shot_sub: Image


func _initialize() -> void:
	for c in ["PhysXLensDirt3D", "PhysXLensFlare3D", "PhysXLightShafts3D"]:
		if not ClassDB.class_exists(c):
			print("[lens_world] SKIP: no %s" % c)
			quit(0)
			return
	create_timer(60.0).timeout.connect(func() -> void:
		print("[lens_world] FAIL: timed out")
		quit(1))
	_build(KINDS[0])
	process_frame.connect(_frame)


# One world's scene; returns its sun. p_main: the world whose node draws.
func _scene(p_parent: Node, p_main: bool) -> DirectionalLight3D:
	var cam := Camera3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	cam.environment = env
	cam.position = Vector3(0, 2, 0)
	cam.current = true
	p_parent.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-5, 180, 0) # low, ahead of the camera
	sun.light_energy = 2.0 if p_main else 1.0 # the main world's set wins on priority
	p_parent.add_child(sun)
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(6, 6, 1)
	box.mesh = bm
	box.position = Vector3(-3.6, 2 + 20 * tan(deg_to_rad(5)), -20)
	p_parent.add_child(box)
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { ALBEDO = vec3(8.0); }\n"
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var light_quad := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.4, 0.4)
	light_quad.mesh = q
	light_quad.material_override = mat
	light_quad.position = Vector3(1.5, 2.8, -5)
	p_parent.add_child(light_quad)
	return sun


# The node of p_kind, drawing (p_main) or set to draw nothing.
func _node(p_kind: String, p_main: bool) -> Node3D:
	match p_kind:
		"dirt":
			var img := Image.create(16, 16, false, Image.FORMAT_RGB8)
			img.fill(Color.WHITE)
			var n: Node3D = ClassDB.instantiate("PhysXLensDirt3D")
			n.set("dirt_texture", ImageTexture.create_from_image(img))
			n.set("intensity", 4.0)
			n.set("threshold", 0.0)
			n.set("tint", Color.WHITE if p_main else Color.BLACK)
			return n
		"flare":
			var s: Resource = ClassDB.instantiate("PhysXLensFlareSettings")
			s.set("ghost_colors", PackedColorArray([Color.WHITE]))
			s.set("ghost_scales", PackedFloat32Array([-1.0]))
			s.set("tint", Color.WHITE if p_main else Color.BLACK)
			var n: Node3D = ClassDB.instantiate("PhysXLensFlare3D")
			n.set("settings", s)
			return n
		_:
			var n: Node3D = ClassDB.instantiate("PhysXLightShafts3D")
			n.set("mode", 1) # bloom only
			n.set("shaft_bloom_scale", 4.0)
			n.set("shaft_bloom_threshold", 0.0)
			n.set("shaft_bloom_tint", Color.WHITE if p_main else Color.BLACK)
			return n


func _build(p_kind: String) -> void:
	_main_root = Node3D.new()
	get_root().add_child(_main_root)
	var main_sun := _scene(_main_root, true)
	_main_node = _node(p_kind, true)
	# Dirt and flare: the main world's off any light (always preferred), the other's on its sun.
	(main_sun if p_kind == "shafts" else _main_root).add_child(_main_node)

	_sub = SubViewport.new()
	_sub.size = Vector2i(256, 144)
	_sub.own_world_3d = true
	_sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	get_root().add_child(_sub)
	var sub_root := Node3D.new()
	_sub.add_child(sub_root)
	var sub_sun := _scene(sub_root, false)
	sub_sun.add_child(_node(p_kind, false))
	_t = 0


func _max_diff(a: Image, b: Image) -> float:
	var d := 0.0
	var step := maxi(a.get_width() / 128, 1)
	for y in range(0, a.get_height(), step):
		for x in range(0, a.get_width(), step):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			d = maxf(d, maxf(absf(ca.r - cb.r), maxf(absf(ca.g - cb.g), absf(ca.b - cb.b))))
	return d


func _frame() -> void:
	_t += 1
	if _t == SETTLE:
		_shot_main = get_root().get_texture().get_image()
		_shot_sub = _sub.get_texture().get_image()
		_main_node.visible = false
	elif _t == SETTLE * 2:
		var kind: String = KINDS[_case]
		var main_change := _max_diff(_shot_main, get_root().get_texture().get_image())
		var sub_change := _max_diff(_shot_sub, _sub.get_texture().get_image())
		var ok_main := main_change > 0.05
		var ok_sub := sub_change < 0.02
		print("[lens_world] %s %-6s main world's node draws in its world  %.3f" % ["ok  " if ok_main else "FAIL", kind, main_change])
		print("[lens_world] %s %-6s and not in the other world           %.3f" % ["ok  " if ok_sub else "FAIL", kind, sub_change])
		_ok = _ok and ok_main and ok_sub
		_main_root.free()
		_sub.free()
		_case += 1
		if _case < KINDS.size():
			_build(KINDS[_case])
		else:
			print("[lens_world] ", "PASS" if _ok else "FAIL")
			quit(0 if _ok else 1)
