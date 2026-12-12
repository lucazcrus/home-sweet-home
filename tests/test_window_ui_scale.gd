extends SceneTree
## Production CanvasItems/Expand layout and physical input transformation at
## compact, default and doubled window sizes. No native Mac/Retina claim.

const Preferences = preload("res://scripts/platform/window_preferences.gd")
const HUDScript = preload("res://scripts/ui/home_hud.gd")
var _checks := 0
var _failures := 0
var _edit_requests := 0
var _hud: HomeHUD
var _preferences: HomeWindowPreferences


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(25.0).timeout.connect(func():
		printerr("FAIL: window UI scale validation timed out")
		quit(1))
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = Preferences.DEFAULT_SIZE
	root.size = Preferences.MINIMUM_SIZE
	_preferences = Preferences.new()
	root.add_child(_preferences)
	_preferences.configure(root, false, false)
	_hud = HUDScript.new()
	root.add_child(_hud)
	_hud.setup([{"id": "living", "label": "Living & dining"}])
	_hud.edit_mode_requested.connect(func(enabled: bool):
		_edit_requests += 1
		_hud.set_edit_mode(enabled))
	_hud.toggle_performance()
	_hud.set_performance_snapshot({"state": "idle", "fps": 58.5, "p95_ms": 20.0, "engine_process_ms": null, "draw_calls": 200, "engine_memory_bytes": null})
	await _test_size(Vector2i(1000, 680), Vector2i(1000, 680), 1.0)
	await _test_size(Vector2i(1440, 900), Vector2i(1440, 900), 1.0)
	await _test_size(Vector2i(2880, 1800), Vector2i(1440, 900), 2.0)
	await _test_size(Vector2i(1000, 680), Vector2i(1000, 680), 1.0)
	# Unequal dimensions still expand the logical canvas; neither axis can
	# downscale the labels just because the other axis exceeds the reference.
	root.size = Vector2i(1600, 800)
	await _settle()
	_check(root.content_scale_size == Vector2i(1440, 800), "A wide compact window clamps each reference dimension independently")
	_check(root.get_visible_rect().size.is_equal_approx(Vector2(1600, 800)) and is_equal_approx(root.get_final_transform().x.length(), 1.0), "Expand preserves a wide scene and readable 1:1 controls")
	var before := root.content_scale_size
	for index in range(20):
		_preferences._window_state_changed()
	_check(root.content_scale_size == before, "Repeated size notifications are idempotent")
	_check(not _preferences._allow_save and not _preferences._applying_ui_scale, "UI layout does not write preferences or leave a reentrant update active")
	_hud.queue_free()
	_preferences.queue_free()
	await process_frame
	print("Window UI scale: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_size(size: Vector2i, reference: Vector2i, scale: float) -> void:
	root.size = size
	await _settle()
	_check(root.content_scale_mode == Window.CONTENT_SCALE_MODE_CANVAS_ITEMS and root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_EXPAND, "Production stretch modes stay active at %s" % size)
	_check(root.content_scale_size == reference, "The adaptive reference is correct at %s" % size)
	var transform := root.get_final_transform()
	_check(is_equal_approx(transform.x.length(), scale) and is_equal_approx(transform.y.length(), scale), "The actual canvas transform has the intended scale at %s" % size)
	_check(_hud._root.size.is_equal_approx(Vector2(size) / scale), "The real HUD receives the expanded logical dimensions at %s" % size)
	var font_size := _hud._room_picker.get_theme_font_size("font_size")
	_check(font_size >= 13 and float(font_size) * transform.y.length() >= 13.0, "The 13 px UI font is never shrunk below its authored size at %s" % size)
	var viewport := root.get_visible_rect()
	_check(viewport.encloses(_hud._workspace_panel.get_global_rect()) and viewport.encloses(_hud._top_tools.get_global_rect()), "Both header groups fit in the actual viewport at %s" % size)
	_check(_hud._workspace_panel.get_global_rect().end.x <= _hud._mode_panel.get_global_rect().position.x and _hud._mode_panel.get_global_rect().end.x <= _hud._top_tools.get_global_rect().position.x, "The three header groups do not overlap at %s" % size)
	_check(viewport.encloses(_hud._performance.get_global_rect()) and viewport.encloses(_hud._navigation_panel.get_global_rect()), "Graphics and navigation panels fit at %s" % size)
	var button_position := _hud._edit.get_global_rect().get_center()
	var before := _edit_requests
	await _click_physical(transform * button_position)
	_check(_edit_requests == before + 1, "A click in window pixels reaches the same visible Edit control at %s" % size)
	_check(_hud.is_pointer_over_ui(button_position), "Scene hit testing agrees with the visible control after resize at %s" % size)
	_hud.set_edit_mode(false)


func _click_physical(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	Input.parse_input_event(motion)
	Input.flush_buffered_events()
	await process_frame
	for pressed in [true, false]:
		var button := InputEventMouseButton.new()
		button.position = position
		button.global_position = position
		button.button_index = MOUSE_BUTTON_LEFT
		button.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		button.pressed = pressed
		Input.parse_input_event(button)
		Input.flush_buffered_events()
		await process_frame


func _settle() -> void:
	await process_frame
	await process_frame
	await process_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
