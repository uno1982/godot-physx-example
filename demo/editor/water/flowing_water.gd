extends Node3D

# PhysXFlowingWater3D: a river runs down a valley into a lake, and a creek carries the lake's overflow off past the
# grid's edge (edge_mode Open). The ground is a HeightMapShape3D the mouse digs into and raises: the water follows,
# a channel cut through the valley's side drains the river, a dam raised across it backs up a pond. Logs dropped
# into the river float down it (PhysXBuoyancy3D on the flowing water); the boat (demo/common/boat) sits on the lake.
#
#   left mouse     drag the ball, the crate or a log across the water (ripples and caustics follow); elsewhere, dig
#   middle mouse   raise ground
#   F              pour water at the cursor
#   L              drop a log into the river
#   1 / 2 / 3      river off / normal / flood
#   WASD/Space/Ctrl  fly   hold RMB  look   Tab  boat camera (W/S throttle, A/D steer)
#   R  reset   ESC  quit

const SIZE := 129 # heightmap vertices a side, 1 m apart
const BRUSH_RADIUS := 3.0
const BRUSH_RATE := 2.5 # m/s at the brush's center
# A spring toward the mouse, scaled by the body's mass, as in lake.gd. Only along the water: its height is left to the
# buoyancy, so a body dragged up or down the river follows the surface.
const DRAG_SPRING := 60.0
const DRAG_DAMPING := 12.0
const DRAG_REACH := 2.5 # m, the spring's longest stretch: sets the top speed (12.5 m/s)
const RIVER_RATES := [0.0, 6.0, 20.0] # m3/s

@onready var _camera: Camera3D = $Camera3D
@onready var _hud: Label = $HUD/Label
@onready var _water: PhysXFlowingWater3D = $Water
@onready var _shape_node: CollisionShape3D = $Ground/CollisionShape3D
@onready var _ground_mesh: MeshInstance3D = $Ground/MeshInstance3D
# The river's head, a PhysXWaterSource3D placed in the scene (under the water, so it feeds it).
@onready var _river_source: Node3D = $Water/RiverSource

var _fly: FlyCamera
var _heights := PackedFloat32Array()
var _shape := HeightMapShape3D.new()
var _image: Image
var _texture: ImageTexture
var _rate := 1
var _logs: Array[RigidBody3D] = []
var _water_bound := false
var _dragging: RigidBody3D


func _ready() -> void:
	_build_terrain()
	_shape_node.shape = _shape
	_water.terrain = _water.get_path_to(_shape_node)
	# Flown every frame in _process, not per physics tick.
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.look_at_from_position(Vector3(38, 28, 72), Vector3(0, 0, 4))
	_fly = FlyCamera.new(_camera)
	# Caustics on the ground under the water, lit by the scene's sun.
	_water.caustics_sun_direction = -$Sun.global_transform.basis.z
	_water.caustics_enabled = true
	_water.add_caustics_receiver(_ground_mesh.material_override)


# The valley: a river channel winding down from the far end, hills either side, an oval lake at the near end with
# shores all round, and a creek from its east shore down to the grid's edge. The creek's lip (0 m, the water's
# starting level) holds the lake; what the river brings in spills down the creek.
func _ground(p_x: float, p_z: float) -> float:
	var t := clampf((p_z + 64.0) / 84.0, 0.0, 1.0) # 0 at the head, 1 where the river reaches the lake
	# Past the lake the ground rises again, and the river's channel ends in it.
	var floor_h := lerpf(9.0, 0.8, t) + 2.0 * smoothstep(30.0, 60.0, p_z)
	var across := p_x - _river_x(p_z)
	var channel := 1.8 * (1.0 - smoothstep(26.0, 36.0, p_z))
	var h := floor_h + 0.006 * across * across - channel * exp(-across * across / 20.0)
	h += 0.6 * sin(p_x * 0.21 + p_z * 0.13) * sin(p_z * 0.17 - p_x * 0.07)
	# The lake: an oval basin 2.5 m deep, its shore rising to 1.5 m, in a wide, gentle bowl the hills fall into.
	var ox := (p_x - 2.0) / 32.0
	var oz := (p_z - 38.0) / 20.0
	var r := sqrt(ox * ox + oz * oz)
	var out := maxf(r - 1.1, 0.0)
	h = minf(h, -2.5 + 4.0 * smoothstep(0.45, 1.1, r) + 10.0 * out * out)
	# The creek: from the lake's east shore, winding east and falling 1.5 m to the edge.
	if p_x > 24.0:
		var off := p_z - (40.0 + 3.0 * sin(p_x * 0.12))
		h = minf(h, lerpf(0.0, -1.5, clampf((p_x - 34.0) / 30.0, 0.0, 1.0)) + 0.15 * off * off)
	return minf(h, 14.0)


func _river_x(p_z: float) -> float:
	return 9.0 * sin(p_z * 0.055)


func _build_terrain() -> void:
	_heights.resize(SIZE * SIZE)
	for z in SIZE:
		for x in SIZE:
			_heights[z * SIZE + x] = _ground(x - 64.0, z - 64.0)
	_shape.map_width = SIZE
	_shape.map_depth = SIZE
	_shape.map_data = _heights
	_image = Image.create_from_data(SIZE, SIZE, false, Image.FORMAT_RF, _heights.to_byte_array())
	_texture = ImageTexture.create_from_image(_image)
	(_ground_mesh.material_override as ShaderMaterial).set_shader_parameter("heights", _texture)


func _height_at(p_x: float, p_z: float) -> float:
	var fx := clampf(p_x + 64.0, 0.0, SIZE - 1.001)
	var fz := clampf(p_z + 64.0, 0.0, SIZE - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var ax := fx - ix
	var az := fz - iz
	var a := lerpf(_heights[iz * SIZE + ix], _heights[iz * SIZE + ix + 1], ax)
	var b := lerpf(_heights[(iz + 1) * SIZE + ix], _heights[(iz + 1) * SIZE + ix + 1], ax)
	return lerpf(a, b, az)


# Where the mouse ray meets the ground (marched over the heights), or null.
func _cursor() -> Variant:
	var mouse := get_viewport().get_mouse_position()
	var from := _camera.project_ray_origin(mouse)
	var dir := _camera.project_ray_normal(mouse)
	var t := 0.0
	while t < 300.0:
		var p := from + dir * t
		if absf(p.x) < 64.0 and absf(p.z) < 64.0 and p.y < _height_at(p.x, p.z):
			return p
		t += 0.25
	return null


func _brush(p_at: Vector3, p_amount: float) -> void:
	var r := int(ceil(BRUSH_RADIUS))
	var cx := int(round(p_at.x + 64.0))
	var cz := int(round(p_at.z + 64.0))
	for z in range(maxi(cz - r, 0), mini(cz + r, SIZE - 1) + 1):
		for x in range(maxi(cx - r, 0), mini(cx + r, SIZE - 1) + 1):
			var d := Vector2(x - 64.0 - p_at.x, z - 64.0 - p_at.z).length() / BRUSH_RADIUS
			if d < 1.0:
				var i := z * SIZE + x
				_heights[i] = clampf(_heights[i] + p_amount * (1.0 - d * d), -6.0, 16.0)
	_shape.map_data = _heights # the water re-reads the ground on the shape's changed signal
	_image.set_data(SIZE, SIZE, false, Image.FORMAT_RF, _heights.to_byte_array())
	_texture.update(_image)


func _drop_log() -> void:
	var body := RigidBody3D.new()
	body.mass = 120.0
	body.physics_material_override = PhysicsMaterial.new()
	body.physics_material_override.friction = 0.15 # wet wood: it slides off the banks and over the shallows
	var cs := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.3
	shape.height = 2.6
	cs.shape = shape
	cs.rotation_degrees = Vector3(0, 0, 90)
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.3
	mesh.height = 2.6
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.42, 0.27, 0.15)
	mat.roughness = 0.9
	mesh.material = mat
	mi.mesh = mesh
	mi.rotation_degrees = Vector3(0, 0, 90)
	body.add_child(mi)
	var buoy := PhysXBuoyancy3D.new()
	buoy.disturb_water = true # ripples on the river, carried along with it
	# Points all round the log, at three places along it: the default ones are on its underside, and a log rolls. The
	# hull area lets it sink about 14 cm, what wood this light does: the river is barely deeper than the log is round.
	var points := PackedVector3Array()
	for along: float in [-1.0, 0.0, 1.0]:
		for side: Vector3 in [Vector3.UP, Vector3.DOWN, Vector3.FORWARD, Vector3.BACK]:
			points.append(Vector3(along, 0.0, 0.0) + side * shape.radius)
	buoy.sample_points = points
	buoy.hull_area = 3.5
	# Drag through the water (N per m/s per m2): the default suits boats that drive; a log has nothing but the
	# current, and takes it up in under a second with this. It also stops it bobbing.
	buoy.linear_drag = 1500.0
	body.add_child(buoy)
	var z := -40.0 + randf_range(-4.0, 4.0)
	var x := _river_x(z)
	body.position = Vector3(x, _height_at(x, z) + 1.5, z)
	body.rotation.y = randf() * TAU
	add_child(body)
	buoy.water_surface_path = buoy.get_path_to(_water)
	_logs.append(body)
	if _logs.size() > 24:
		_logs.pop_front().queue_free()


func _start_drag(p_screen: Vector2) -> void:
	var from := _camera.project_ray_origin(p_screen)
	var query := PhysicsRayQueryParameters3D.create(from, from + _camera.project_ray_normal(p_screen) * 300.0)
	var body: Variant = get_world_3d().direct_space_state.intersect_ray(query).get("collider")
	if body is RigidBody3D and (body in _logs or body.get_parent() == $Floaters):
		_dragging = body


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_dragging):
		return
	# Where the mouse ray crosses the body's height.
	var mouse := get_viewport().get_mouse_position()
	var plane := Plane(Vector3.UP, _dragging.global_position.y)
	var target: Variant = plane.intersects_ray(_camera.project_ray_origin(mouse), _camera.project_ray_normal(mouse))
	if target == null:
		return
	var offset: Vector3 = ((target as Vector3) - _dragging.global_position).limit_length(DRAG_REACH)
	var velocity := _dragging.linear_velocity
	velocity.y = 0.0
	_dragging.apply_central_force((offset * DRAG_SPRING - velocity * DRAG_DAMPING) * _dragging.mass)


func _unhandled_input(p_event: InputEvent) -> void:
	if _camera.current and _fly.handle_input(p_event):
		return
	if p_event is InputEventMouseButton and p_event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = null
		if p_event.pressed and _camera.current:
			_start_drag(p_event.position)
	if p_event is InputEventKey and p_event.pressed and not p_event.echo:
		match p_event.keycode:
			KEY_F:
				var at: Variant = _cursor()
				if at != null:
					_water.add_water(at, 2.5, 1.5)
			KEY_L:
				_drop_log()
			KEY_1, KEY_2, KEY_3:
				_rate = p_event.keycode - KEY_1
				_river_source.rate = RIVER_RATES[_rate]
			KEY_R:
				get_tree().reload_current_scene()
			KEY_ESCAPE:
				if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
					get_tree().quit()


func _process(p_delta: float) -> void:
	if not _water_bound and _water.get_state_texture() != null:
		# The ground tints itself under the water (see the ground shader).
		var mat := _ground_mesh.material_override as ShaderMaterial
		mat.set_shader_parameter("water_state", _water.get_state_texture())
		mat.set_shader_parameter("water_grid_center", _water.get_grid_center())
		mat.set_shader_parameter("water_grid_size", _water.get_grid_size())
		_water_bound = true
	if _camera.current:
		_fly.process(p_delta)
		var dig := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not is_instance_valid(_dragging)
		var raise := Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
		if dig or raise:
			var at: Variant = _cursor()
			if at != null:
				_brush(at, (BRUSH_RATE if raise else -BRUSH_RATE) * p_delta)
	_hud.text = "LMB drag a floater / dig   MMB raise   F pour water   L drop a log   1/2/3 river off/normal/flood   Tab boat   R reset\nWASD/Space/Ctrl fly   hold RMB look\nriver %.0f m3/s   water %.0f m3   %d fps" % [RIVER_RATES[_rate], _water.get_total_volume(), Engine.get_frames_per_second()]
