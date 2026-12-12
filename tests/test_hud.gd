extends SceneTree
## Real Godot GUI hit testing and input dispatch; no layout is opened or saved.

const HUDScript = preload("res://scripts/ui/home_hud.gd")

class FurnitureFixture extends Node3D:
	var display_name := "Linen sofa"
	var tint_override := "#e5dccb"
	var size := Vector3(2.55, 0.82, 1.0)

class SceneInputObserver extends Node:
	var wheels := 0
	func _unhandled_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			wheels += 1

var _checks := 0
var _failures := 0
var _zoom := 0.0
var _preset := ""
var _edit_requests := 0
var _tints: Array[Color] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(20.0).timeout.connect(func():
		printerr("HUD test watchdog expired.")
		quit(1))
	root.size = Vector2i(1000, 680)
	root.content_scale_size = Vector2i.ZERO
	var scene_input := SceneInputObserver.new()
	root.add_child(scene_input)
	var hud = HUDScript.new()
	root.add_child(hud)
	hud.setup([{"id": "living", "label": "Living & dining"}, {"id": "office", "label": "Office"}])
	hud.zoom_requested.connect(func(steps: float): _zoom += steps)
	hud.edit_mode_requested.connect(func(enabled: bool):
		_edit_requests += 1
		hud.set_edit_mode(enabled))
	hud.lighting_preset_requested.connect(func(preset: String):
		_preset = preset
		hud.set_lighting_preset(preset))
	hud.tint_requested.connect(func(color: Color): _tints.append(color))
	await _settle()
	_check(not hud._inspector.visible and not hud._scene_controls.visible and not hud._performance.visible, "Explore starts without inspector, settings or diagnostics covering the house")
	_check(not hud.has_modal_open(), "The initial scene has no modal input guard")
	_check(not hud.is_pointer_over_ui(Vector2(500, 350)), "The large central scene is available to camera input")
	_check(hud.is_pointer_over_ui(hud._workspace_panel.get_global_rect().get_center()), "Workspace controls remain an explicit UI hit region")
	_check(hud._workspace_panel.get_global_rect().end.x < hud._mode_panel.get_global_rect().position.x, "Workspace and mode groups do not overlap at 1000 px")
	_check(hud._mode_panel.get_global_rect().end.x < hud._top_tools.get_global_rect().position.x, "Mode and atmosphere groups do not overlap at 1000 px")
	_check(hud._top_tools.get_global_rect().end.x <= 1000.0, "Toolbar remains inside the minimum window width")
	_check(hud._navigation_panel.get_global_rect().end.y <= 680.0, "Camera controls remain inside the minimum window height")
	hud.set_status("The layout could not be saved. Your changes are still open. Try Save layout again from the Home menu.", true)
	await _settle()
	_check(hud._status_panel.get_global_rect().position.x > hud._navigation_panel.get_global_rect().end.x, "A long error wraps without covering the camera controls")
	_check(hud._status.get_visible_line_count() == hud._status.get_line_count(), "Wrapped error text remains fully visible")
	hud.set_status("Saved on this Mac")
	await _settle()
	_check(hud._status_panel.size.x < 240.0, "A short confirmation shrinks after a longer error message")
	hud.set_status("")
	_check(not hud._status_panel.visible, "An empty status does not leave a blank card over the scene")
	var zoom_in := hud._root.find_child("ZoomInButton", true, false) as Button
	await _click(zoom_in.get_global_rect().get_center())
	_check(is_equal_approx(_zoom, 1.0), "A real GUI click on + emits exactly one zoom request")
	_check(root.gui_get_focus_owner() == null, "Mouse-operated zoom does not retain navigation keyboard focus")
	await _wheel(Vector2(500, 350))
	_check(scene_input.wheels == 1, "Scroll over the scene reaches the scene input handler")
	await _wheel(hud._workspace_panel.get_global_rect().get_center())
	_check(scene_input.wheels == 1, "Scroll over a toolbar is not also sent to the camera")
	await _click(hud._edit.get_global_rect().get_center())
	_check(_edit_requests == 1 and hud._editing and hud._edit_hint.visible, "Edit click explains selection without opening an empty inspector")
	var sofa := FurnitureFixture.new()
	root.add_child(sofa)
	hud.show_selection(sofa)
	await _settle()
	_check(hud._inspector.visible and not hud._edit_hint.visible, "Selecting furniture in Edit opens its contextual inspector")
	_check(hud._object_title.text == "Linen sofa", "Inspector identifies the selected object")
	var swatch := hud._root.find_child("SwatchSage", true, false) as Button
	await _click(swatch.get_global_rect().get_center())
	_check(_tints.size() == 1 and _tints[0].is_equal_approx(Color("747f6f")), "A real swatch click emits the chosen color")
	hud.set_edit_mode(false)
	_check(not hud._inspector.visible, "Returning to Explore hides furniture tools even with a retained selection")
	await _click(hud._scene_button.get_global_rect().get_center())
	await _settle()
	_check(hud._scene_controls.visible and not hud.has_modal_open(), "Room settings open as a nonmodal panel")
	_check(hud._scene_controls.get_global_rect().end.x <= hud._inspector.get_global_rect().position.x, "Room settings and furniture inspector fit side by side")
	_check(hud._curtain_slider.size.x >= 120.0, "The curtain slider retains a usable width")
	await _click(hud._evening.get_global_rect().get_center())
	_check(_preset == "evening" and hud._evening.button_pressed and not hud._night.button_pressed, "Evening selection remains distinct from day and night")
	hud.toggle_help()
	await _settle()
	_check(hud.has_modal_open() and not hud._scene_controls.visible, "Help temporarily guards scene input and dismisses settings")
	_check(hud._help_panel.get_global_rect().position.y >= 0.0 and hud._help_panel.get_global_rect().end.y <= 680.0, "Navigation help fits the minimum Mac window height")
	_check(hud.dismiss_overlay() and not hud.has_modal_open(), "Escape-style dismissal restores scene input")
	hud.toggle_chrome()
	await _settle()
	_check(not hud._workspace_panel.visible and not hud._navigation_panel.visible and hud._restore_controls.visible, "Clean view keeps a visible way to restore controls")
	_check(not hud.is_pointer_over_ui(Vector2(100, 40)), "Hidden toolbar rectangles stop intercepting the scene")
	await _click(hud._restore_controls.get_global_rect().get_center())
	_check(hud._workspace_panel.visible and not hud._restore_controls.visible, "Restore controls works through real GUI input")
	hud.set_view("walkthrough")
	_check(hud._edit.disabled and hud._walls_picker.disabled, "Walking makes unavailable editing and wall controls explicit")
	hud.set_view("overview")
	_check(not hud._edit.disabled and not hud._walls_picker.disabled, "Returning to 3D restores relevant controls")
	# The optional graphics/recording panel stays clear of scene navigation.
	hud.toggle_performance()
	await _settle()
	_check(hud._performance.visible and not hud.has_modal_open(), "Graphics opens without trapping scene navigation")
	_check(hud._performance.get_global_rect().position.y >= 88.0 and hud._performance.get_global_rect().end.y <= hud._navigation_panel.get_global_rect().position.y, "Graphics fits between the toolbars at the minimum window size")
	_check(hud._performance.get_global_rect().end.x <= 450.0, "Graphics does not expand across the central scene")
	_check(hud.is_pointer_over_ui(hud._performance.get_global_rect().get_center()), "Graphics intercepts pointer input only inside its visible card")
	_check(hud._copy_report.disabled and hud._export_report.disabled, "A report cannot be shared before it exists")
	hud.set_graphics_profile("quiet")
	_check(hud._graphics_picker.get_item_metadata(hud._graphics_picker.selected) == "quiet" and "30 fps" in hud._graphics_description.text, "Quiet communicates its explicit frame limit")
	hud.set_recording_state("warming")
	_check(hud._record_button.text == "Cancel recording" and hud._copy_report.disabled, "Starting a recording provides cancellation without a premature report")
	hud.set_performance_snapshot({"state": "recording", "fps": 58.5, "p95_ms": 22.3, "engine_process_ms": null, "draw_calls": 200, "engine_memory_bytes": null, "progress_seconds": 12, "target_seconds": 30})
	_check("12 / 30" in hud._record_status.text and "memory unavailable" in hud._performance_text.text, "Recording progress and unavailable release memory are stated accurately")
	hud.set_recording_state("paused")
	_check("Paused" in hud._record_status.text, "Background or modal pause has visible feedback")
	hud.set_recording_state("complete")
	_check(not hud._copy_report.disabled and not hud._export_report.disabled, "A completed sample enables explicit copy/export")
	_check(hud.dismiss_overlay() and not hud._performance.visible, "Escape closes diagnostics and frees its scene hit region")
	hud.toggle_chrome()
	hud.toggle_performance()
	_check(hud._chrome_visible and hud._performance.visible, "F3 from clean view restores controls with a dismissible graphics panel")
	hud.toggle_scene_controls()
	_check(not hud._performance.visible, "Room settings and diagnostics do not stack over each other")
	hud.toggle_scene_controls()
	root.size = Vector2i(1440, 900)
	await _settle()
	_check(hud._top_tools.get_global_rect().end.x <= 1440.0 and hud._navigation_panel.get_global_rect().end.y <= 900.0, "Controls remain anchored after resizing to 1440 × 900")
	_check(not hud.is_pointer_over_ui(Vector2(720, 450)), "Resizing preserves the central interaction surface")
	sofa.queue_free()
	hud.queue_free()
	scene_input.queue_free()
	await process_frame
	print("HUD: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _click(position: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	Input.parse_input_event(motion)
	await process_frame
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = position
		event.global_position = position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		Input.parse_input_event(event)
		await process_frame


func _wheel(position: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.global_position = position
	event.button_index = MOUSE_BUTTON_WHEEL_UP
	event.pressed = true
	Input.parse_input_event(event)
	await process_frame
	var release := event.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	await process_frame


func _settle() -> void:
	await process_frame
	await process_frame
	await process_frame


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
