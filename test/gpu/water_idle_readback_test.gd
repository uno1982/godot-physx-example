extends SceneTree

# PhysXWaterSurface3D reads its heights back every step only while something samples them. Two seas with the same waves,
# one sampled every tick and one left alone for 3 s: a lone sample of the second is then at most a few steps older, and
# once it's sampled it follows the first exactly. Needs a windowed run (the water simulates on the GPU).

var _busy: Node3D
var _idle: Node3D
var _t := 0
var _pass := true
var _history: Array[float] = []
var _worst := 0.0
const AT := Vector3(3, 0, -4)


func _initialize() -> void:
	Engine.max_fps = 60
	_busy = _sea()
	_idle = _sea()
	physics_frame.connect(_physics)


func _sea() -> Node3D:
	var w: Node3D = ClassDB.instantiate("PhysXWaterSurface3D")
	w.wind_speed = 12.0
	get_root().add_child(w)
	return w


func _physics() -> void:
	_t += 1
	_history.append(_busy.sample_height(AT))
	if _t == 300 or _t == 480:
		var lone: float = _idle.sample_height(AT)
		var late := -1
		for i in 20:
			if absf(_history[_history.size() - 1 - i] - lone) < 0.0005:
				late = i
				break
		print("[idle_readback]   after %d ticks: lone sample %.3f m, now %.3f m, %d ticks old" % [_t, lone, _history[-1], late])
		_pass = _pass and late >= 0 and late <= 12
	if _t > 600 and _t < 720:
		var h: float = _idle.sample_height(AT)
		if _t > 610:
			_worst = maxf(_worst, absf(h - _history[-1]))
	if _t == 720:
		var moved: float = _history.max() - _history.min()
		print("[idle_readback]   sampled every tick again: at most %.5f m apart (waves of %.2f m)" % [_worst, moved])
		_pass = _pass and _worst < 0.0005 and moved > 0.1
		print("[idle_readback] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
