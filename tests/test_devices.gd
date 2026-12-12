extends SceneTree
## Real dispatched pointer gestures, occlusion, device persistence and history.
const Store = preload("res://scripts/storage/layout_store.gd")
var _app: Node3D
var _checks := 0
var _failures := 0

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--no-save") or not OS.get_cmdline_user_args().has("--no-restore"):
		quit(2)
		return
	create_timer(60.0).timeout.connect(func():
		printerr("Device integration timed out")
		quit(1))
	_run.call_deferred()

func _run() -> void:
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	_check(_app._world_ready, "The complete home builds with devices")
	if not _app._world_ready:
		quit(1)
		return
	_app._set_room("living")
	_app._set_walls("full")
	_app._set_roof(true)
	_app.camera_rig.set_process(false)
	_app.camera_rig.set_physics_process(false)
	await physics_frame
	await physics_frame
	var lamp := _area("living-lamp")
	_check(lamp != null, "The actual movable lamp has an action volume")
	if lamp == null:
		quit(1)
		return
	var point := _aim(lamp, Vector3(0.8, 0.30, 0.80))
	await physics_frame
	_check(_pick(point).get("id") == "living-lamp", "A real visible ray selects the lamp action")
	_app._history.clear()
	var before: Dictionary = _app.get_layout().duplicate(true)
	# Control-click is distinct from Command-click on macOS; neither belongs
	# to a device's plain-click power action. Keep the same rule elsewhere.
	for modifier in ["ctrl_pressed", "meta_pressed", "alt_pressed", "shift_pressed"]:
		var press := _button(point, true)
		press.set(modifier, true)
		_send(press)
		var release := _button(point, false)
		release.set(modifier, true)
		_send(release)
		_check(_app.get_layout() == before and _app._history.is_empty(), "%s + click does not operate a scene device or create history" % modifier)
		_app._apply_environment_state(before.environment, true)
		_app._history.clear()
	_send(_button(point, true))
	_check(not _app._lighting.is_light_on("living-lamp"), "Pressing alone does not switch power")
	_send(_button(point, false))
	_check(_app._lighting.is_light_on("living-lamp"), "A short click turns a lamp on during Day")
	_check(_app._history.size() == 1, "One device click creates one undo action")
	_app.set_lighting_preset("night", false, true)
	_check(_app._lighting.is_light_on("living-lamp"), "A manual on-state survives atmosphere changes")
	_click(point)
	_check(not _app._lighting.is_light_on("living-lamp"), "A click can turn the lamp off during Night")
	var off: Dictionary = _app._get_environment_state().duplicate(true)
	var yaw: float = _app.camera_rig._goal_yaw
	_send(_button(point, true))
	_send(_motion(point + Vector2(35, 12), Vector2(35, 12)))
	_send(_button(point + Vector2(35, 12), false))
	_check(_app._get_environment_state() == off, "Orbiting from a lamp does not toggle it")
	_check(not is_equal_approx(yaw, _app.camera_rig._goal_yaw), "Dragging over a device still operates the camera")
	_send(_button(point, true))
	_send(_motion(point + Vector2(20, 0), Vector2(20, 0)))
	_send(_motion(point, Vector2(-20, 0)))
	_send(_button(point, false))
	_check(_app._get_environment_state() == off, "A drag that returns to its starting pixel is still not a click")
	_send(_button(point, true))
	_app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_send(_button(point, false))
	_check(_app._get_environment_state() == off, "Losing focus cancels a pending device click")
	_send(_button(point, true))
	_app.hud.toggle_help()
	_send(_button(point, false))
	_check(_app._get_environment_state() == off, "Opening help cancels release activation through the UI")
	_app.hud.toggle_help()
	await _test_occlusion(lamp, point)
	_app.set_edit_mode(true)
	_click(point)
	_check(_app.selected == _app.world.get_objects()["living-lamp"] and _app._lighting.is_light_on("living-lamp"), "Edit selects a lamp while a short click still switches its power")
	_app.set_edit_mode(false)
	await _test_fixed_lights()
	await _test_curtain()
	await _test_media()
	_test_layout(before)
	_app.queue_free()
	await process_frame
	print("Home device integration: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)

func _test_occlusion(area: Area3D, point: Vector2) -> void:
	var camera: Camera3D = _app.camera_rig.get_camera()
	var center: Vector3 = (area.get_child(0) as CollisionShape3D).global_position
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3.ONE * 0.25
	shape.shape = box
	wall.add_child(shape)
	_app.add_child(wall)
	wall.global_position = camera.global_position.lerp(center, 0.5)
	await physics_frame
	await physics_frame
	_check(_pick(point).is_empty(), "A visible physical obstacle blocks device activation behind it")
	wall.hide()
	_check(_pick(point).get("id") == "living-lamp", "An invisible isolated-room obstacle does not steal the click")
	wall.queue_free()
	await physics_frame


func _test_fixed_lights() -> void:
	for sample in [
		["living-pendant", "living", Vector3(0.0, -0.90, 0.30)],
		["kitchen-hood-1", "kitchen", Vector3(0.0, -0.65, 0.03)],
		["garage-wall-1", "garage", Vector3(0.0, 0.0, 0.65)],
		["office-shelf-1", "office", Vector3(-0.55, -0.2, 0.0)]]:
		_app._set_room(sample[1])
		var fixture := _area(sample[0])
		_check(fixture != null, "Real fixed fixture exposes a target: " + str(sample[0]))
		if fixture == null:
			continue
		var point := _aim(fixture, sample[2])
		await physics_frame
		await physics_frame
		_check(_pick(point).get("id") == sample[0], "Its own solid geometry does not mask the target: " + str(sample[0]))
		var powered: bool = _app._lighting.is_light_on(sample[0])
		_click(point)
		_check(_app._lighting.is_light_on(sample[0]) != powered, "Click changes only this fixed fixture: " + str(sample[0]))
	_app._set_room("living")
	await physics_frame

func _test_curtain() -> void:
	_app.world.set_curtain_opening(0.0, true)
	var curtain := _area("living-curtain")
	var point := _aim(curtain, Vector3(0, 0, -1.2))
	await physics_frame
	await physics_frame
	_check(_pick(point).get("kind") == "curtain", "Click ray reaches the actual cloth panel")
	_app._history.clear()
	_click(point)
	_check(is_equal_approx(_app.world.get_curtain_opening(), 1.0), "Clicking closed cloth requests animated opening")
	_check(_app._history.size() == 1, "A curtain scene click is a single undo action")
	_app.undo()
	_check(is_zero_approx(_app.world.get_curtain_opening()), "Undo restores curtain position")
	_app.redo()
	_check(is_equal_approx(_app.world.get_curtain_opening(), 1.0), "Redo restores opening")
	_app.world.set_curtain_opening(1.0, true)
	await physics_frame
	await physics_frame
	var camera: Camera3D = _app.camera_rig.get_camera()
	camera.global_position = Vector3(8.145, 2.0, 18.2)
	camera.look_at(Vector3(8.145, 2.0, 19.72))
	var gap := camera.unproject_position(Vector3(8.145, 2.0, 19.72))
	_check(_pick(gap).get("kind", "") != "curtain", "The open gap is not an invisible full-window curtain button")
	point = _aim(curtain, Vector3(0, 0, -1.2))
	_click(point)
	_check(is_zero_approx(_app.world.get_curtain_opening()), "Clicking the gathered fabric closes it")

func _test_media() -> void:
	var television := _area("living-tv")
	_check(television != null, "The restored TV exposes its own interaction target")
	var point := _aim(television, Vector3(1.25, 0, 0))
	await physics_frame
	await physics_frame
	_check(_pick(point).get("id") == "living-tv", "The TV is pickable from the room-facing side")
	_app._history.clear()
	_click(point)
	_check(_app._media.is_powered() and _app._get_environment_state().media_power, "Click powers TV and its synchronized media state")
	_check(_app._history.size() == 1, "TV and soundbar power are one undoable action")
	_app.undo()
	_check(not _app._media.is_powered(), "Undo powers the media pair off")
	_app.redo()
	_check(_app._media.is_powered(), "Redo powers the media pair on")
	_click(point)
	_check(not _app._media.is_powered(), "A second TV click powers the pair off")
	_app._media.set_power(true, true)

func _test_layout(original: Dictionary) -> void:
	var saved: Dictionary = _app.get_layout()
	var checked := Store.validate(saved)
	_check(checked.ok and checked.layout.environment.media_power, "TV power is part of the validated layout")
	_check(checked.layout.environment.light_overrides == saved.environment.light_overrides, "Manual fixture power survives layout normalization")
	_app._lighting.apply_light_overrides({}, true)
	_app._media.set_power(false, true)
	_check(_app._apply_loaded_layout(saved, true), "The real app imports a saved device layout")
	_check(_app._media.is_powered() and _app._lighting.get_light_overrides() == saved.environment.light_overrides, "Reload restores media and per-light choices")
	var old := original.duplicate(true)
	old.environment.erase("light_overrides")
	old.environment.erase("media_power")
	_check(Store.validate(old).ok and Store.validate(old).layout.environment.light_overrides.is_empty() and not Store.validate(old).layout.environment.media_power, "Original version-1 layouts remain valid with devices off/automatic")
	for invalid in [1, "on", [], null]:
		var bad: Dictionary = saved.duplicate(true)
		bad.environment.media_power = invalid
		_check(not Store.validate(bad).ok, "Non-boolean TV power is rejected")
		bad = saved.duplicate(true)
		bad.environment.light_overrides = {"living-lamp": invalid}
		_check(not Store.validate(bad).ok, "Non-boolean light power is rejected")
	var before: Dictionary = _app.get_layout().duplicate(true)
	var unknown: Dictionary = saved.duplicate(true)
	unknown.environment.light_overrides["unavailable-light"] = true
	unknown.objects[0].position[0] += 0.25
	_check(not _app._apply_loaded_layout(unknown, true) and _app.get_layout() == before, "Unknown light IDs reject the whole import before moving furniture")

func _area(id: String) -> Area3D:
	for area: Area3D in _app._interactions._areas:
		if area.get_meta("home_action").id == id:
			return area
	return null

func _aim(area: Area3D, offset: Vector3) -> Vector2:
	var target := (area.get_child(0) as CollisionShape3D).global_position
	var camera: Camera3D = _app.camera_rig.get_camera()
	camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	camera.fov = 55.0
	camera.global_position = target + offset
	camera.look_at(target)
	return camera.unproject_position(target)

func _pick(point: Vector2) -> Dictionary:
	return _app._interactions.pick(_app.camera_rig.get_camera(), point)

func _click(point: Vector2) -> void:
	_send(_button(point, true))
	_send(_button(point, false))

func _send(event: InputEvent) -> void:
	if event is InputEventMouse:
		event.position = root.get_final_transform() * event.position
		event.global_position = event.position
	if event is InputEventMouseMotion:
		event.relative = root.get_final_transform().basis_xform(event.relative)
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func _button(point: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.pressed = pressed
	return event

func _motion(point: Vector2, relative: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = point
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	return event

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)
