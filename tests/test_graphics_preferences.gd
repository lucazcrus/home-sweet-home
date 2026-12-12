extends SceneTree
## Real viewport, UI, mirror and focus behavior, plus independent preference I/O.

const Graphics = preload("res://scripts/platform/graphics_preferences.gd")
var _checks := 0
var _failures := 0
var _app: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(45.0).timeout.connect(func():
		printerr("Graphics preference watchdog expired.")
		quit(1))
	_test_preference_files()
	root.size = Vector2i(1000, 680)
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	_check(_app._world_ready, "Production home builds with graphics and recorder services")
	var graphics: HomeGraphicsPreferences = _app._graphics
	var mirrors: HomeMirrors = _app._mirrors
	var layout: Dictionary = _app.get_layout().duplicate(true)
	var ui_size: Vector2 = _app.hud._root.size
	var collision_count: int = _app.world.find_children("*", "CollisionShape3D", true, false).size()
	var exposure: float = _app._environment.tonemap_exposure
	_check(graphics.get_profile() == "detailed", "A fresh installation preserves the reviewed detailed presentation")
	for id: String in ["balanced", "quiet", "detailed"]:
		_check(graphics.set_profile(id), "Profile %s applies" % id)
		await process_frame
		var profile: Dictionary = Graphics.PROFILES[id]
		_check(is_equal_approx(root.scaling_3d_scale, float(profile.scale)), "%s changes actual root 3D render scale" % id)
		_check(Engine.max_fps == int(profile.fps), "%s applies its explicit foreground frame cap" % id)
		_check(mirrors._max_edge == int(profile.mirror_edge) and is_equal_approx(mirrors._update_interval, 1.0 / float(profile.mirror_hz)), "%s bounds the existing mirror buffer and cadence" % id)
		_check(root.msaa_3d == Viewport.MSAA_2X, "%s preserves polygon edge antialiasing" % id)
		_check(_app.hud._root.size.is_equal_approx(ui_size), "%s does not downscale the user interface" % id)
		_check(_app.get_layout() == layout, "%s does not modify furniture, room or environment saves" % id)
		_check(_app.world.find_children("*", "CollisionShape3D", true, false).size() == collision_count, "%s retains physical navigation geometry" % id)
		_check(is_equal_approx(_app._environment.tonemap_exposure, exposure), "%s retains exposure and lighting calibration" % id)
		_check(_app.hud._graphics_picker.get_item_metadata(_app.hud._graphics_picker.selected) == id, "%s is reflected in the real UI selector" % id)
		_check(mirrors.find_children("*", "SubViewport", true, false).size() == 1, "%s never allocates another mirror viewport" % id)
	_check(not graphics.set_profile("ultra_unknown") and graphics.get_profile() == "detailed", "Unknown profiles cannot change rendering or settings")
	graphics.set_profile("quiet")
	_check(not _app._environment.ssao_enabled, "Quiet disables only the optional screen-space shading effect")
	_app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(Engine.max_fps == 15 and not mirrors._focused, "Background focus reduces the frame cap and suspends reflection rendering")
	_app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(Engine.max_fps == 30 and mirrors._focused, "Returning to Quiet restores 30 rather than unconditionally forcing 60")
	_check(not _app._graphics._allow_save, "Headless --no-save runs never write personal graphics preferences")
	_check(not _app._dirty, "Graphics choices never create a layout edit")
	# Exercise projection/texture budgets at all three sizes on a real mirror.
	_app._set_room("bath")
	_app._set_walls("full")
	_app._set_roof(true)
	_app.camera_rig.set_process(false)
	_app.camera_rig.set_physics_process(false)
	var camera: Camera3D = _app.camera_rig.get_camera()
	camera.global_position = Vector3(1.75, 1.68, 2.40)
	camera.look_at(Vector3(1.70, 1.63, 3.442))
	await physics_frame
	for id: String in ["detailed", "balanced", "quiet"]:
		graphics.set_profile(id)
		mirrors._process(0.2)
		_check(mirrors.get_active_id() == "primary-bath-mirror", "%s keeps the actual primary mirror available" % id)
		_check(maxi(mirrors._viewport.size.x, mirrors._viewport.size.y) <= int(Graphics.PROFILES[id].mirror_edge), "%s produces a buffer within its pixel limit" % id)
	graphics.set_profile("detailed")
	_app.queue_free()
	await process_frame
	print("GRAPHICS PREFERENCES: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_preference_files() -> void:
	var path := "user://home-graphics-test-%d.cfg" % Time.get_ticks_usec()
	_check(Graphics.read_profile(path) == "detailed", "A missing preference has a stable quality default")
	_check(Graphics.write_profile(path, "quiet") == OK and Graphics.read_profile(path) == "quiet", "A separate preference round-trips without a layout file")
	_check(not FileAccess.file_exists(path + ".tmp"), "Successful atomic save leaves no temporary preference")
	var previous := FileAccess.get_file_as_string(path)
	_check(Graphics.write_profile(path, "bad") == ERR_INVALID_PARAMETER and FileAccess.get_file_as_string(path) == previous, "Invalid profile leaves a previous valid preference intact")
	var config := ConfigFile.new()
	config.set_value("graphics", "version", 2)
	config.set_value("graphics", "profile", "quiet")
	config.save(path)
	_check(Graphics.read_profile(path) == "detailed", "Unknown schema versions fall back without rewriting the source")
	config.set_value("graphics", "version", 1)
	config.set_value("graphics", "profile", 42)
	config.save(path)
	_check(Graphics.read_profile(path) == "detailed", "Non-string profile data is rejected")
	DirAccess.remove_absolute(path)
	var directory := "user://graphics-test-missing-%d/preferences.cfg" % Time.get_ticks_usec()
	_check(Graphics.write_profile(directory, "balanced") != OK, "An unwritable destination returns an error rather than claiming success")


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
