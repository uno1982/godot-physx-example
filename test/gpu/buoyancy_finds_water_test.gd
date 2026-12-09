extends SceneTree

# PhysXBuoyancy3D with no water_surface_path floats on the water it's in, and saving a scene doesn't store a
# PhysXFlowingWater3D's default material:
#   find     two flowing waters side by side (2 m deep lakes on a floor), a 250 kg box with an unset buoyancy over
#            the second: it floats on that one (before, it found no water and sank to the floor);
#   default  the water's water_material stays empty with the default material in use, and a scene packed with the
#            water doesn't carry its shader (before, the default was stored in the property and saved with it,
#            freezing a copy of the shader into the scene).
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/buoyancy_finds_water_test.gd

var _t := 0
var _pass := true
var _scene: Node3D
var _water_b: Node3D
var _box: RigidBody3D


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("[buoyancy_finds_water] FAIL: timed out")
		quit(1))
	if not ClassDB.class_exists("PhysXFlowingWater3D"):
		print("[buoyancy_finds_water] FAIL: PhysXFlowingWater3D not registered")
		quit(1)
		return
	_scene = Node3D.new()
	get_root().add_child(_scene)
	var floor_body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(200, 1, 60)
	cs.shape = shape
	floor_body.add_child(cs)
	floor_body.position = Vector3(0, -2.5, 0)
	_scene.add_child(floor_body)
	_water(Vector3(-40, -2, 0))
	_water_b = _water(Vector3(40, -2, 0))
	_box = RigidBody3D.new()
	_box.mass = 250.0
	var bcs := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(1, 0.5, 1)
	bcs.shape = bshape
	_box.add_child(bcs)
	_box.add_child(ClassDB.instantiate("PhysXBuoyancy3D"))
	_box.position = Vector3(40, 0.5, 0)
	_scene.add_child(_box)
	physics_frame.connect(_physics)


func _water(p_at: Vector3) -> Node3D:
	var w: Node3D = ClassDB.instantiate("PhysXFlowingWater3D")
	w.set("grid_resolution", 64)
	w.set("cell_size", 0.5)
	w.set("water_level", 0.0)
	w.position = p_at
	w.owner = null
	_scene.add_child(w)
	w.owner = _scene
	return w


func _check(p_ok: bool, p_what: String) -> void:
	print("[buoyancy_finds_water] %s: %s" % ["ok" if p_ok else "FAIL", p_what])
	_pass = _pass and p_ok


func _physics() -> void:
	_t += 1
	if _t != 240:
		return
	var y := _box.global_position.y
	# Floating, its center is near the surface (0; it's still bobbing a little); on the floor it would be at -1.75.
	var h: float = _water_b.sample_height(_box.global_position)
	_check(absf(h) < 0.05, "the second water is there under the box (surface %.2f m)" % h)
	_check(y > -1.0 and y < 0.5, "the box floats on the water it's in (center at %.2f m, the floor would hold it at -1.75)" % y)
	_check(_water_b.get("water_material") == null, "water_material stays empty with the default material in use")
	var packed := PackedScene.new()
	packed.pack(_scene)
	var path := "user://buoyancy_finds_water_pack.tscn"
	ResourceSaver.save(packed, path)
	var text := FileAccess.get_file_as_string(path)
	_check(text.length() > 0 and not text.contains("type=\"Shader\""), "a saved scene doesn't carry the default shader (%d bytes)" % text.length())
	print("[buoyancy_finds_water] %s" % ("PASS" if _pass else "FAIL"))
	quit(0 if _pass else 1)
