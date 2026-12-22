extends SceneTree

# A vehicle's custom center of mass goes when its center_of_mass_mode goes back to Auto, as RigidBody3D's does: it
# isn't saved with the scene, so loading the scene doesn't set center_of_mass on an Auto vehicle (an error: it only
# takes a value in Custom mode). A Custom one keeps its value through a save and load.

var _ok := true


func _check(cond: bool, msg: String) -> void:
	print("[vehicle_center_of_mass] %s %s" % ["ok  " if cond else "FAIL", msg])
	_ok = _ok and cond


func _saved_properties(node: Node) -> Dictionary:
	var scene := PackedScene.new()
	scene.pack(node)
	var state := scene.get_state()
	var out := {}
	for i in state.get_node_property_count(0):
		out[state.get_node_property_name(0, i)] = state.get_node_property_value(0, i)
	return out


func _init() -> void:
	const COM := Vector3(0, 0.3, -0.2)
	for cls in ["PhysXVehicle3D", "PhysXMotorcycle3D", "PhysXTank3D"]:
		var v: Node3D = ClassDB.instantiate(cls)
		v.center_of_mass_mode = PhysXVehicleBase3D.CENTER_OF_MASS_MODE_CUSTOM
		v.center_of_mass = COM
		var custom := _saved_properties(v)
		_check(custom.get("center_of_mass", Vector3.ZERO) == COM, "%s in Custom mode saves its center of mass" % cls)

		v.center_of_mass_mode = PhysXVehicleBase3D.CENTER_OF_MASS_MODE_AUTO
		_check(v.center_of_mass == Vector3.ZERO, "%s back in Auto: center_of_mass %s (want 0)" % [cls, v.center_of_mass])
		var auto := _saved_properties(v)
		_check(not auto.has("center_of_mass"), "%s in Auto saves no center of mass %s" % [cls, auto.keys()])
		v.free()

	print("[vehicle_center_of_mass] %s" % ("PASS" if _ok else "FAIL"))
	quit(0 if _ok else 1)
