extends Node3D
# PhysXFlow3D.transparent_sorting: a fire and smoke column between a glass pane in front of it and one behind it, with a
# glass ball swinging through the gas, from in front of it to behind it. Tab cycles None / Gas Depth / Split, Space stops
# and starts the ball.
# None draws the gas over every transparent surface, so the front pane and the ball in front stop tinting it. Gas Depth
# sorts by where the gas turns mostly opaque: right for glass well in front of or behind the gas, a hard cut where glass
# is inside it. Split sorts by the glass itself, so the ball fades into the smoke; it needs the glass to write depth
# (depth_draw_mode Always). The script switches that with the mode, because in the other two modes a depth-writing
# glass would hide the gas behind it.

const MODES := ["None", "Gas Depth", "Split"]

@export var flow: PhysXFlow3D
@export var ball: Node3D
@export var help: Label
@export var glass: Array[BaseMaterial3D] = []
@export_range(0.0, 2.0, 0.01, "suffix:Hz") var swing_speed := 0.08
@export_range(0.5, 5.0, 0.1, "suffix:m") var swing_distance := 2.2

var _angle := 0.0
var _orbiting := true


func _ready() -> void:
	_apply_mode()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_TAB:
			flow.transparent_sorting = (flow.transparent_sorting + 1) % MODES.size()
			_apply_mode()
		KEY_SPACE:
			_orbiting = not _orbiting


func _process(delta: float) -> void:
	if _orbiting:
		_angle = fmod(_angle + swing_speed * TAU * delta, TAU)
	ball.position.z = cos(_angle) * swing_distance


func _apply_mode() -> void:
	var split := flow.transparent_sorting == PhysXFlow3D.TRANSPARENT_SORTING_SPLIT
	for m in glass:
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_ALWAYS if split else BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	help.text = "transparent_sorting: %s (Tab)\nSpace: stop / start the ball" % MODES[flow.transparent_sorting]
