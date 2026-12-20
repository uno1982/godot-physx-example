extends Node3D

# PXTGI (PXTGI3D, experimental) and glass that has a collision shape: a closed room lit by the sky alone, through a
# window and a door's glass panel. Glass lets the bounce light through, what is around it doesn't, so the light on the
# back wall depends on the window in the wall and on the door. The wall with its pane, and the door with its panel, are
# one mesh each, with collision made from that mesh.
#
#   1 2 3 4  window: open / a pane with its own body / wall and pane as one mesh / solid
#   T        the glass fades from clear to solid, and back
#   E        door open / shut
#   G        GI on / off
#   WASD, Space / Ctrl, Shift, hold right mouse: fly

const WINDOWS := ["open", "a pane with its own body", "wall and pane as one mesh", "solid"]
const PANE := Vector3(0.04, 1.2, 1.8)
const PANE_AT := Vector3(3.1, 1.6, 0.5)
const DOOR_PIVOT := Vector3(-0.445, 0, -4.3) # the hinge: the door's outer edge, flush with the wall outside

var _wall := _material(Color(0.8, 0.78, 0.74))
var _wood := _material(Color(0.45, 0.28, 0.16))
var _glass := _material(Color(0.85, 0.95, 1.0, 0.12))
var _window: Node3D
var _window_kind := 2
var _door: AnimatableBody3D
var _door_open := false
var _solid := false
var _fade: Tween

@onready var _gi: Node3D = $GI
@onready var _label: Label = $HUD/Label


static func _material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.05
	return m


func _ready() -> void:
	var concrete := _material(Color(0.5, 0.5, 0.48))
	_add_mesh_body([[concrete, [[Vector3(60, 0.2, 60), Vector3(0, -0.3, 0)]]]], StaticBody3D.new())
	# Floor, ceiling, and the two walls without openings.
	_add_mesh_body([[_wall, [
		[Vector3(6.6, 0.2, 8.6), Vector3(0, -0.1, 0)], [Vector3(6.6, 0.3, 8.6), Vector3(0, 3.15, 0)],
		[Vector3(0.3, 3.3, 8.6), Vector3(-3.15, 1.5, 0)], [Vector3(6.6, 3.3, 0.3), Vector3(0, 1.5, 4.15)],
		# The wall around the door.
		[Vector3(2.8, 3.3, 0.3), Vector3(-1.9, 1.5, -4.15)], [Vector3(2.8, 3.3, 0.3), Vector3(1.9, 1.5, -4.15)],
		[Vector3(1.0, 0.9, 0.3), Vector3(0, 2.7, -4.15)],
	]]], StaticBody3D.new())
	_door = AnimatableBody3D.new()
	_door.position = DOOR_PIVOT
	_add_mesh_body([[_wood, [
		[Vector3(0.13, 2.19, 0.05), Vector3(0.065, 1.1, 0.025)], [Vector3(0.13, 2.19, 0.05), Vector3(0.825, 1.1, 0.025)],
		[Vector3(0.63, 0.915, 0.05), Vector3(0.445, 0.4625, 0.025)], [Vector3(0.63, 0.13, 0.05), Vector3(0.445, 2.13, 0.025)],
		[Vector3(0.1, 0.02, 0.15), Vector3(0.8, 1.02, 0.025)], # the handle
	]], [_glass, [[Vector3(0.63, 1.145, 0.02), Vector3(0.445, 1.4925, 0.025)]]]], _door)
	# Its frame, with a stop all around that the door shuts against, so no light gets past its edges.
	_add_mesh_body([[_wood, [
		[Vector3(0.05, 2.25, 0.32), Vector3(-0.475, 1.125, -4.14)], [Vector3(0.05, 2.25, 0.32), Vector3(0.475, 1.125, -4.14)],
		[Vector3(0.9, 0.05, 0.32), Vector3(0, 2.225, -4.14)],
		[Vector3(0.03, 2.2, 0.04), Vector3(-0.435, 1.1, -4.23)], [Vector3(0.03, 2.2, 0.04), Vector3(0.435, 1.1, -4.23)],
		[Vector3(0.84, 0.03, 0.04), Vector3(0, 2.185, -4.23)], [Vector3(0.84, 0.015, 0.04), Vector3(0, 0.0075, -4.23)],
	]]], StaticBody3D.new())
	var ball := SphereMesh.new()
	ball.radius = 0.45
	ball.height = 0.9
	var sphere := SphereShape3D.new()
	sphere.radius = 0.45
	var body := StaticBody3D.new()
	body.position = Vector3(-1.2, 0.45, 1.2)
	var shape := CollisionShape3D.new()
	shape.shape = sphere
	var mesh := MeshInstance3D.new()
	mesh.mesh = ball
	mesh.material_override = _material(Color(0.8, 0.15, 0.1))
	body.add_child(shape)
	body.add_child(mesh)
	add_child(body)
	_set_window(_window_kind)


# A body drawn as one mesh, a surface for each [material, [[box size, its center], ...]], with collision made from it.
func _add_mesh_body(surfaces: Array, body: PhysicsBody3D, parent: Node = self) -> void:
	var mesh := ArrayMesh.new()
	for surface: Array in surfaces:
		var st := SurfaceTool.new()
		for part: Array in surface[1]:
			var box := BoxMesh.new()
			box.size = part[0]
			st.append_from(box, 0, Transform3D(Basis(), part[1]))
		st.set_material(surface[0])
		st.commit(mesh)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	var drawn := MeshInstance3D.new()
	drawn.mesh = mesh
	body.add_child(shape)
	body.add_child(drawn)
	parent.add_child(body)


func _set_window(kind: int) -> void:
	_window_kind = kind
	if _window != null:
		_window.free()
	_window = Node3D.new()
	add_child(_window)
	var around := [_wall, [
		[Vector3(0.3, 3.3, 3.9), Vector3(3.15, 1.5, -2.35)], [Vector3(0.3, 3.3, 2.9), Vector3(3.15, 1.5, 2.85)],
		[Vector3(0.3, 1.15, 1.8), Vector3(3.15, 0.425, 0.5)], [Vector3(0.3, 0.95, 1.8), Vector3(3.15, 2.675, 0.5)],
	]]
	if kind == 2:
		_add_mesh_body([around, [_glass, [[PANE, PANE_AT]]]], StaticBody3D.new(), _window)
		return
	_add_mesh_body([around], StaticBody3D.new(), _window)
	if kind != 0:
		_add_mesh_body([[_glass if kind == 1 else _wall, [[PANE, PANE_AT]]]], StaticBody3D.new(), _window)


func _toggle_glass() -> void:
	_solid = not _solid
	if _fade != null:
		_fade.kill()
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fade = create_tween()
	_fade.tween_property(_glass, "albedo_color:a", 1.0 if _solid else 0.12, 1.0)
	if _solid:
		_fade.tween_property(_glass, "transparency", BaseMaterial3D.TRANSPARENCY_DISABLED, 0.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.is_echo():
		return
	match event.physical_keycode:
		KEY_1, KEY_2, KEY_3, KEY_4:
			_set_window(event.physical_keycode - KEY_1)
		KEY_T:
			_toggle_glass()
		KEY_E:
			_door_open = not _door_open
		KEY_G:
			_gi.visible = not _gi.visible


func _physics_process(delta: float) -> void:
	_door.rotation.y = move_toward(_door.rotation.y, deg_to_rad(100.0) if _door_open else 0.0, 2.0 * delta)


func _process(_delta: float) -> void:
	_label.text = "1 2 3 4  window: %s\nT  glass: %s\nE  door: %s\nG  GI: %s\nWASD, Space / Ctrl, Shift, right mouse: fly\n%d fps" % [
		WINDOWS[_window_kind], "solid" if _solid else "clear", "open" if _door_open else "shut",
		"PXTGI" if _gi.visible else "off", Engine.get_frames_per_second(),
	]
