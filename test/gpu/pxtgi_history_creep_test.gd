extends SceneTree

# PXTGI3D's accumulated light stays on its own surface while the camera is still. The glass room (gi_glass), its window
# open: the window's reveal sees the sky, the wall around it doesn't, so the wall just outside the opening is as dark as
# the wall further from it, on all four sides (a history read half a pixel off every frame spread the reveal's skylight
# over the wall above and to the left, about ten times as bright).
# Windowed only (PXTGI needs a RenderingDevice).

const WALL_X := 3.0
const NEAR := 0.04 # meters from the opening
const FAR := 0.45

var failures := 0


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: PXTGI needs a windowed run")
		quit(0)
		return
	root.size = Vector2i(1280, 720)
	var room: Node3D = (load("res://demo/editor/rendering/gi_glass.tscn") as PackedScene).instantiate()
	root.add_child(room)
	room.call("_set_window", 0)
	room.get_node("HUD").visible = false
	var env: Environment = room.get_node("WorldEnvironment").environment
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 12.0
	var cam := Camera3D.new()
	room.add_child(cam)
	cam.look_at_from_position(Vector3(-0.6, 1.6, 0.5), Vector3(WALL_X, 1.6, 0.5))
	cam.make_current()
	for i in 300:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var scale := Vector2(img.get_size()) / root.get_visible_rect().size
	# The opening: z -0.4 to 1.4, y 1.0 to 2.2.
	var sides := {
		"above": [Vector3(WALL_X, 2.2, 0.5), Vector3.UP], "below": [Vector3(WALL_X, 1.0, 0.5), Vector3.DOWN],
		"left": [Vector3(WALL_X, 1.6, -0.4), Vector3.FORWARD], "right": [Vector3(WALL_X, 1.6, 1.4), Vector3.BACK],
	}
	for side: String in sides:
		var light := []
		for away: float in [NEAR, FAR]:
			var at := Vector2i(cam.unproject_position(sides[side][0] + sides[side][1] * away) * scale)
			var sum := 0.0
			for y in range(-2, 3):
				for x in range(-2, 3):
					sum += img.get_pixelv(at + Vector2i(x, y)).srgb_to_linear().get_luminance()
			light.append(sum / 25.0)
		var ok: bool = light[0] < light[1] * 1.6 + 0.002
		print("[history-creep] %s %s the window: %.4f by its edge, %.4f further off" % ["ok  " if ok else "FAIL", side, light[0], light[1]])
		if not ok:
			failures += 1
	print("[history-creep] %s" % ("PASS" if failures == 0 else "FAIL"))
	quit(0 if failures == 0 else 1)
