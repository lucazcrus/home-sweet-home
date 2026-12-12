extends SceneTree
## Captures the actual Godot application, not a reconstructed Blender scene.
## Use a graphical display and -- --no-save --no-restore --preview-output=...

var _app: Node3D
const ROOM_VIEWS := {
	"kitchen": [Vector3(6.18, 1.74, 13.75), Vector3(3.55, 1.20, 11.85), 66.0],
	"kitchen-drawers": [Vector3(3.03, 1.36, 10.96), Vector3(3.66, 0.63, 11.76), 63.0],
	"master": [Vector3(3.95, 1.72, 3.14), Vector3(5.55, 1.05, 1.35), 69.0],
	"guest": [Vector3(7.04, 1.68, 10.48), Vector3(8.62, 0.99, 8.67), 68.0],
	"office": [Vector3(7.02, 1.74, 4.20), Vector3(8.73, 1.12, 2.55), 68.0],
	"winter": [Vector3(6.45, 1.85, 6.85), Vector3(8.42, 1.00, 6.10), 68.0],
	"garage": [Vector3(3.35, 2.25, 23.00), Vector3(3.35, 1.05, 17.60), 56.0],
	"officeBath": [Vector3(7.02, 1.66, 1.26), Vector3(8.65, 1.13, 0.60), 73.0],
	"guestBath": [Vector3(7.52, 1.68, 12.00), Vector3(8.90, 1.16, 11.32), 70.0],
	"bath": [Vector3(1.88, 1.72, 1.91), Vector3(1.10, 1.05, 2.85), 73.0],
	"bath-detail": [Vector3(1.47, 1.45, 2.65), Vector3(1.70, 0.91, 3.14), 51.0],
	"vanity-open": [Vector3(1.50, 1.60, 1.99), Vector3(1.70, 0.66, 3.03), 60.0],
	"shower-detail": [Vector3(1.75, 1.72, 2.98), Vector3(0.68, 1.22, 2.05), 65.0],
	"closet": [Vector3(2.92, 1.60, 1.40), Vector3(1.15, 1.35, 0.52), 72.0],
	"closet-wide": [Vector3(1.81, 1.80, 2.48), Vector3(1.81, 1.30, 0.50), 68.0],
	"closet-drawers": [Vector3(2.04, 1.48, 1.40), Vector3(1.42, 0.64, 0.86), 60.0],
	"corridor": [Vector3(6.25, 1.66, 10.4), Vector3(6.25, 1.37, 4.5), 65.0],
	"pool": [Vector3(5.20, 2.66, 8.89), Vector3(2.43, 0.75, 5.80), 65.0],
}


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
	_app._graphics.set_profile(_argument("--preview-quality", "detailed"))
	# Dining opens onto the kitchen/hall. Keep the actual adjacent house in
	# that review instead of photographing the isolation cut through the passage.
	var room := "bath" if mode in ["closet", "closet-wide", "closet-drawers", "bath-detail", "shower-detail", "vanity-open"] else "kitchen" if mode == "kitchen-drawers" else mode if ROOM_VIEWS.has(mode) else "all" if mode in ["overview", "dining"] else "living"
	_app._set_room(room)
	_app.set_lighting_preset(preset, false, true)
	_app.set_weather(_argument("--preview-weather", "clear"), false, true)
	var fixture_states: Dictionary = {}
	if OS.get_cmdline_user_args().has("--preview-bath-interactions"):
		fixture_states = {"primary-shower-door": false, "primary-vanity-drawer": true, "primary-basin-faucet": true}
	for argument in OS.get_cmdline_user_args():
		if not argument.begins_with("--preview-fixture="):
			continue
		var parts := argument.trim_prefix("--preview-fixture=").split("=")
		if parts.size() != 2 or parts[1] not in ["on", "off"] or not _app._fixtures.has_fixture(parts[0]):
			printerr("The preview fixture request is invalid: " + argument)
			quit(2)
			return
		fixture_states[parts[0]] = parts[1] == "on"
	if not fixture_states.is_empty():
		if not _app._fixtures.apply_states(fixture_states, true):
			printerr("A preview fixture was obstructed.")
			quit(1)
			return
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
		if ROOM_VIEWS.has(mode):
			var view: Array = ROOM_VIEWS[mode]
			camera.global_position = view[0]
			camera.look_at(view[1])
			camera.fov = float(view[2])
		if mode == "closet-wide":
			_app._set_walls("hidden")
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
	if OS.get_cmdline_user_args().has("--preview-performance"):
		_app.hud.toggle_performance()
	if OS.get_cmdline_user_args().has("--preview-room-settings"):
		_app.hud.toggle_scene_controls()
	# Reproduce the diagnosed untextured-sampler regression without modifying
	# the production project, useful when evaluating a different renderer.
	if _argument("--preview-diagnostic", "") == "untextured-filter":
		for mesh: MeshInstance3D in _app.world.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for index in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(index) as StandardMaterial3D
				if material != null and material.albedo_texture == null:
					material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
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
	print(JSON.stringify({"renderer": RenderingServer.get_current_rendering_method(), "width": picture.get_width(), "height": picture.get_height(), "scene": mode, "lighting": preset, "quality": _app._graphics.get_profile(), "weather": _app._weather.get_state(), "fixture_states": _app._fixtures.get_states(), "vegetation": _app._vegetation.get_state(), "render_scale": root.scaling_3d_scale, "mirror_edge_limit": _app._mirrors._max_edge, "media_power": _app._media.is_powered(), "active_mirror": _app._mirrors.get_active_id(), "mirror_refreshes": _app._mirrors._render_requests, "path": output, "saved": error == OK, "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)}))
	_app.queue_free()
	await process_frame
	quit(0 if error == OK else 1)
