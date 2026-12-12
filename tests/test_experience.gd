extends SceneTree
## Regressions at the real app boundary: camera vs editing, lighting and Escape.

const HomeObjectScript = preload("res://scripts/objects/home_object.gd")
const LayoutStore = preload("res://scripts/storage/layout_store.gd")
var _app: Node3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--no-save") or not OS.get_cmdline_user_args().has("--no-restore"):
		quit(2)
		return
	create_timer(40.0).timeout.connect(func():
		printerr("Experience validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	_check(_app._world_ready, "The real application builds successfully")
	_check(not _app.is_editing(), "A new session starts in Explore")
	_check(_app._window_preferences.is_fullscreen(), "A fresh presentation preference requests normal fullscreen")
	_check(_app._app_updates.setup_state.get("reason") == "disabled_for_session", "A validation session never installs or starts an update agent")
	await _test_input_modes()
	_test_lighting()
	await _test_curtain_escape()
	_app.queue_free()
	await process_frame
	print("Home experience: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_input_modes() -> void:
	var fixture := HomeObjectScript.new()
	_app.world.add_child(fixture)
	var visual := Node3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3.ONE * 0.6
	mesh.mesh = box
	mesh.position.y = 0.3
	mesh.material_override = StandardMaterial3D.new()
	visual.add_child(mesh)
	fixture.configure({"id": "input-fixture", "name": "Fixture", "x": 2.0, "y": 22.0, "z": 0.3, "sx": 0.6, "sy": 0.6, "sz": 0.6, "material": "oak"}, visual)
	_app.world.get_objects()[fixture.object_id] = fixture
	var bounds := AABB(Vector3(0.7, 0, 20.7), Vector3(2.6, 1, 2.6))
	_app.camera_rig.frame_bounds(bounds, false)
	await physics_frame
	await physics_frame
	var camera: Camera3D = _app.camera_rig.get_camera()
	var point := camera.unproject_position(fixture.get_world_bounds().get_center())
	_check(_app._pick_object(point) == fixture, "The real ray query hits the fixture beneath the pointer")
	var state := fixture.get_state().duplicate(true)
	_send(_button(point, true))
	await process_frame
	_check(not _app._pointer_down and not _app.camera_rig._locked, "Clicking furniture in Explore never captures a furniture drag")
	_send(_motion(point + Vector2(30, 10), Vector2(30, 10)))
	_send(_button(point + Vector2(30, 10), false))
	await process_frame
	_check(fixture.get_state() == state, "Exploring over furniture leaves its layout unchanged")
	_app.camera_rig.frame_bounds(bounds, false)
	_app.set_edit_mode(true)
	point = camera.unproject_position(fixture.get_world_bounds().get_center())
	_send(_button(point, true))
	await process_frame
	_check(_app._pointer_down and _app.selected == fixture, "The same pointer event selects furniture in Edit")
	_send(_motion(point + Vector2(45, 15), Vector2(45, 15)))
	await process_frame
	_check(_app._dragging and fixture.get_state() != state, "Real dispatched motion edits furniture only in Edit")
	_send(_key(KEY_ESCAPE, true))
	_send(_key(KEY_ESCAPE, false))
	_check(fixture.get_state() == state and not _app._pointer_down, "Escape restores the pending placement through the actual input path")
	_send(_button(point + Vector2(45, 15), false))
	_app._set_room("living")
	_app._set_view("walkthrough")
	await physics_frame
	_check(_app.camera_rig.is_walkthrough() and not _app.is_editing(), "Walking exits Edit before the camera starts")
	_check(_app.selected == null and not _app.camera_rig._locked, "Starting a walk clears selection and stale camera locks")
	var origin: Vector3 = _app.camera_rig._walker.global_position
	_send(_key(KEY_W, true))
	for frame in 12:
		await physics_frame
	_send(_key(KEY_W, false))
	_check(_app.camera_rig._walker.global_position.distance_to(origin) > 0.05, "A W event moves the walker in the complete app with its HUD")
	_app._set_view("overview")
	_app.world.get_objects().erase(fixture.object_id)
	fixture.queue_free()
	_app._history.clear()
	_app._redo.clear()


func _test_lighting() -> void:
	_app.set_lighting_preset("day", false, true)
	var sun_energy: float = _app._sun.light_energy
	_app.world.set_curtain_opening(1.0, true)
	var bright: float = _app._lighting.window_lights[0].light_energy
	_app.world.set_curtain_opening(0.0, true)
	var dim: float = _app._lighting.window_lights[0].light_energy
	_check(dim > 0.0 and dim < bright, "Closed linen reduces local window fill while transmitting some diffuse light")
	_check(is_equal_approx(_app._sun.light_energy, sun_energy), "A living curtain does not dim sunlight across the entire house")
	_app.set_lighting_preset("evening", true, true)
	_check(_app._lighting_preset == "evening" and not _app._night, "Evening remains distinct from the legacy night flag")
	_check(_app._lighting.warm_lights[0].light_energy > 0.0, "Evening brings in the warm interior lights")
	var layout: Dictionary = _app.get_layout()
	var checked := LayoutStore.validate(layout)
	_check(checked.ok and checked.layout.environment.lighting_preset == "evening", "A validated layout preserves the evening preset")
	_app.undo()
	_check(_app._lighting_preset == "day" and _app.hud._day.button_pressed, "Undo restores both the lighting and its UI")
	_app.redo()
	_check(_app._lighting_preset == "evening" and _app.hud._evening.button_pressed, "Redo restores evening and the selected atmosphere control")
	var legacy := layout.duplicate(true)
	legacy.environment.erase("lighting_preset")
	legacy.environment.night = true
	_check(LayoutStore.validate(legacy).layout.environment.lighting_preset == "night", "Original version-1 night layouts still load as Night")
	for invalid in ["unknown", false, 2, null]:
		var broken := layout.duplicate(true)
		broken.environment.lighting_preset = invalid
		_check(not LayoutStore.validate(broken).ok, "Invalid lighting presets are rejected before changing the scene")
	_check(_app._lighting.reflection.update_mode == ReflectionProbe.UPDATE_ONCE, "Room reflections are cached rather than rendered every frame")
	var envelope_found := false
	for item: Dictionary in _app.world._architecture:
		if item.category == "roof" and is_instance_valid(item.get("shadow")):
			envelope_found = true
			break
	_check(envelope_found, "Hidden roof geometry retains a shadow-only envelope for cutaway lighting")


func _test_curtain_escape() -> void:
	_app._history.clear()
	_app._redo.clear()
	_app.world.set_curtain_opening(0.72, true)
	_app.hud.set_curtain_opening(0.72)
	_app.hud.toggle_scene_controls()
	await process_frame
	_app.hud.curtain_edit_started.emit()
	_app.hud.curtain_opening_preview.emit(0.18)
	_check(is_equal_approx(_app.world.get_curtain_opening(), 0.18), "A visible room panel can preview a curtain change")
	_send(_key(KEY_ESCAPE, true))
	_send(_key(KEY_ESCAPE, false))
	_check(is_equal_approx(_app.world.get_curtain_opening(), 0.72) and _app._history.is_empty(), "Escape cancels curtain preview before the room panel can commit it")
	_check(_app.hud._scene_controls.visible, "The first Escape cancels the edit while keeping its controls available")
	_send(_key(KEY_ESCAPE, true))
	_send(_key(KEY_ESCAPE, false))
	_check(not _app.hud._scene_controls.visible, "A second Escape dismisses the room panel")
	var previous: bool = _app.is_editing()
	# The macos-15 release gate caught Control + 3 toggling Edit: Godot's
	# is_command_or_control_pressed() means Cmd on macOS, Ctrl elsewhere.
	# Every modifier must be guarded independently of that shortcut helper.
	for modifier in ["ctrl_pressed", "meta_pressed", "alt_pressed"]:
		var modified := _key(KEY_3, true)
		modified.set(modifier, true)
		_send(modified)
		var released := _key(KEY_3, false)
		released.set(modifier, true)
		_send(released)
		_check(_app.is_editing() == previous, "%s + 3 does not trigger the plain Edit shortcut on any platform" % modifier)
		_app.set_edit_mode(previous)
	_send(_key(KEY_3, true))
	_send(_key(KEY_3, false))
	_check(_app.is_editing() != previous, "The unmodified Edit shortcut still toggles the mode")
	_send(_key(KEY_3, true))
	_send(_key(KEY_3, false))
	_check(_app.is_editing() == previous, "A second unmodified Edit shortcut restores the mode")


func _send(event: InputEvent) -> void:
	if event is InputEventMouse:
		event.position = root.get_final_transform() * event.position
		event.global_position = event.position
	if event is InputEventMouseMotion:
		event.relative = root.get_final_transform().basis_xform(event.relative)
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _button(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	return event


func _motion(position: Vector2, relative: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	return event


func _key(code: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	return event


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
