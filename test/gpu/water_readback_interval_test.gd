extends SceneTree

# PhysXWaterSurface3D.readback_interval and idle_readback_interval. Seas with the same waves and different intervals:
# - sampled every tick, the heights change every tick at 1 and every fourth tick at 4, and are the same waves;
# - with idle_readback_interval 0 a lone sample after a pause is from before it, and once sampled it catches up;
# - with it, a ripple still comes to rest.
# Needs a windowed run (the water simulates on the GPU).

const AT := Vector3(3, 0, -4)
const PAUSE_AT := 120
const LONE_AT := 420
const SPLASH_AT := 200 # well after the second of readbacks every water starts with

var _every: Node3D
var _fourth: Node3D
var _scenery: Node3D
var _resting: Node3D
var _t := 0
var _pass := true
var _history: Array[float] = []
var _changes := [0, 0]
var _last := [0.0, 0.0]
var _worst := 0.0
var _before := 0.0
var _caught_up := 0.0


func _initialize() -> void:
	Engine.max_fps = 60
	_every = _sea(1, 8)
	_fourth = _sea(4, 8)
	_scenery = _sea(1, 0)
	_resting = _sea(1, 0)
	_resting.ripple_rest_threshold = 0.001
	physics_frame.connect(_physics)


func _sea(p_interval: int, p_idle: int) -> Node3D:
	var w: Node3D = ClassDB.instantiate("PhysXWaterSurface3D")
	w.wind_speed = 12.0
	w.readback_interval = p_interval
	w.idle_readback_interval = p_idle
	get_root().add_child(w)
	return w


func _check(p_ok: bool, p_text: String) -> void:
	print("[readback_interval]   %s %s" % ["ok  " if p_ok else "FAIL", p_text])
	_pass = _pass and p_ok


func _physics() -> void:
	_t += 1
	var now := [_every.sample_height(AT), _fourth.sample_height(AT)]
	_history.append(now[0])
	if _t > 60 and _t <= 260:
		for i in 2:
			_changes[i] += int(now[i] != _last[i])
		# The same waves, up to an interval and a few ticks of readback delay older.
		var nearest := INF
		for i in 12:
			nearest = minf(nearest, absf(_history[-1 - i] - now[1]))
		_worst = maxf(_worst, nearest)
	_last = now
	if _t <= PAUSE_AT:
		_before = _scenery.sample_height(AT)
	if _t == SPLASH_AT:
		_resting.submit_impulse(Vector3(), 1.0, 0.02)
	if _t == SPLASH_AT + 3:
		_check(not _resting.is_ripple_resting(), "a splash wakes the ripple")
	if _t == LONE_AT:
		var lone: float = _scenery.sample_height(AT)
		# (Reading goes on for a second after the last sample.)
		var age := -1
		for i in _history.size():
			if absf(_history[_history.size() - 1 - i] - lone) < 0.00001:
				age = i
				break
		_check(age > 200, "no idle readback: the lone sample is %d ticks old" % age)
	if _t > LONE_AT and _t <= LONE_AT + 60:
		var h: float = _scenery.sample_height(AT)
		if _t > LONE_AT + 12:
			_caught_up = maxf(_caught_up, absf(h - now[0]))
	if _t == 600:
		_check(_changes[0] > 180, "interval 1: the height changed in %d of 200 ticks" % _changes[0])
		_check(_changes[1] >= 45 and _changes[1] <= 55, "interval 4: in %d of 200" % _changes[1])
		_check(_worst < 0.0005, "interval 4 is the same waves: %.5f m off" % _worst)
		_check(_caught_up < 0.0005, "sampled again, it catches up: %.5f m off" % _caught_up)
		_check(_resting.is_ripple_resting(), "the ripple rests with no idle readback")
		print("[readback_interval] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
