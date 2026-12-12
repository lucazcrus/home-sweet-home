extends SceneTree
## Production weather controls, fixture picking, history and atomic layout load.

const Store = preload("res://scripts/storage/layout_store.gd")
const Fixtures = preload("res://scripts/interaction/home_fixtures.gd")
const CABINET_DRAWERS := [
	"kitchen-island-drawer-upper", "kitchen-island-drawer-middle", "kitchen-island-drawer-lower",
	"closet-drawer-upper", "closet-drawer-middle", "closet-drawer-lower",
]
var _app: Node3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--no-save") or not OS.get_cmdline_user_args().has("--no-restore"):
		quit(2)
		return
	create_timer(60.0).timeout.connect(func():
		printerr("Environment integration timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await _settle()
	_check(_app._world_ready, "The production home builds with weather, wind and interactive fittings")
	if not _app._world_ready:
		quit(1)
		return
	_app.camera_rig.set_process(false)
	_app.camera_rig.set_physics_process(false)
	_test_weather_controls()
	await _test_fixture_clicks()
	_test_layouts()
	_test_cabinet_layouts()
	await _test_blocked_restore()
	await _test_candidate_furniture()
	_test_activity()
	_app.queue_free()
	await process_frame
	print("Environment integration: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_weather_controls() -> void:
	var picker: OptionButton = _app.hud._weather_picker
	_check(picker.item_count == 3 and picker.get_item_text(1) == "Cloudy", "The room panel exposes three plain-language weather choices")
	_check(_app._get_environment_state().weather == "clear", "Existing layouts start with the reviewed clear atmosphere")
	_app._history.clear()
	_app._redo.clear()
	picker.select(2)
	picker.item_selected.emit(2)
	_check(_app._weather_mode == "rain" and _app._lighting.get_weather() == "rain" and _app._weather._weather == "rain", "The real weather control connects lighting and exterior rain")
	_check(_app._history.size() == 1, "One weather selection creates one environment command")
	_app.undo()
	_check(_app._weather_mode == "clear" and picker.selected == 0, "Undo restores both the weather and its selected control")
	_app.redo()
	_check(_app._weather_mode == "rain" and picker.selected == 2, "Redo restores the complete rain choice")
	var state: Dictionary = _app.get_layout().duplicate(true)
	var history: Array = _app._history.duplicate(true)
	_app.set_weather("invalid")
	_check(_app.get_layout() == state and _app._history == history, "An invalid weather request has no side effects")
	_check(_app._performance_context().weather == "rain", "Performance context identifies the weather being measured")
	_app._performance_recorder._refresh_context()
	_check(_app._performance_recorder._context.get("weather") == "rain", "The recording whitelist retains the measured weather")
	picker.get_popup().popup()
	_check(_app.hud.has_modal_open(), "Weather's popup suspends underlying scene gestures")
	picker.get_popup().hide()
	_app.set_weather("clear", false, true)


func _test_fixture_clicks() -> void:
	_app._set_room("bath")
	_app._set_walls("full")
	_app._set_roof(true)
	await _settle()
	for sample in [
		["primary-shower-door", Vector3(.50, .05, .20)],
		["primary-vanity-drawer", Vector3(.04, .04, -.45)],
		["primary-basin-faucet", Vector3(.0, .18, -.34)],
		["kitchen-island-drawer-upper", Vector3(-.38, .04, .0)],
		["kitchen-island-drawer-middle", Vector3(-.38, .04, .0)],
		["kitchen-island-drawer-lower", Vector3(-.38, .04, .0)],
		["closet-drawer-upper", Vector3(.02, .04, .38)],
		["closet-drawer-middle", Vector3(.02, .04, .38)],
		["closet-drawer-lower", Vector3(.02, .04, .38)],
	]:
		_app._set_room("kitchen" if str(sample[0]).begins_with("kitchen-") else "bath")
		_app._fixtures.apply_states({}, true)
		await _settle()
		var id := str(sample[0])
		var area := _area(id)
		_check(area != null, "An actual action volume binds the authored fixture: " + id)
		if area == null:
			continue
		var point := _aim(area, sample[1])
		await _settle()
		var pick: Dictionary = _app._interactions.pick(_app.camera_rig.get_camera(), point)
		_check(pick.get("id", "") == id and pick.get("kind", "") == "fixture", "A visible ray reaches the correct fitting: " + id)
		_app._history.clear()
		_app._redo.clear()
		var initial: bool = _app._fixtures.is_active(id)
		_send(_button(point, true))
		_check(_app._fixtures.is_active(id) == initial, "A press alone never activates " + id)
		_send(_button(point, false))
		_check(_app._fixtures.is_active(id) != initial and _app._history.size() == 1, "A dispatched short click toggles once and records once: " + id)
		_app.undo()
		_check(_app._fixtures.is_active(id) == initial and _app._history.is_empty(), "Undo restores the original fixture state: " + id)
		_app.redo()
		_check(_app._fixtures.is_active(id) != initial, "Redo restores the fixture target: " + id)
		_app._fixtures.apply_states({}, true)
		await _settle()
		point = _aim(area, sample[1])
		_app._history.clear()
		_send(_button(point, true))
		var motion := InputEventMouseMotion.new()
		motion.position = point + Vector2(24, 8)
		motion.relative = Vector2(24, 8)
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		_send(motion)
		_send(_button(point, false))
		_check(_app._fixtures.is_active(id) == initial and _app._history.is_empty(), "Dragging over a fitting remains navigation, without activation: " + id)
	_app._fixtures.apply_states({}, true)
	await _settle()


func _test_layouts() -> void:
	_app.set_weather("rain", false, true)
	_app._fixtures.apply_states({"primary-shower-door": false, "primary-vanity-drawer": true, "primary-basin-faucet": true}, true)
	var saved: Dictionary = _app.get_layout().duplicate(true)
	var checked := Store.validate(saved)
	_check(checked.ok and checked.layout.environment.fixture_states == saved.environment.fixture_states and checked.layout.environment.weather == "rain", "The unchanged version-1 layout stores weather and the complete fixture choices")
	_app.set_weather("clear", false, true)
	_app._fixtures.apply_states({}, true)
	_check(_app._apply_loaded_layout(saved, false) and _app.get_layout() == saved, "The production importer restores the complete new environment state")
	var old := saved.duplicate(true)
	old.environment.erase("weather")
	old.environment.erase("fixture_states")
	_check(_app._apply_loaded_layout(old, false) and _app._weather_mode == "clear" and _app._fixtures.get_states() == _app._fixtures.get_default_states(), "Older files restore clear sky, open shower, all drawers closed and faucet off")
	var baseline: Dictionary = _app.get_layout().duplicate(true)
	for invalid in [null, false, 42, "storm", [], {}]:
		var bad := baseline.duplicate(true)
		bad.objects[0].position[0] += .25
		bad.environment.weather = invalid
		_check(not _app._apply_loaded_layout(bad, true) and _app.get_layout() == baseline, "Malformed weather rejects the entire import before changing furniture")
	for invalid in [null, 1, "on", []]:
		var bad := baseline.duplicate(true)
		bad.environment.fixture_states["primary-basin-faucet"] = invalid
		_check(not _app._apply_loaded_layout(bad, true) and _app.get_layout() == baseline, "A non-boolean fixture state cannot partially change the home")
	var unknown := baseline.duplicate(true)
	unknown.objects[0].position[0] += .25
	unknown.environment.fixture_states["missing-drawer"] = true
	_check(not _app._apply_loaded_layout(unknown, true) and _app.get_layout() == baseline, "Unknown fixture identities reject the whole layout atomically")


func _test_cabinet_layouts() -> void:
	var baseline: Dictionary = _app.get_layout().duplicate(true)
	var opened := baseline.duplicate(true)
	for id: String in CABINET_DRAWERS:
		opened.environment.fixture_states[id] = true
	_check(_app._apply_loaded_layout(opened, false), "All six authored cabinetry drawers can be restored open together")
	_check(_app.get_layout().environment.fixture_states == opened.environment.fixture_states, "The complete layout records each kitchen and closet drawer independently")
	var persisted: Dictionary = _app.get_layout().duplicate(true)
	_check(_app._apply_loaded_layout(baseline, false) and _app._apply_loaded_layout(persisted, false), "A saved cabinetry layout restores through the production importer")
	var legacy := persisted.duplicate(true)
	for id: String in CABINET_DRAWERS:
		legacy.environment.fixture_states.erase(id)
	legacy.environment.fixture_states["primary-basin-faucet"] = true
	_check(_app._apply_loaded_layout(legacy, false), "A 0.11 layout without cabinetry fields remains accepted")
	for id: String in CABINET_DRAWERS:
		_check(not _app._fixtures.is_active(id), "Missing old-layout field returns this drawer to its authored closed pose: " + id)
	_check(_app._fixtures.is_active("primary-basin-faucet"), "Legacy fixture choices survive introduction of new drawer defaults")
	var current: Dictionary = _app.get_layout().duplicate(true)
	var invalid := current.duplicate(true)
	invalid.environment.fixture_states["closet-drawer-upper"] = 1
	invalid.environment.fixture_states["kitchen-island-drawer-lower"] = true
	invalid.objects[0].position[0] += .20
	_check(not _app._apply_loaded_layout(invalid, true) and _app.get_layout() == current, "An invalid new drawer state preserves every other fixture and furniture pose")
	_check(_app._apply_loaded_layout(baseline, false), "Cabinetry integration leaves the real home in its original state")


func _test_blocked_restore() -> void:
	_app._fixtures.apply_states({}, true)
	_app.set_weather("clear", false, true)
	var obstacle := StaticBody3D.new()
	obstacle.collision_layer = 2
	obstacle.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(.08, 1.0, .08)
	shape.shape = box
	obstacle.add_child(shape)
	_app.world.add_child(obstacle)
	obstacle.position = Vector3(.83, 1.0, 2.25)
	await _settle()
	var baseline: Dictionary = _app.get_layout().duplicate(true)
	var blocked := baseline.duplicate(true)
	blocked.objects[0].position[0] += .25
	blocked.environment.weather = "rain"
	blocked.environment.media_power = true
	blocked.environment.fixture_states["primary-shower-door"] = false
	blocked.environment.fixture_states["primary-basin-faucet"] = true
	_check(not _app._apply_loaded_layout(blocked, true) and _app.get_layout() == baseline, "An obstructed shower restore leaves furniture, weather, media and faucet unchanged")
	_app._history.clear()
	_app._redo.clear()
	_app._history.append({"id": "@environment", "before": blocked.environment, "after": baseline.environment})
	_app.undo()
	_check(_app._history.size() == 1 and _app._redo.is_empty() and _app.get_layout() == baseline, "Blocked Undo keeps its command available without partially applying it")
	_app._redo.append(_app._history.pop_back())
	_app._redo[0].after = blocked.environment
	_app.redo()
	_check(_app._redo.size() == 1 and _app._history.is_empty() and _app.get_layout() == baseline, "Blocked Redo also preserves the command and the complete current state")
	obstacle.queue_free()
	await _settle()
	_app.redo()
	_check(_app._redo.is_empty() and _app._history.size() == 1 and not _app._fixtures.is_active("primary-shower-door") and _app._weather_mode == "rain", "The preserved command succeeds after its physical clearance is available")
	_app._fixtures.apply_states({}, true)


func _test_activity() -> void:
	_app.set_weather("rain", false, true)
	_app._graphics.set_profile("quiet")
	_check(_app._weather._quality == "quiet" and _app._vegetation._quality == "quiet", "The per-Mac Quiet preference also bounds new effects")
	_app._set_room("bath")
	_app._fixtures.apply_states({"primary-basin-faucet": true}, true)
	_app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_app._weather.get_dynamic_bounds().is_empty() and _app._vegetation.get_dynamic_bounds().is_empty() and _app._fixtures.get_dynamic_bounds().is_empty(), "Backgrounding removes every new continuous reflected-motion request")
	_check(not _app._weather.is_processing() and not _app._vegetation.is_processing() and not _app._fixtures.is_physics_processing(), "Backgrounding pauses rain, wind and water callbacks")
	_app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_check(_app._fixtures.is_active("primary-basin-faucet") and _app._weather_mode == "rain" and _app._graphics.get_profile() == "quiet", "Returning preserves the user's weather, faucet and graphics choices")
	_app._set_room("office")
	_check(not _app._fixtures._water.visible and not _app._fixtures.is_physics_processing(), "Room isolation also hides and pauses the new bathroom water")
	_app._graphics.set_profile("detailed")


func _test_candidate_furniture() -> void:
	_app._fixtures.apply_states({}, true)
	var baseline: Dictionary = _app.get_layout().duplicate(true)
	var incoming := baseline.duplicate(true)
	incoming.environment.fixture_states["primary-vanity-drawer"] = true
	var blocking_state: Dictionary = {}
	for state: Dictionary in incoming.objects:
		if state.id == "living-side-table":
			state.position = [1.7, .055, 2.70]
			state.rotation_y = 0.0
			blocking_state = state.duplicate(true)
	_check(not _app._apply_loaded_layout(incoming, true) and _app.get_layout() == baseline, "The importer rejects furniture that would newly obstruct the requested open drawer")
	var table: HomeObject = _app.world.get_objects()["living-side-table"]
	table.apply_state(blocking_state)
	await _settle()
	var clearing := baseline.duplicate(true)
	clearing.environment.fixture_states["primary-vanity-drawer"] = true
	_check(_app._apply_loaded_layout(clearing, true) and _app._fixtures.is_active("primary-vanity-drawer") and table.position.x != 1.7, "An import that moves the current obstruction away restores its furniture and open drawer together")
	var open_layout: Dictionary = _app.get_layout().duplicate(true)
	_check(not _app._apply_loaded_layout(incoming, true) and _app.get_layout() == open_layout, "An unchanged open drawer still rejects incoming furniture in its target pose")
	_check(_app._apply_loaded_layout(baseline, false) and _app.get_layout() == baseline, "A valid prior layout restores all furniture and fixture defaults after candidate checks")


func _area(id: String) -> Area3D:
	for area: Area3D in _app._interactions._areas:
		if str(area.get_meta("home_action").id) == id:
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


func _send(event: InputEventMouse) -> void:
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


func _settle() -> void:
	await process_frame
	await physics_frame
	await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
