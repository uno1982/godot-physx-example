extends SceneTree

# PXTGI3D averages steady light over many frames, and must still follow a light that changes. A closed 6 x 3 x 6 m room,
# the camera on its far wall, a lamp on the floor aimed at the ceiling: the wall is lit by bounce light alone.
#   1. steady: the wall's mean frame-to-frame spread is small;
#   2. the lamp off: the wall is down to a tenth of its light soon, then on: back to nine tenths soon;
#   3. the lamp switched every 30 frames: the wall's light follows, up and down;
#   4. light_update_speed 4 follows sooner than 1.
# With a fixed average of 20 frames (before light_update_speed): spread 0.67%, down in 109 frames, up in 105, a swing of
# 0.24; now 0.22%, 59, 82 and 0.39.
#   godot --path . --script res://test/gpu/pxtgi_light_change_test.gd

const STEADY_FROM := 400
const STEADY := 60
const WAIT := 400
const PERIOD := 30
const SWITCHES := 10

var _ok := true
var _lamp: SpotLight3D


func _check(cond: bool, msg: String) -> void:
	print("[light-change] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _initialize() -> void:
	_run.call_deferred()


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.position = at
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.material_override = StandardMaterial3D.new()
	mesh.material_override.albedo_color = color
	mesh.material_override.roughness = 1.0
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = size
	body.add_child(shape)
	root.add_child(body)


# The far wall, a grid of linear brightness.
func _wall() -> PackedFloat32Array:
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var out := PackedFloat32Array()
	for y in 20:
		for x in 30:
			var at := Vector2i(int(img.get_width() * (0.45 + 0.01 * x)), int(img.get_height() * (0.3 + 0.015 * y)))
			out.append(img.get_pixelv(at).srgb_to_linear().get_luminance())
	return out


func _mean(a: PackedFloat32Array) -> float:
	var sum := 0.0
	for v in a:
		sum += v
	return sum / a.size()


# Frames until the wall's light passes `level`, up or down.
func _frames_to(level: float, up: bool) -> int:
	var found := WAIT
	for i in WAIT:
		var now := _mean(await _wall())
		if found == WAIT and (now > level if up else now < level):
			found = i + 1
	return found


func _run() -> void:
	if not ClassDB.class_exists("PXTGI3D") or RenderingServer.get_rendering_device() == null or DisplayServer.get_name() == "headless":
		print("SKIP: PXTGI needs a windowed run")
		quit(0)
		return
	var white := Color(0.8, 0.78, 0.74)
	_box(Vector3(6.4, 0.2, 6.4), Vector3(0, -0.1, 0), white)
	_box(Vector3(6.4, 0.2, 6.4), Vector3(0, 3.1, 0), white)
	_box(Vector3(0.2, 3, 6.4), Vector3(-3.1, 1.5, 0), Color(0.7, 0.2, 0.15))
	_box(Vector3(0.2, 3, 6.4), Vector3(3.1, 1.5, 0), white)
	_box(Vector3(6.4, 3, 0.2), Vector3(0, 1.5, -3.1), white)
	_box(Vector3(6.4, 3, 0.2), Vector3(0, 1.5, 3.1), white)
	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(1, 0.3, 1.5)
	_lamp.rotation_degrees.x = 90
	_lamp.spot_angle = 35
	_lamp.light_energy = 12
	_lamp.shadow_enabled = true
	root.add_child(_lamp)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	root.add_child(env)
	var gi: Node3D = ClassDB.instantiate("PXTGI3D")
	root.add_child(gi)
	var cam := Camera3D.new()
	cam.position = Vector3(1.4, 1.5, 2.4)
	root.add_child(cam)
	cam.look_at(Vector3(-0.8, 1.3, -3))

	for i in STEADY_FROM:
		await process_frame
	var mean := PackedFloat32Array()
	var square := PackedFloat32Array()
	for i in STEADY:
		var w := await _wall()
		mean.resize(w.size())
		square.resize(w.size())
		for k in w.size():
			mean[k] += w[k] / STEADY
			square[k] += w[k] * w[k] / STEADY
	var on := _mean(mean)
	var spread := 0.0
	for k in mean.size():
		spread += sqrt(maxf(square[k] - mean[k] * mean[k], 0.0)) / mean.size()
	_check(on > 0.005, "the wall is lit by the bounce: %.4f" % on)
	_check(spread < 0.004 * on, "steady: it varies by %.2f%% from frame to frame (< 0.4%%)" % (100.0 * spread / on))

	_lamp.visible = false
	var down := await _frames_to(0.1 * on, false)
	_check(down < 95, "the lamp off: down to a tenth in %d frames (< 95)" % down)
	_lamp.visible = true
	var up := await _frames_to(0.9 * on, true)
	_check(up < 130, "the lamp on: up to nine tenths in %d frames (< 130)" % up)

	var low := 1e9
	var high := 0.0
	for i in SWITCHES * PERIOD:
		_lamp.visible = (i / PERIOD) % 2 == 1
		var now := _mean(await _wall())
		if i >= SWITCHES * PERIOD / 2:
			low = minf(low, now)
			high = maxf(high, now)
	_check(high - low > 0.27 * on, "switched every %d frames: the bounce swings from %.2f to %.2f of its full light (> 0.27 apart)" % [PERIOD, low / on, high / on])

	_lamp.visible = true
	gi.set("light_update_speed", 4.0)
	for i in WAIT:
		await process_frame
	_lamp.visible = false
	var fast := await _frames_to(0.1 * on, false)
	_check(fast < down, "light_update_speed 4: down to a tenth in %d frames (< %d, at 1)" % [fast, down])
	print("[light-change] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
