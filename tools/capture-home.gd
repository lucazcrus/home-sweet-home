extends SceneTree
## Captures the actual Godot application, not a reconstructed Blender scene.
## Use a graphical display and -- --no-save --no-restore --preview-output=...

var _app: Node3D


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not arguments.has("--no-save") or not arguments.has("--no-restore") or DisplayServer.get_name() == "headless":
		printerr("Preview requires a graphical display and --no-save --no-restore.")
		quit(2)
		return
	_run.call_deferred()


func _argument(prefix: String, fallback: String) -> String:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with(prefix + "="):
			return argument.substr(prefix.length() + 1)
	return fallback


func _run() -> void:
	# Reproduce the optional probe path without changing the production project.
	if OS.get_cmdline_user_args().has("--preview-local-reflections"):
		ProjectSettings.set_setting("home/rendering/local_reflections", true)
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	if not _app._world_ready:
		quit(1)
		return
	var mode := _argument("--preview-scene", "living")
	var preset := _argument("--preview-preset", "day")
	# Dining opens onto the kitchen/hall. Keep the actual adjacent house in
	# that review instead of photographing the isolation cut through the passage.
	_app._set_room("all" if mode in ["overview", "dining"] else "living")
	_app.set_lighting_preset(preset, false, true)
	# Review the same real devices in both states without reading personal saves.
	# Every other capture retains the default switched-off media baseline.
	_app._media.set_power(mode == "tv-on", true)
	if mode != "overview":
		_app._set_walls("full")
		_app._set_roof(true)
		_app.camera_rig.set_process(false)
		_app.camera_rig.set_physics_process(false)
		var camera: Camera3D = _app.camera_rig.get_camera()
		camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		camera.fov = 63.0
		camera.global_position = Vector3(6.92, 1.78, 15.45)
		camera.look_at(Vector3(8.28, 1.08, 17.72))
		if mode == "material":
			camera.global_position = Vector3(7.75, 1.12, 16.65)
			camera.look_at(Vector3(9.0, 0.70, 17.40))
			camera.fov = 48.0
		if mode == "dining":
			camera.global_position = Vector3(6.85, 2.10, 17.65)
			camera.look_at(Vector3(8.12, 1.38, 14.25))
			camera.fov = 63.0
		if mode == "window":
			camera.global_position = Vector3(7.15, 1.65, 17.35)
			camera.look_at(Vector3(8.13, 1.90, 19.86))
			camera.fov = 68.0
		if mode in ["media", "tv-on"]:
			# View the +X-facing screen/grille from inside the actual room. This
			# contains the entire rack, TV bezel and small notes above the soundbar.
			camera.global_position = Vector3(8.80, 1.70, 17.90)
			camera.look_at(Vector3(6.64, 1.02, 17.35))
			camera.fov = 63.0
		if mode == "edit":
			_app.set_edit_mode(true)
			_app.select_object(_app.world.get_objects()["living-sofa"])
	if OS.get_cmdline_user_args().has("--preview-clean"):
		_app.hud.toggle_chrome()
	_app._lighting._refresh_reflection()
	var curtain_preview := _argument("--preview-curtain", "")
	if not curtain_preview.is_empty():
		_app.world.set_curtain_opening(clampf(float(curtain_preview), 0.0, 1.0), true)
	for frame in clampi(int(_argument("--preview-frames", "18")), 8, 120):
		await process_frame
		await RenderingServer.frame_post_draw
	var output := _argument("--preview-output", "res://artifacts/home-preview.png")
	DirAccess.make_dir_recursive_absolute(output.get_base_dir())
	var picture := root.get_texture().get_image()
	var error := picture.save_png(output)
	print(JSON.stringify({"renderer": RenderingServer.get_current_rendering_method(), "width": picture.get_width(), "height": picture.get_height(), "scene": mode, "lighting": preset, "media_power": _app._media.is_powered(), "path": output, "saved": error == OK, "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}))
	_app.queue_free()
	await process_frame
	quit(0 if error == OK else 1)
