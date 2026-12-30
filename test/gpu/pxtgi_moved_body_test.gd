extends SceneTree

# PXTGI3D follows a body moved by script: a glowing lamp hangs over the middle of a dark floor, and a plain box near it
# shadows the floor's left; moved to the mirror place (the body itself, its parent, or its shape inside it), the shadow
# must move to the right, and hidden, it must go. The lamp is the only light. Runs on any physics engine: without
# PhysX, PXTGI has no list of moved bodies and compares their transforms (run it once with the project's physics
# engine set to Jolt Physics).
# Plain bodies under the floor make PXTGI's slow check of every shape from its node (all in half a second) take its
# full time, so a shadow that follows within a few frames was seen moving. PhysX doesn't list a static body moved by
# script as awake either: there the slow check finds it, and it must still follow within FOLLOW.
# Windowed only (PXTGI needs a RenderingDevice).

const SETTLE := 240
const FOLLOW := 90 # frames for the shadow to follow (the slow check: half a second)
const SOON := 6 # without PhysX, a moved body is seen the next frame: the GI's own few frames to follow
const FILLERS := 300
const LEFT := Vector3(-1.6, 1.4, -1.2) # the box between the lamp and the floor's left
var failures := 0


func _check(ok: bool, what: String) -> void:
	print("[moved-body] %s %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		failures += 1


func _init() -> void:
	_run.call_deferred()


func _scene() -> Node3D:
	var s := Node3D.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy = 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	s.add_child(we)

	var floor_body := StaticBody3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(20, 0.2, 10)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.8, 0.8, 0.8)
	box.material = white
	var floor_mesh := MeshInstance3D.new()
	floor_mesh.mesh = box
	floor_body.add_child(floor_mesh)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = box.size
	floor_shape.shape = floor_box
	floor_body.add_child(floor_shape)
	s.add_child(floor_body)
	var filler := BoxShape3D.new()
	filler.size = Vector3(0.1, 0.1, 0.1)
	for k in FILLERS:
		var b := StaticBody3D.new()
		b.position = Vector3(-9.5 + (k % 20), -3.0, -4.5 + (k / 20) * 0.5)
		var c := CollisionShape3D.new()
		c.shape = filler
		b.add_child(c)
		s.add_child(b)

	# The lamp: a glowing box outside any body, over the middle, toward the back.
	var glow := StandardMaterial3D.new()
	glow.emission_enabled = true
	glow.emission = Color.WHITE
	glow.emission_energy_multiplier = 60.0
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(0.4, 0.4, 0.4)
	lamp_mesh.material = glow
	var lamp := MeshInstance3D.new()
	lamp.mesh = lamp_mesh
	lamp.position = Vector3(0, 2.5, -3)
	s.add_child(lamp)

	# The shadow caster: a plain box on a body, under a holder node, between the lamp and the floor's left.
	var holder := Node3D.new()
	holder.name = "Holder"
	s.add_child(holder)
	var caster := StaticBody3D.new()
	caster.name = "Caster"
	caster.position = LEFT
	holder.add_child(caster)
	var cube := BoxMesh.new()
	cube.size = Vector3(1.2, 1.2, 1.2)
	cube.material = white
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = cube
	caster.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var cs_box := BoxShape3D.new()
	cs_box.size = cube.size
	cs.shape = cs_box
	caster.add_child(cs)

	s.add_child(ClassDB.instantiate("PXTGI3D"))
	var cam := Camera3D.new()
	cam.name = "Cam"
	s.add_child(cam)
	cam.look_at_from_position(Vector3(0, 7, 9), Vector3.ZERO)
	return s


# The floor's light on the left and on the right.
func _sides(cam: Camera3D) -> Vector2:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var to_pixels := Vector2(img.get_size()) / root.get_visible_rect().size
	var out := Vector2()
	for side in 2:
		var p := Vector2i(cam.unproject_position(Vector3(-5.0 if side == 0 else 5.0, 0.1, 2.0)) * to_pixels)
		var sum := 0.0
		for dy in range(-4, 5):
			for dx in range(-4, 5):
				sum += img.get_pixelv(p + Vector2i(dx, dy)).srgb_to_linear().get_luminance()
		out[side] = sum / 81.0
	return out


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


# Frames until the shadow left the floor's left, and the light on both sides then.
func _case(kind: String) -> int:
	var s := _scene()
	root.add_child(s)
	var cam: Camera3D = s.get_node("Cam")
	cam.current = true
	await _wait(SETTLE)
	var before: Vector2 = await _sides(cam)
	var caster: Node3D = s.get_node("Holder/Caster")
	var right := Vector3(-LEFT.x, LEFT.y, LEFT.z)
	match kind:
		"body":
			caster.global_position = right
		"parent":
			(s.get_node("Holder") as Node3D).position.x += right.x - LEFT.x
		"shape":
			for part: String in ["Mesh", "Shape"]:
				(caster.get_node(part) as Node3D).position.x += right.x - LEFT.x
		"hidden":
			caster.visible = false
	var followed := -1
	var now := before
	for f in FOLLOW:
		now = await _sides(cam)
		if followed < 0 and now.x > 0.5 * before.y:
			followed = f + 1
	var shaded := before.y > 0.004 and before.x < 0.25 * before.y
	if kind == "hidden":
		_check(shaded and now.x > 0.75 * before.y, "hidden: the shadow goes, after %d frames (left/right %.4f/%.4f -> %.4f/%.4f)" % [followed, before.x, before.y, now.x, now.y])
	else:
		_check(shaded and now.x > 0.75 * before.y and now.y < 0.25 * before.y, "%s moved: the shadow follows, after %d frames (left/right %.4f/%.4f -> %.4f/%.4f)" % [kind, followed, before.x, before.y, now.x, now.y])
		if kind != "shape" and ProjectSettings.get_setting("physics/3d/physics_engine") != "PhysX":
			_check(followed > 0 and followed <= SOON, "%s moved: seen at once without PhysX (%d frames, at most %d)" % [kind, followed, SOON])
	s.queue_free()
	await process_frame
	return followed


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: PXTGI needs a windowed run")
		quit(0)
		return
	root.size = Vector2i(1280, 720)
	print("[moved-body] physics engine: %s" % ProjectSettings.get_setting("physics/3d/physics_engine"))
	for kind: String in ["body", "parent", "shape", "hidden"]:
		await _case(kind)
	print("[moved-body] %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
