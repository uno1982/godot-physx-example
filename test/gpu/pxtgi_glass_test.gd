extends SceneTree

# PXTGI3D lets light through glass that has a collision shape. A closed room with one window, lit by the sky alone,
# seen by a camera facing away from the window. The window is, in turn:
#   open; clear glass; a clear pane in a thin solid frame (one mesh); a glass ShaderMaterial tagged with a
#   pxtgi_albedo of low alpha: as bright as open;
#   a solid pane; a see-through pane on a body that also has a solid mesh; an untagged ShaderMaterial: dark;
#   glass that turns solid while running, then clear again: follows;
#   a wall and its pane as one mesh with collision made from it (mostly solid): the pane alone lets the light in, also
#   after turning solid and clear again; the same mesh and shape with a solid pane behind it: dark.
# Windowed only (PXTGI needs a RenderingDevice).

const SETTLE := 150
const PANE := Vector3(0.04, 1.2, 1.5)
const WALL_PARTS := [
	[Vector3(0.3, 3.6, 2.85), Vector3(3.15, 1.5, -2.175)], [Vector3(0.3, 3.6, 2.85), Vector3(3.15, 1.5, 2.175)],
	[Vector3(0.3, 1.15, 1.5), Vector3(3.15, 0.425, 0)], [Vector3(0.3, 1.25, 1.5), Vector3(3.15, 2.825, 0)],
]

var failures := 0
var world: Node3D
var pane_material: StandardMaterial3D
var wall_mesh: ArrayMesh
var wall_shape: ConcavePolygonShape3D


func _check(ok: bool, what: String) -> void:
	print("[glass] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _init() -> void:
	_run.call_deferred()


func _material(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _box_mesh(size: Vector3, m: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = m
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


func _body(size: Vector3, pos: Vector3, mesh: MeshInstance3D) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.add_child(mesh)
	world.add_child(body)
	return body


func _wall(size: Vector3, pos: Vector3, m: Material) -> void:
	_body(size, pos, _box_mesh(size, m))


func _framed_mesh(glass: Material, frame: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	var rail := BoxMesh.new()
	rail.size = Vector3(0.04, 0.05, 1.5)
	var pane := BoxMesh.new()
	pane.size = PANE
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rail.get_mesh_arrays())
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pane.get_mesh_arrays())
	mesh.surface_set_material(0, frame)
	mesh.surface_set_material(1, glass)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi


# The window's wall and its pane, one mesh of two surfaces, with collision made from it.
func _wall_with_pane(wall: Material, pane: Material) -> StaticBody3D:
	if wall_mesh == null:
		wall_mesh = ArrayMesh.new()
		var solid := SurfaceTool.new()
		for part: Array in WALL_PARTS:
			var box := BoxMesh.new()
			box.size = part[0]
			solid.append_from(box, 0, Transform3D(Basis(), part[1]))
		solid.commit(wall_mesh)
		var glass := BoxMesh.new()
		glass.size = PANE
		var st := SurfaceTool.new()
		st.append_from(glass, 0, Transform3D(Basis(), Vector3(3.1, 1.6, 0)))
		st.commit(wall_mesh)
		wall_shape = wall_mesh.create_trimesh_shape()
	var mi := MeshInstance3D.new()
	mi.mesh = wall_mesh
	mi.set_surface_override_material(0, wall)
	mi.set_surface_override_material(1, pane)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = wall_shape
	body.add_child(shape)
	body.add_child(mi)
	world.add_child(body)
	return body


func _build(kind: String) -> void:
	world = Node3D.new()
	root.add_child(world)
	var wall := _material(Color(0.78, 0.78, 0.78))
	_wall(Vector3(6.6, 0.3, 6.6), Vector3(0, -0.15, 0), wall)
	_wall(Vector3(6.6, 0.3, 6.6), Vector3(0, 3.15, 0), wall)
	_wall(Vector3(6.6, 3.6, 0.3), Vector3(0, 1.5, -3.15), wall)
	_wall(Vector3(6.6, 3.6, 0.3), Vector3(0, 1.5, 3.15), wall)
	_wall(Vector3(0.3, 3.6, 6.6), Vector3(-3.15, 1.5, 0), wall)
	if not kind.begins_with("one mesh"):
		for part: Array in WALL_PARTS:
			_wall(part[0], part[1], wall)

	var at := Vector3(3.1, 1.6, 0)
	pane_material = _material(Color(1, 1, 1, 0.1))
	var shader := Shader.new()
	shader.code = "shader_type spatial;\nvoid fragment() { ALBEDO = vec3(1.0); ALPHA = 0.1; }"
	var shader_material := ShaderMaterial.new()
	shader_material.shader = shader
	match kind:
		"clear glass":
			_body(PANE, at, _box_mesh(PANE, pane_material))
		"framed glass":
			_body(PANE, at, _framed_mesh(pane_material, wall))
		"tagged shader glass":
			shader_material.set_meta("pxtgi_albedo", Color(1, 1, 1, 0.1))
			_body(PANE, at, _box_mesh(PANE, shader_material))
		"untagged shader glass":
			_body(PANE, at, _box_mesh(PANE, shader_material))
		"one mesh":
			_wall_with_pane(wall, pane_material)
		"one mesh, a solid one behind":
			_wall_with_pane(wall, pane_material)
			_wall_with_pane(wall, wall).position.x = 0.35
		"solid pane":
			_body(PANE, at, _box_mesh(PANE, wall))
		"glass and solid meshes":
			_body(PANE, at, _box_mesh(PANE, pane_material)).add_child(_box_mesh(PANE, wall))

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = ProceduralSkyMaterial.new()
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 8.0
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	world.add_child(ClassDB.instantiate("PXTGI3D"))
	var cam := Camera3D.new()
	cam.position = Vector3(2.5, 1.5, 0)
	cam.rotation_degrees = Vector3(0, 90, 0) # toward -x: the window is behind
	world.add_child(cam)
	cam.make_current()


func _light() -> float:
	for i in SETTLE:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var sum := 0.0
	var n := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			sum += img.get_pixel(x, y).srgb_to_linear().get_luminance()
			n += 1
	return sum / n


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: PXTGI needs a windowed run")
		quit(0)
		return
	root.size = Vector2i(640, 360)
	var light := {}
	for kind: String in ["open", "clear glass", "one mesh", "one mesh, a solid one behind", "framed glass", "tagged shader glass", "untagged shader glass", "solid pane", "glass and solid meshes"]:
		_build(kind)
		light[kind] = await _light()
		print("[glass] %-28s %.5f" % [kind, light[kind]])
		if kind in ["clear glass", "one mesh"]:
			pane_material.albedo_color.a = 1.0
			light[kind + ", turned solid"] = await _light()
			pane_material.albedo_color.a = 0.1
			light[kind + ", clear again"] = await _light()
		world.free()
	var open: float = light["open"]
	for kind: String in ["clear glass", "one mesh", "framed glass", "tagged shader glass", "clear glass, clear again", "one mesh, clear again"]:
		_check(absf(light[kind] / open - 1.0) < 0.15, "%s: as bright as open (%.2f)" % [kind, light[kind] / open])
	for kind: String in ["untagged shader glass", "solid pane", "glass and solid meshes", "one mesh, a solid one behind", "clear glass, turned solid", "one mesh, turned solid"]:
		_check(light[kind] < open * 0.5, "%s: blocks the light (%.2f of open)" % [kind, light[kind] / open])
	print("[glass] %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
