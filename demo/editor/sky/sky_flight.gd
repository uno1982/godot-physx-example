extends Node3D

# Fly the demo's stunt plane (demo/common/plane.tscn) through the volumetric clouds
# (PhysXSkyAtmosphere3D.cloud_depth_aware). It starts in the air at full throttle, under a cloud layer from 1.9 to
# 3.4 km, among peaks that reach into it.
#   The plane's own controls (plane_rig.gd): mouse aim (arcade) or arrows (manual), W / S throttle, Q / E roll,
#   A / D yaw, C switch mode, R back to the start.
#   V: clouds in front of geometry on / off.

@onready var _plane: VehicleBody3D = $Plane
@onready var _camera: Node3D = $ChaseCamera
@onready var _sky: Node3D = $PhysXSkyAtmosphere3D
@onready var _label: Label = $HUD/Label


func _ready() -> void:
	# The mountains collide (convex hulls of the cones).
	for peak in $Peaks.get_children():
		(peak as MeshInstance3D).create_convex_collision()
	_plane.active = true
	_launch()
	_camera.set_target(_plane)


# Level flight at full throttle where the plane was placed.
func _launch() -> void:
	_plane.throttle = 1.0
	_plane.linear_velocity = _plane.global_basis.z * _plane.max_speed
	_plane.angular_velocity = Vector3.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_V:
				_sky.cloud_depth_aware = not _sky.cloud_depth_aware
			KEY_R:
				_plane.reset_to_runway()
				_launch()


func _process(_delta: float) -> void:
	_label.text = "airspeed %3.0f km/h   altitude %4.0f m   throttle %3.0f%%   clouds in front of geometry: %s (V)\nMouse aim (arcade) or arrows (manual), W/S throttle, Q/E roll, A/D yaw, C switch mode, R restart" % [
			_plane.airspeed() * 3.6, _plane.global_position.y, _plane.throttle * 100.0,
			"on" if _sky.cloud_depth_aware else "off"]
