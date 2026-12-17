extends SceneTree

# PXTGI3D in a room lit only by the sky through one window (user report, 0.2.0: an overcast interior was dark, blotchy
# and flickering). A closed 6 x 3 x 6 m box, its walls the collision shapes, a 1.5 x 1.2 m window in one wall, no lights,
# a fixed exposure; the camera looks at the far wall with the window behind it. Three phases:
#   1. a panel in the window (sealed): black;
#   2. the window open: the room takes the sky's light that comes in (the sealed room under 1% of it), steadily (the
#      mean frame-to-frame change of the view under 3% of its brightness);
#   3. the window shut again: nearly black within 10 s (under 5% of the open level).
# Hit fractions stored into half floats rounded down left a thousandth of the sky in the sealed room (7.5% of the open
# level).
# Where a texel's rays miss, Godot's ambient light (the sky's) takes their share. 0.2.0 kept that share to the range this
# frame's rays around the texel showed: in a room where a ray in a hundred gets out, most frames none around a texel
# did, and the sky's light was wiped (phase 2: 4.6x the sealed level, the view changing 8.7% a frame; now 13.5x and
# 1.2%). Without that, the half float histories stalled about 1% short of a full hit fraction, and the sky's share stayed
# once the window shut (phase 3: 10.6x; now 1.5x).
#   godot --path . --script res://test/gpu/pxtgi_window_room_test.gd

const SETTLE := 400
const NOISE_FRAMES := 40
const SHUT := 600
var _t := 0
var _phase := 0
var _phase_t := 0
var _ok := true
var _root: Node3D
var _mat: StandardMaterial3D
var _panel: Node3D
var _sealed := 0.0
var _open := 0.0
var _prev: PackedFloat32Array
var _step_sum := 0.0
var _mean_sum := 0.0
var _steps := 0


func _check(cond: bool, msg: String) -> void:
	print("[window-room] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _box(size: Vector3, pos: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = _mat
	mesh.mesh = bm
	body.add_child(shape)
	body.add_child(mesh)
	_root.add_child(body)
	return body


func _initialize() -> void:
	if not ClassDB.class_exists("PXTGI3D"):
		print("SKIP: no PXTGI3D in this build")
		quit(0)
		return
	_root = Node3D.new()
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.78, 0.78, 0.78)
	_mat.roughness = 0.9
	_box(Vector3(6.6, 0.3, 6.6), Vector3(0, -0.15, 0))
	_box(Vector3(6.6, 0.3, 6.6), Vector3(0, 3.15, 0))
	_box(Vector3(6.6, 3.6, 0.3), Vector3(0, 1.5, -3.15))
	_box(Vector3(6.6, 3.6, 0.3), Vector3(0, 1.5, 3.15))
	_box(Vector3(0.3, 3.6, 6.6), Vector3(-3.15, 1.5, 0))
	# The +X wall around the window (z -0.75..0.75, y 1..2.2).
	_box(Vector3(0.3, 3.6, 2.85), Vector3(3.15, 1.5, -2.175))
	_box(Vector3(0.3, 3.6, 2.85), Vector3(3.15, 1.5, 2.175))
	_box(Vector3(0.3, 1.15, 1.5), Vector3(3.15, 0.425, 0))
	_box(Vector3(0.3, 1.25, 1.5), Vector3(3.15, 2.825, 0))
	_panel = _box(Vector3(0.3, 1.3, 1.6), Vector3(3.15, 1.6, 0))
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 4.0
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	_root.add_child(world_env)
	_root.add_child(ClassDB.instantiate("PXTGI3D"))
	var cam := Camera3D.new()
	cam.position = Vector3(2.4, 1.5, 0)
	cam.rotation_degrees = Vector3(-15, 90, 0)
	_root.add_child(cam)
	root.add_child(_root)


# Linear brightness of the view's middle, sampled on a grid.
func _sample() -> PackedFloat32Array:
	var img := root.get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	var out := PackedFloat32Array()
	for y in range(int(h * 0.1), int(h * 0.9), 8):
		for x in range(int(w * 0.06), int(w * 0.94), 8):
			out.push_back(img.get_pixel(x, y).srgb_to_linear().get_luminance())
	return out


func _mean(v: PackedFloat32Array) -> float:
	var sum := 0.0
	for x in v:
		sum += x
	return sum / maxi(v.size(), 1)


func _process(_d: float) -> bool:
	_t += 1
	_phase_t += 1
	match _phase:
		0:
			if _phase_t == SETTLE:
				_sealed = _mean(_sample())
				print("[window-room] sealed %.5f" % _sealed)
				_panel.queue_free()
				_phase = 1
				_phase_t = 0
		1:
			if _phase_t > SETTLE and _phase_t <= SETTLE + NOISE_FRAMES:
				var now := _sample()
				_mean_sum += _mean(now)
				if not _prev.is_empty():
					var step := 0.0
					for i in now.size():
						step += abs(now[i] - _prev[i])
					_step_sum += step / now.size()
					_steps += 1
				_prev = now
			if _phase_t == SETTLE + NOISE_FRAMES:
				_open = _mean_sum / NOISE_FRAMES
				var change: float = (_step_sum / maxi(_steps, 1)) / maxf(_open, 1e-6)
				_check(_open > 0.004 and _sealed < 0.01 * _open, "open, the room takes the sky's light: %.5f (> 0.004), sealed it takes none: %.5f (< 1%% of it)" % [_open, _sealed])
				_check(change < 0.03, "open, steady: mean frame-to-frame change %.1f%% of its brightness (< 3%%)" % (100.0 * change))
				_panel = _box(Vector3(0.3, 1.3, 1.6), Vector3(3.15, 1.6, 0))
				_phase = 2
				_phase_t = 0
		2:
			if _phase_t == SHUT:
				var shut := _mean(_sample())
				_check(shut < 0.05 * _open, "shut again, nearly black after 10 s: %.5f (< 5%% of open)" % shut)
				quit(0 if _ok else 1)
	return false
