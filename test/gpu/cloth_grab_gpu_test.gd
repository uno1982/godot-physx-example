extends "res://test/cpu/cloth_grab_test.gd"

# The cloth grab test on the GPU deformable surface (falls back to the CPU solver without CUDA).

func _init() -> void:
	mode = PhysXCloth3D.SIM_AUTO
