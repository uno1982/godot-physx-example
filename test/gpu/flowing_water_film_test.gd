extends SceneTree

# PhysXFlowingWater3D on a 30 degree ramp: water poured at the top runs down it and leaves a film too thin to move
# (under 1 mm). Once the ground has dried (wet_ground_dry_time 2 s, 40 s later), that film must have soaked in: left
# standing, the next pour tipped it over 1 mm cell after cell, and the wet ground ran down the slope far ahead of
# the water. Checks, after the first pour has dried: hardly any cells still hold 0.3..1 mm; 1 s into a second pour:
# the cells over 1 mm (drawn as wet ground) are no more than 1.3 times those over 1 cm (drawn as water).
# Needs a window (headless has no RenderingDevice):
#   godot --path . --script res://test/gpu/flowing_water_film_test.gd

const N := 64
const CELL := 0.5
const TOP := Vector3(-12, 0, 0)

var _t := 0
var _pass := true
var _water: Node3D


func _initialize() -> void:
	create_timer(90.0).timeout.connect(func() -> void:
		print("[flowing_film] FAIL: timed out")
		quit(1))
	# The ramp: falls along +x across the whole grid, 30 degrees.
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 2, 60)
	shape.shape = box
	body.add_child(shape)
	body.transform = Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(-30.0)), Vector3(0, -1.0 / cos(deg_to_rad(30.0)), 0))
	get_root().add_child(body)
	_water = ClassDB.instantiate("PhysXFlowingWater3D")
	_water.grid_resolution = N
	_water.cell_size = CELL
	_water.fill_on_start = false
	_water.wet_ground_dry_time = 2.0
	_water.position = Vector3(0, 0, 0)
	get_root().add_child(_water)
	physics_frame.connect(_physics)


func _check(p_what: String, p_ok: bool, p_detail: String) -> void:
	print("[flowing_film] %s %s: %s" % ["ok  " if p_ok else "FAIL", p_what, p_detail])
	if not p_ok:
		_pass = false


func _count(p_min: float, p_max: float) -> int:
	var c := 0
	for z in N:
		for x in N:
			var d: float = _water.sample_depth(Vector3((x - N / 2 + 0.5) * CELL, 0, (z - N / 2 + 0.5) * CELL))
			if d > p_min and d <= p_max:
				c += 1
	return c


func _pour() -> void:
	var at := TOP
	at.y = -TOP.x * tan(deg_to_rad(30.0)) + 0.5
	_water.add_water(at, 2.0, 1.0)


func _physics() -> void:
	_t += 1
	if _t == 10:
		if not _water.is_simulating():
			print("[flowing_film] SKIP: no RenderingDevice (run with a window)")
			quit(0)
			return
		_pour()
	if _t == 140:
		print("[flowing_film] after the first pour: %d cells over 1 mm" % _count(0.001, 1e9))
	if _t == 2400:
		var film := _count(0.0003, 0.001)
		_check("film soaked in", film < 20, "%d cells hold 0.3..1 mm, %d over 1 mm" % [film, _count(0.001, 1e9)])
		_pour()
	if _t == 2460:
		var wet := _count(0.001, 1e9)
		var water := _count(0.01, 1e9)
		_check("wet ground keeps with the water", wet <= 1.3 * water, "%d cells over 1 mm, %d over 1 cm" % [wet, water])
		print("[flowing_film] %s" % ("PASS" if _pass else "FAIL"))
		quit(0 if _pass else 1)
