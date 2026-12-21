extends Node3D
# Grabbing character cloth: the mannequin from the character cloth showcase standing in place, facing the camera, in its
# skirt and cape (each a PhysXSkinnedCloth3D). Click the cloth to take hold of it with a PhysXClothGrabber3D, drag to
# pull it, let go of the button to drop it: it falls back onto the body.
#
#   LMB drag      grab the skirt or cape where the mouse is and pull it
#   mouse wheel   while holding: pull it toward you / push it away
#   RMB drag      orbit the camera around the character (the cape is at the back)
#   1-7           idle / walk / jog / sprint / roll / spell / dance (in place; he starts held still in the idle pose)
#   P             pause / resume the animation
#   N             wind on/off
#   R             let go and reset the cloth onto the animated pose

const ANIMS := ["Idle", "Walk", "Jog_Fwd", "Sprint", "Roll", "Spell_Simple_Shoot", "Dance"]
const WIND := Vector3(5.0, 0.0, 3.0)
const PICK_DISTANCE := 0.06 # how close (m) to the mouse ray a particle must be to be picked

## The character: an imported glTF with its own AnimationPlayer, and PhysXSkinnedCloth3D children for its garments.
@export var character: Node3D

@onready var _cam: Camera3D = $Camera3D
@onready var _hud: Label = $HUD/Label
@onready var _hand: PhysXClothGrabber3D = $Hand

var _ap: AnimationPlayer
var _cloths: Array[PhysXSkinnedCloth3D] = []
var _anim := 0
var _wind_on := false
var _holding := false
var _depth := 0.0 # distance from the camera to the held point, along the view direction
var _orbit_yaw := 0.0
var _orbit_pitch := -0.12
var _orbit_dist := 3.2
const ORBIT_TARGET := Vector3(0.0, 1.0, 0.0)


func _ready() -> void:
	_ap = character.find_children("*", "AnimationPlayer", true, false)[0]
	for c in character.find_children("*", "PhysXSkinnedCloth3D", false, false):
		_cloths.append(c)
	_hand.visible = false
	# Held still in the idle pose, so the cloth stays where it's clicked.
	_play(0)
	_ap.seek(0.0, true)
	_ap.pause()
	_place_camera()


func _play(i: int) -> void:
	_anim = clampi(i, 0, ANIMS.size() - 1)
	_ap.play(ANIMS[_anim], 0.25)


func _place_camera() -> void:
	var dir := Vector3(sin(_orbit_yaw) * cos(_orbit_pitch), -sin(_orbit_pitch), cos(_orbit_yaw) * cos(_orbit_pitch))
	_cam.look_at_from_position(ORBIT_TARGET + dir * _orbit_dist, ORBIT_TARGET)


# The particles' world positions, read back from the cloth's position texture (written in the garment mesh's space).
# A GPU readback: only on a click.
func _particle_positions(cloth: PhysXSkinnedCloth3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ri := cloth.get_render_instance()
	if ri == null:
		return out
	var mat := ri.get_surface_override_material(0) as ShaderMaterial
	var tex: Texture2DRD = mat.get_shader_parameter("cloth_positions") if mat else null
	if tex == null:
		return out
	var f := RenderingServer.get_rendering_device().texture_get_data(tex.texture_rd_rid, 0).to_float32_array()
	var xf := ri.global_transform
	for i in cloth.get_particle_count():
		out.append(xf * Vector3(f[i * 4], f[i * 4 + 1], f[i * 4 + 2]))
	return out


# The nearest cloth particle under the mouse: [cloth, world position], or [] if the ray misses the cloth.
func _pick(mouse: Vector2) -> Array:
	var from := _cam.project_ray_origin(mouse)
	var dir := _cam.project_ray_normal(mouse)
	var best: Array = []
	var best_t := INF
	for c in _cloths:
		for p in _particle_positions(c):
			var t := (p - from).dot(dir)
			if t <= 0.0 or t >= best_t:
				continue
			if (from + dir * t).distance_to(p) < PICK_DISTANCE:
				best_t = t
				best = [c, p]
	return best


func _grab_at(mouse: Vector2) -> void:
	var hit := _pick(mouse)
	if hit.is_empty():
		return
	var cloth: PhysXSkinnedCloth3D = hit[0]
	_hand.global_position = hit[1]
	_hand.reset_physics_interpolation() # (a jump, not a move: else it's drawn, and grabs, partway from where it was)
	_depth = (_hand.global_position - _cam.global_position).dot(-_cam.global_basis.z)
	_hand.cloth = _hand.get_path_to(cloth)
	_hand.grabbing = true
	_holding = _hand.is_holding()
	_hand.visible = _holding
	if not _holding:
		_hand.grabbing = false


# The hand on the plane facing the camera at the held depth, under the mouse.
func _carry_to(mouse: Vector2) -> void:
	var from := _cam.project_ray_origin(mouse)
	var dir := _cam.project_ray_normal(mouse)
	var along := dir.dot(-_cam.global_basis.z)
	if along <= 0.001:
		return
	var p := from + dir * (_depth / along)
	p.y = maxf(p.y, 0.05)
	# No further than the cloth lets the held part go: the hand stops there while the mouse goes on. (The grabber would
	# put itself back anyway, but only later in the frame: set here, it never shows past the limit.)
	var cloth := _hand.get_node_or_null(_hand.cloth) as PhysXSkinnedCloth3D
	if cloth:
		p = cloth.limit_grab_position(_hand, p)
	_hand.global_position = p


func _let_go() -> void:
	_hand.grabbing = false
	_holding = false
	_hand.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_grab_at(mb.position)
			elif _holding:
				_let_go()
		elif _holding and mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			_depth = maxf(_depth + (-0.1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 0.1), 0.3)
			_carry_to(mb.position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _holding:
			_carry_to(mm.position)
		elif mm.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_orbit_yaw -= mm.relative.x * 0.008
			_orbit_pitch = clampf(_orbit_pitch - mm.relative.y * 0.006, -1.2, 0.6)
			_place_camera()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k >= KEY_1 and k <= KEY_7:
			_play(k - KEY_1)
		elif k == KEY_P:
			if _ap.is_playing():
				_ap.pause()
			else:
				_ap.play()
		elif k == KEY_N:
			_wind_on = not _wind_on
			for c in _cloths:
				c.wind = WIND if _wind_on else Vector3.ZERO
				c.wind_turbulence = 0.6
		elif k == KEY_R:
			_let_go()
			for c in _cloths:
				c.reset()


func _process(_delta: float) -> void:
	# The marker shows the grabber's reach (Hand's radius, live): the cloth within it is what a click takes hold of.
	var sphere := ($Hand/Marker as MeshInstance3D).mesh as SphereMesh
	if not is_equal_approx(sphere.radius, _hand.radius):
		sphere.radius = _hand.radius
		sphere.height = _hand.radius * 2.0
	var held := "holding %d particles of the %s" % [_hand.get_held_vertex_count(), _hand.get_node(_hand.cloth).name] if _holding else "not holding"
	_hud.text = "Grabbing character cloth -- PhysXSkinnedCloth3D + PhysXClothGrabber3D\nLMB drag grab and pull   wheel nearer/farther   RMB drag orbit   1-7 animation   P pause   N wind   R reset\n%s%s   wind %s   %s   FPS %d" % [
		ANIMS[_anim], "" if _ap.is_playing() else " (paused)", "ON" if _wind_on else "OFF", held, Engine.get_frames_per_second()]
