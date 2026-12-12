extends SceneTree
## Real engine event-routing and physics regression tests. No personal state is
## loaded or saved. This is not a physical Mac input/GPU acceptance test.
## godot --headless --path . --script res://tests/test_navigation.gd -- --no-save --no-restore

const CameraRig = preload("res://scripts/camera/orbit_camera.gd")
const WindowPreferences = preload("res://scripts/platform/window_preferences.gd")

var _checks := 0
var _failures := 0
var _world: Node3D
var _rig: Node3D
var _overlay: Control
var _field: LineEdit
var _modal_open := false
var _preferences: Node
var _temporary_path := ""


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--no-save") or not OS.get_cmdline_user_args().has("--no-restore"):
		printerr("Navigation tests require: -- --no-save --no-restore")
		quit(2)
		return
	create_timer(35.0).timeout.connect(func():
		printerr("FAIL: navigation tests exceeded their deadline")
		quit(1))
	call_deferred("_run")


func _run() -> void:
	_world = Node3D.new()
	root.add_child(_world)
	var floor := StaticBody3D.new()
	floor.collision_layer = 1
	floor.collision_mask = 0
	_world.add_child(floor)
	var floor_shape := CollisionShape3D.new()
	var floor_box := BoxShape3D.new()
	floor_box.size = Vector3(30, 0.2, 30)
	floor_shape.shape = floor_box
	floor_shape.position.y = -0.1
	floor.add_child(floor_shape)
	_rig = CameraRig.new()
	_world.add_child(_rig)
	_rig.set_modal_guard(func(): return _modal_open)
	_rig.frame_bounds(AABB(Vector3(-5, 0, -5), Vector3(10, 3, 10)), false)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.mouse_force_pass_scroll_events = false
	_overlay.position = Vector2(10, 10)
	_overlay.size = Vector2(180, 100)
	root.add_child(_overlay)
	_field = LineEdit.new()
	_field.position = Vector2(10, 15)
	_field.size = Vector2(150, 35)
	_overlay.add_child(_field)
	_rig.set_pointer_guard(func(point: Vector2): return _overlay.is_visible_in_tree() and _overlay.get_global_rect().has_point(point))
	await process_frame
	await physics_frame
	await physics_frame
	await _test_zoom_routes()
	await _test_pointer_drag()
	await _test_plan_gestures()
	await _test_keyboard_focus()
	await _test_walk_movement()
	await _test_window_preferences()
	_release_all_keys()
	_overlay.queue_free()
	_world.queue_free()
	if is_instance_valid(_preferences):
		_preferences.queue_free()
	await process_frame
	if not _temporary_path.is_empty():
		DirAccess.remove_absolute(_temporary_path)
		DirAccess.remove_absolute(_temporary_path + ".tmp")
	print("Home navigation: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_zoom_routes() -> void:
	var point := Vector2(460, 350)
	await _move_pointer(point)
	var before: float = _rig._goal_distance
	_send(_button(point, MOUSE_BUTTON_WHEEL_UP, true))
	await process_frame
	_check(_rig._goal_distance < before, "Mouse wheel zoom reaches the camera through real engine input routing")
	before = _rig._goal_distance
	var pan := InputEventPanGesture.new()
	pan.position = point
	pan.delta = Vector2(0, -2)
	_send(pan)
	await process_frame
	_check(_rig._goal_distance < before, "High-resolution trackpad scroll zooms instead of being mistaken for scene pan")
	before = _rig._goal_distance
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = point
	pinch.factor = 1.2
	_send(pinch)
	await process_frame
	_check(_rig._goal_distance < before, "Trackpad pinch changes camera distance")
	var focus_before: Vector3 = _rig._goal_focus
	before = _rig._goal_distance
	pan = InputEventPanGesture.new()
	pan.position = point
	pan.delta = Vector2(1.4, 2.0)
	pan.shift_pressed = true
	_send(pan)
	await process_frame
	_check(_rig._goal_focus.distance_to(focus_before) > 0.001 and is_equal_approx(_rig._goal_distance, before), "Shift + trackpad scroll pans without changing zoom")
	focus_before = _rig._goal_focus
	pan = InputEventPanGesture.new()
	pan.position = point
	pan.delta = Vector2(2.0, 0.1)
	_send(pan)
	await process_frame
	_check(_rig._goal_focus.distance_to(focus_before) > 0.001 and is_equal_approx(_rig._goal_distance, before), "Predominantly horizontal trackpad scroll pans just like a horizontal mouse wheel")
	await _move_pointer(Vector2(80, 80))
	before = _rig._goal_distance
	_send(_button(Vector2(80, 80), MOUSE_BUTTON_WHEEL_UP, true))
	await process_frame
	_check(is_equal_approx(_rig._goal_distance, before), "Visible HUD panel bounds block scene zoom even if scroll events propagate")
	await _move_pointer(point)
	_field.grab_focus()
	before = _rig._goal_distance
	_send(_button(point, MOUSE_BUTTON_WHEEL_UP, true))
	await process_frame
	_check(_rig._goal_distance < before and root.gui_get_focus_owner() == null, "Scrolling over the scene releases a previously focused field and restores zoom")
	_modal_open = true
	before = _rig._goal_distance
	_send(_button(point, MOUSE_BUTTON_WHEEL_UP, true))
	_send(pinch)
	await process_frame
	_check(is_equal_approx(_rig._goal_distance, before), "Open dialogs block both wheel and pinch camera input")
	_modal_open = false


func _test_pointer_drag() -> void:
	var point := Vector2(460, 350)
	await _move_pointer(point)
	var yaw_before: float = _rig._goal_yaw
	var focus_before: Vector3 = _rig._goal_focus
	_send(_button(point, MOUSE_BUTTON_LEFT, true))
	_send(_motion(point + Vector2(3, 2), Vector2(3, 2), MOUSE_BUTTON_MASK_LEFT))
	await process_frame
	_check(is_equal_approx(_rig._goal_yaw, yaw_before) and _rig._goal_focus.is_equal_approx(focus_before), "Small pointer drift during an object click does not also orbit or pan the camera")
	_send(_button(point + Vector2(3, 2), MOUSE_BUTTON_LEFT, false))
	await _move_pointer(point)
	yaw_before = _rig._goal_yaw
	_send(_button(point, MOUSE_BUTTON_LEFT, true))
	_send(_motion(point + Vector2(45, 0), Vector2(45, 0), MOUSE_BUTTON_MASK_LEFT))
	await process_frame
	_check(absf(_rig._goal_yaw - yaw_before) > 0.1, "Dragging an unhandled scene point orbits the camera")
	_send(_motion(Vector2(80, 80), Vector2(-425, -270), MOUSE_BUTTON_MASK_LEFT))
	_send(_button(Vector2(80, 80), MOUSE_BUTTON_LEFT, false))
	await process_frame
	_check(str(_rig._drag_mode).is_empty(), "Releasing the mouse above a consuming overlay clears camera drag state")
	await _move_pointer(point)
	yaw_before = _rig._goal_yaw
	_send(_motion(point + Vector2(40, 0), Vector2(40, 0)))
	await process_frame
	_check(is_equal_approx(_rig._goal_yaw, yaw_before), "The camera no longer moves after release over the HUD")
	_send(_key(KEY_SPACE, true))
	focus_before = _rig._goal_focus
	_send(_button(point, MOUSE_BUTTON_LEFT, true))
	_send(_motion(point + Vector2(35, 18), Vector2(35, 18), MOUSE_BUTTON_MASK_LEFT))
	_send(_button(point + Vector2(35, 18), MOUSE_BUTTON_LEFT, false))
	_send(_key(KEY_SPACE, false))
	await process_frame
	_check(_rig._goal_focus.distance_to(focus_before) > 0.001 and is_equal_approx(_rig._goal_yaw, yaw_before), "Space + drag pans without rotating")
	await _move_pointer(point)
	yaw_before = _rig._goal_yaw
	_send(_button(point, MOUSE_BUTTON_LEFT, true))
	_send(_motion(point + Vector2(3, 0), Vector2(3, 0), MOUSE_BUTTON_MASK_LEFT))
	_send(_motion(point + Vector2(7, 0), Vector2(4, 0), MOUSE_BUTTON_MASK_LEFT))
	await process_frame
	_check(absf(_rig._goal_yaw - yaw_before) > 0.035, "A deliberate drag accumulates its initial movement before crossing the click threshold")
	yaw_before = _rig._goal_yaw
	_send(_motion(point + Vector2(4, 0), Vector2(-3, 0), MOUSE_BUTTON_MASK_LEFT))
	await process_frame
	_check(_rig._goal_yaw > yaw_before, "An established drag remains responsive when it returns inside the initial click threshold")
	_send(_button(point + Vector2(4, 0), MOUSE_BUTTON_LEFT, false))


func _test_plan_gestures() -> void:
	_rig.set_view("floor_plan")
	_rig.frame_bounds(AABB(Vector3(-5, 0, -5), Vector3(10, 3, 10)), false)
	var point := Vector2(460, 350)
	await _move_pointer(point)
	var yaw_before: float = _rig._goal_yaw
	var pitch_before: float = _rig._goal_pitch
	var focus_before: Vector3 = _rig._goal_focus
	var pan := InputEventPanGesture.new()
	pan.position = point
	pan.delta = Vector2(2, 3)
	pan.alt_pressed = true
	_send(pan)
	await process_frame
	_check(is_equal_approx(_rig._goal_yaw, yaw_before) and is_equal_approx(_rig._goal_pitch, pitch_before), "Option + trackpad scrolling preserves the top-down Plan orientation")
	_check(_rig._goal_focus.distance_to(focus_before) > 0.001 and _rig.get_camera().projection == Camera3D.PROJECTION_ORTHOGONAL, "The Plan gesture moves the floor plan while keeping its orthographic projection")
	_rig.set_view("overview")
	_rig.frame_bounds(AABB(Vector3(-5, 0, -5), Vector3(10, 3, 10)), false)


func _test_keyboard_focus() -> void:
	_rig.reset_navigation_input()
	var before: Vector3 = _rig._goal_focus
	# Logical-only input occurs in input replay and nonstandard keyboard layouts.
	_send(_key(KEY_W, true, false))
	await _physics_frames(10)
	_send(_key(KEY_W, false, false))
	_check(_rig._goal_focus.distance_to(before) > 0.1, "Logical WASD events move the overview camera")
	before = _rig._goal_focus
	_field.grab_focus()
	_send(_key(KEY_D, true))
	await _physics_frames(6)
	_send(_key(KEY_D, false))
	_check(_rig._goal_focus.is_equal_approx(before), "Typing in a text field does not navigate the home")
	_field.release_focus()
	_modal_open = true
	_send(_key(KEY_RIGHT, true))
	await _physics_frames(6)
	_send(_key(KEY_RIGHT, false))
	_check(_rig._goal_focus.is_equal_approx(before), "Arrow keys in a modal do not move the scene")
	_modal_open = false
	var command := _key(KEY_W, true)
	command.meta_pressed = true
	_send(command)
	await _physics_frames(6)
	_send(_key(KEY_W, false))
	_check(_rig._goal_focus.is_equal_approx(before), "Command-key shortcuts never become walking input")
	var yaw_before: float = _rig._goal_yaw
	_send(_key(KEY_Q, true))
	await _physics_frames(6)
	_send(_key(KEY_Q, false))
	_check(_rig._goal_yaw > yaw_before, "Q/E keyboard orbit works in overview")
	_send(_key(KEY_W, true))
	await _physics_frames(3)
	_rig.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	before = _rig._goal_focus
	await _physics_frames(6)
	_check(_rig._goal_focus.is_equal_approx(before), "Losing application focus cancels held navigation and inertia")
	_rig.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _physics_frames(4)
	_check(_rig._goal_focus.is_equal_approx(before), "Returning focus does not resume a stale held key")
	_send(_key(KEY_W, false))


func _test_walk_movement() -> void:
	_rig.set_room_view({"id": "fixture", "bounds": {"x1": -8.0, "x2": 8.0, "z1": -8.0, "z2": 8.0}, "inside": [0.0, 1.65, 4.0], "look": [0.0, 1.65, 0.0]})
	_rig.set_walkthrough(true)
	await _physics_frames(3)
	_check(_rig.is_walkthrough(), "Walk mode enters at a supported physical spawn")
	var walker: CharacterBody3D = _rig.get_node("WalkthroughBody")
	var before := walker.global_position
	_send(_key(KEY_W, true))
	await _physics_frames(18)
	_send(_key(KEY_W, false))
	_check(walker.global_position.z < before.z - 0.3, "Physical WASD key events move the actual CharacterBody in walk mode")
	before = walker.global_position
	_send(_key(KEY_RIGHT, true, false))
	await _physics_frames(10)
	_send(_key(KEY_RIGHT, false, false))
	_check(walker.global_position.x > before.x + 0.15, "Logical arrow events strafe the real walking body")
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	wall.position = Vector3(0, 1.5, walker.global_position.z - 1.0)
	_world.add_child(wall)
	var wall_shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10, 3, 0.25)
	wall_shape.shape = box
	wall.add_child(wall_shape)
	await _physics_frames(2)
	before = walker.global_position
	_send(_key(KEY_W, true))
	await _physics_frames(42)
	_send(_key(KEY_W, false))
	_check(walker.global_position.z < before.z - 0.3 and walker.global_position.z >= wall.global_position.z + 0.29, "Walking keyboard input stops at an actual wall collider")
	wall.queue_free()
	await physics_frame
	var point := Vector2(460, 350)
	await _move_pointer(point)
	var fov: float = _rig.get_camera().fov
	_send(_button(point, MOUSE_BUTTON_WHEEL_UP, true))
	_check(is_equal_approx(_rig._walk_goal_fov, fov - 4.0) and is_equal_approx(_rig.get_camera().fov, fov), "Walk wheel zoom sets a lens target without jumping the rendered field of view")
	await process_frame
	await process_frame
	_check(_rig.get_camera().fov < fov, "Wheel zoom also responds in walk mode")
	_check(_rig.get_camera().fov > _rig._walk_goal_fov, "Walk lens zoom eases toward its target instead of jumping per wheel tick")
	fov = _rig.get_camera().fov
	var fov_target: float = _rig._walk_goal_fov
	var pinch := InputEventMagnifyGesture.new()
	pinch.position = point
	pinch.factor = 1.1
	_send(pinch)
	_check(is_equal_approx(_rig._walk_goal_fov, fov_target / 1.1), "Repeated walk zoom gestures accumulate against the intended target, not an unfinished frame")
	await process_frame
	await process_frame
	_check(_rig.get_camera().fov < fov, "Pinch zoom also responds in walk mode")
	var horizontal := InputEventPanGesture.new()
	horizontal.position = point
	horizontal.delta = Vector2(2.0, 0.1)
	var look_before: float = _rig._walk_goal_yaw
	fov_target = _rig._walk_goal_fov
	_send(horizontal)
	await process_frame
	_check(absf(_rig._walk_goal_yaw - look_before) > 0.01 and is_equal_approx(_rig._walk_goal_fov, fov_target), "Horizontal trackpad scrolling turns in Walk without unintended lens zoom")
	var yaw_before: float = _rig._walk_goal_yaw
	_send(_button(point, MOUSE_BUTTON_LEFT, true))
	_send(_motion(point + Vector2(40, 0), Vector2(40, 0), MOUSE_BUTTON_MASK_LEFT))
	_send(_button(point + Vector2(40, 0), MOUSE_BUTTON_LEFT, false))
	await process_frame
	_check(absf(_rig._walk_goal_yaw - yaw_before) > 0.05, "Scene drag looks around in walk mode")
	_rig.set_interaction_locked(true)
	before = walker.global_position
	fov = _rig.get_camera().fov
	_send(_key(KEY_W, true))
	await _physics_frames(6)
	_send(_key(KEY_W, false))
	_check(Vector2(walker.global_position.x, walker.global_position.z).distance_to(Vector2(before.x, before.z)) < 0.005, "Object-edit locking suspends walk movement")
	_check(is_equal_approx(_rig.get_camera().fov, fov), "Locking scene input also stops unfinished lens zoom")
	_rig.set_interaction_locked(false)
	_rig.zoom_by_steps(100.0)
	_check(is_equal_approx(_rig._walk_goal_fov, 40.0), "Walk zoom keeps its existing lower field-of-view limit")
	_rig.zoom_by_steps(-100.0)
	_check(is_equal_approx(_rig._walk_goal_fov, 80.0), "Walk zoom keeps its existing upper field-of-view limit")
	_rig.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	fov = _rig.get_camera().fov
	await _physics_frames(3)
	_check(is_equal_approx(_rig.get_camera().fov, fov) and is_equal_approx(_rig._walk_goal_fov, fov), "Losing focus freezes unfinished Walk lens movement")
	_rig.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_rig.set_walkthrough(false)


func _test_window_preferences() -> void:
	_temporary_path = "/tmp/home-window-test-%d-%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	_preferences = WindowPreferences.new()
	root.add_child(_preferences)
	_preferences.configure(root, true, true, _temporary_path)
	_check(_preferences.is_fullscreen(), "Fullscreen is the initial preference for a new Home installation")
	var shortcut := _key(KEY_F, true)
	shortcut.meta_pressed = true
	shortcut.ctrl_pressed = true
	_send(shortcut)
	await process_frame
	_check(not _preferences.is_fullscreen(), "Control + Command + F toggles the presentation through input dispatch")
	shortcut.pressed = false
	_send(shortcut)
	_send(_key(KEY_F11, true))
	await process_frame
	_send(_key(KEY_F11, false))
	_check(_preferences.is_fullscreen(), "F11 provides a second fullscreen shortcut")
	_preferences.save_preferences()
	_check(not FileAccess.file_exists(_temporary_path), "Headless/no-save execution never writes presentation preferences")


func _physics_frames(count: int) -> void:
	for frame in count:
		await physics_frame


func _move_pointer(position: Vector2) -> void:
	_send(_motion(position, Vector2.ZERO))
	await process_frame


func _send(event: InputEvent) -> void:
	var delivered := event.duplicate() as InputEvent
	if delivered is InputEventGesture:
		# A gesture has no held-key state. Route it through the actual viewport
		# input/GUI/unhandled pipeline once, in logical coordinates. The dummy
		# headless window delivers parse_input_event + flush gestures twice.
		root.push_input(delivered, true)
		return
	if delivered is InputEventMouse:
		# Input.parse_input_event expects window pixels. Headless has a 64px
		# dummy window, while the project's logical canvas is still 1440×900.
		delivered.position = root.get_final_transform() * event.position
	if delivered is InputEventMouse:
		delivered.global_position = delivered.position
	if delivered is InputEventMouseMotion:
		delivered.relative = root.get_final_transform().basis_xform(event.relative)
	Input.parse_input_event(delivered)
	Input.flush_buffered_events()


func _key(code: Key, pressed: bool, physical: bool = true) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code if physical else KEY_NONE
	event.pressed = pressed
	return event


func _release_all_keys() -> void:
	for code in CameraRig.NAVIGATION_KEYS:
		_send(_key(code, false))


func _button(position: Vector2, index: MouseButton, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = index
	event.button_mask = (1 << (int(index) - 1)) if pressed and index <= MOUSE_BUTTON_MIDDLE else 0
	event.position = position
	event.global_position = position
	event.pressed = pressed
	event.factor = 1.0
	return event


func _motion(position: Vector2, relative: Vector2, mask: int = 0) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.global_position = position
	event.relative = relative
	event.button_mask = mask
	return event


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
