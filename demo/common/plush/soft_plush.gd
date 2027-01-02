class_name SoftPlush
extends SoftBody3D

# The Godot Plush as a SoftBody3D. The plush is sewn from a dozen separate
# pieces, so what PhysX simulates is this node's own mesh, a closed low-poly
# shape around all of them; the Skin child draws the detailed plush on it.

@onready var _skin: MeshInstance3D = $Skin

var _count := 0
var _points := PackedFloat32Array()
var _texture: ImageTexture
var _material: ShaderMaterial

## Middle of the body, in world space.
func get_center() -> Vector3:
	return PhysicsServer3D.soft_body_get_bounds(get_physics_rid()).get_center()

## The solver PhysX picks for this body: Auto and GPU mean the GPU one where there
## is a CUDA device. The option list of a cloth tells whether there is.
func get_solver_name() -> String:
	var mode: int = ProjectSettings.get_setting("physics/physx_3d/soft_body/mode", 0)
	match str(get_meta("physx_soft_mode", "")).to_lower():
		"cpu":
			mode = 1
		"gpu":
			mode = 2
	if mode == 1:
		return "CPU"
	var cloth := PhysXCloth3D.new()
	var cuda := false
	for property in cloth.get_property_list():
		if property.name == "simulation_mode":
			cuda = "GPU" in property.hint_string
	cloth.free()
	return "GPU" if cuda else "CPU"

func _ready() -> void:
	transparency = 1.0 # only the skin is drawn
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rest: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_count = rest.size()
	_points.resize(_count * 12)
	for i in _count:
		var p := global_transform * rest[i]
		for row in 3:
			_write(row, i, p)
	_texture = ImageTexture.create_from_image(_image())
	_material = _skin.material_override.duplicate()
	_skin.material_override = _material
	_skin.top_level = true
	_skin.global_transform = Transform3D.IDENTITY
	_skin.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_material.set_shader_parameter("points", _texture)
	_material.set_shader_parameter("simulated", true)

func _write(row: int, i: int, p: Vector3) -> void:
	var at := (row * _count + i) * 4
	_points[at] = p.x
	_points[at + 1] = p.y
	_points[at + 2] = p.z

func _image() -> Image:
	return Image.create_from_data(_count, 3, false, Image.FORMAT_RGBAF, _points.to_byte_array())

func _physics_process(_delta: float) -> void:
	var row := _count * 4
	for k in row:
		_points[k] = _points[row + k]
	var rid := get_physics_rid()
	for i in _count:
		_write(1, i, PhysicsServer3D.soft_body_get_point_global_position(rid, i))
	_texture.update(_image())
	_skin.custom_aabb = PhysicsServer3D.soft_body_get_bounds(rid).grow(0.3)

func _process(_delta: float) -> void:
	_material.set_shader_parameter("blend", Engine.get_physics_interpolation_fraction())
