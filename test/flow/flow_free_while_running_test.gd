extends SceneTree

# Freeing a running PhysXFlow3D while its GPU readbacks are still in flight:
# the frame-completion and readback callbacks land a few frames later and must
# find their target alive -- no "Invalid Object id" errors, no crash. Three
# create / run / free rounds, each freed right after a frame was submitted.
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/flow/flow_free_while_running_test.gd

const ROUNDS := 3
const RUN_TICKS := 40
const AFTER_TICKS := 15


class ErrorCounter extends Logger:
	var count := 0
	var first := ""
	var _mutex := Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool, _error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		_mutex.lock()
		count += 1
		if first.is_empty():
			first = rationale if not rationale.is_empty() else code
		_mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


var _root: Node3D
var _flow: Node3D
var _tick := 0
var _round := 0
var _logger := ErrorCounter.new()
var _ran := false
var _done := false


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[flow_free] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlow3D"):
		print("[flow_free] SKIP: this build has no Flow support (flow_sdk=)")
		quit(0)
		return
	OS.add_logger(_logger)
	_root = Node3D.new()
	get_root().add_child(_root)
	_spawn()


func _spawn() -> void:
	_flow = ClassDB.instantiate("PhysXFlow3D")
	_flow.cpu_readback = true
	_root.add_child(_flow)
	var e: Node3D = ClassDB.instantiate("PhysXFlowEmitter3D")
	e.radius = 0.4
	e.velocity = Vector3(0, 1, 0)
	e.temperature = 1.0
	e.smoke = 1.0
	_flow.add_child(e)
	_tick = 0


func _physics_process(_delta: float) -> bool:
	if _root == null or _done:
		return false
	_tick += 1
	if _flow != null and _tick == RUN_TICKS:
		_ran = _ran or bool(_flow.get_stats().running)
		_flow.free()
		_flow = null
		_tick = 0
		_round += 1
	elif _flow == null and _tick == AFTER_TICKS:
		if _round < ROUNDS:
			_spawn()
		else:
			_finish()
	return false


func _finish() -> void:
	_done = true
	OS.remove_logger(_logger)
	var ok := _ran and _logger.count == 0
	print("  [%s] Flow ran before each free: %s" % ["ok" if _ran else "FAIL", _ran])
	print("  [%s] engine errors after freeing: %d %s" % ["ok" if _logger.count == 0 else "FAIL", _logger.count, _logger.first])
	print("[flow_free] ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
