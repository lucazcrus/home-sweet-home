extends SceneTree
## Integration tests against the real application, geometry, input and HUD signals.
## Run: godot --headless --path . --script res://tests/test_application.gd -- --no-save --no-restore
## Both flags are mandatory: tests must never load or overwrite a personal layout.

const HomeObjectScript = preload("res://scripts/objects/home_object.gd")
const LayoutStore = preload("res://scripts/storage/layout_store.gd")

var _checks := 0
var _failures := 0
var _app: Node3D
var _temp_directory := ""


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--no-save") or not OS.get_cmdline_user_args().has("--no-restore"):
		printerr("Application tests require: -- --no-save --no-restore")
		quit(2)
		return
	# A future runtime error must fail CI instead of leaving a SceneTree alive.
	create_timer(30.0).timeout.connect(func():
		printerr("FAIL: application integration exceeded its 30-second deadline")
		quit(1))
	call_deferred("_run")


func _run() -> void:
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	await physics_frame
	_check(_app._world_ready, "The real main scene builds its world")
	_check(not _app._allow_disk_save, "Personal layout saving is disabled")
	if not _app._world_ready:
		await _finish()
		return
	_check(_app.world.get_objects().size() == 27, "All 27 migrated furniture objects exist")
	_check(_app.world.get_rooms().size() == 13, "All 13 migrated room definitions exist")
	if not _app.world.get_objects().has("living-sofa"):
		_check(false, "The migrated sofa required by the interaction fixture exists")
		await _finish()
		return
	for id: String in _app.world.get_objects():
		var object: HomeObject = _app.world.get_objects()[id]
		_check(_app.can_place(object, object.global_position), "Original placement remains valid: " + id)
	_test_tint_history()
	await _test_drag_input()
	await _test_layout_files()
	await _test_walkthrough_spawns()
	await _finish()


func _test_tint_history() -> void:
	var sofa: HomeObject = _app.world.get_objects()["living-sofa"]
	var before := sofa.get_state().duplicate(true)
	_app.select_object(sofa)
	_app.hud.tint_requested.emit(Color("536c54"))
	_check(sofa.tint_override == "#536c54", "The HUD color signal changes the selected sofa")
	_check(_app._history.size() == 1, "A color change creates one undo command")
	_app.hud.undo_requested.emit()
	_check(sofa.get_state() == before, "Undo restores the sofa's complete previous state")
	_app.hud.redo_requested.emit()
	_check(sofa.tint_override == "#536c54", "Redo reapplies the sofa's color")
	_app.hud.undo_requested.emit()
	_app.select_object(null)


func _test_drag_input() -> void:
	# A small movable fixture on the open driveway isolates gesture behavior from
	# the existing composition. It still uses real HomeObject and physics shapes.
	_app._set_room("all")
	_app._set_view("overview")
	_app.set_edit_mode(true)
	var fixture := HomeObjectScript.new()
	_app.world.add_child(fixture)
	var visual := Node3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.4, 0.4, 0.4)
	mesh.mesh = box
	mesh.position.y = 0.2
	mesh.material_override = StandardMaterial3D.new()
	visual.add_child(mesh)
	fixture.configure({"id": "test-drag-fixture", "name": "Test block", "label": "Test block", "x": 2.0, "y": 22.0, "z": 0.2, "sx": 0.4, "sy": 0.4, "sz": 0.4, "material": "oak"}, visual)
	_app.world.get_objects()[fixture.object_id] = fixture
	_app.camera_rig.frame_bounds(AABB(Vector3(0.7, 0.0, 20.7), Vector3(2.6, 1.0, 2.6)), false)
	await physics_frame
	await physics_frame
	var camera: Camera3D = _app.camera_rig.get_camera()
	var start := fixture.get_state().duplicate(true)
	var screen := camera.unproject_position(fixture.get_world_bounds().get_center())
	var history_before: int = _app._history.size()
	_app._input(_mouse_button(screen, true))
	_check(_app._pointer_down and _app.selected == fixture, "A real pointer press picks the fixture")
	_app._input(_motion(screen + Vector2(70, 18)))
	var moved := fixture.get_state().duplicate(true)
	_check(_app._dragging and moved != start, "Pointer motion beyond the threshold moves the fixture")
	_check(_app._history.size() == history_before, "An in-progress drag does not create history entries")
	_app._autosave_due()
	_check(_app._pointer_down and _app._dragging, "A due autosave does not end a held drag")
	_app._autosave.stop()
	_app._input(_mouse_button(screen + Vector2(70, 18), false))
	_check(not _app._pointer_down and _app._history.size() == history_before + 1, "Releasing the pointer commits exactly one drag command")
	_app.hud.undo_requested.emit()
	_check(fixture.get_state() == start, "Undo restores the complete drag start")
	_app.hud.redo_requested.emit()
	_check(fixture.get_state() == moved, "Redo restores the completed drag")
	await physics_frame
	await physics_frame
	screen = camera.unproject_position(fixture.get_world_bounds().get_center())
	var before_cancel := fixture.get_state().duplicate(true)
	history_before = _app._history.size()
	_app._input(_mouse_button(screen, true))
	_app._input(_motion(screen + Vector2(-45, 25)))
	_check(_app._dragging and fixture.get_state() != before_cancel, "A second drag reaches an intermediate position")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	_app._input(escape)
	_check(fixture.get_state() == before_cancel, "Escape restores the canceled drag's start")
	_check(not _app._pointer_down and _app._history.size() == history_before, "Canceling creates no history and releases the gesture")

	var obstacle := StaticBody3D.new()
	obstacle.collision_layer = 1
	obstacle.collision_mask = 0
	_app.world.add_child(obstacle)
	obstacle.position = fixture.position + Vector3(1.0, 0.5, 0)
	var collision := CollisionShape3D.new()
	var obstacle_box := BoxShape3D.new()
	obstacle_box.size = Vector3(0.6, 1.0, 0.6)
	collision.shape = obstacle_box
	obstacle.add_child(collision)
	await physics_frame
	await physics_frame
	_check(_app.can_place(fixture, fixture.global_position), "The fixture's open-floor position is valid")
	_check(not _app.can_place(fixture, fixture.global_position + Vector3(1, 0, 0)), "Real architecture collision rejects placement inside an obstacle")
	_app.select_object(null)
	_app.world.get_objects().erase(fixture.object_id)
	_app.set_edit_mode(false)
	fixture.queue_free()
	obstacle.queue_free()
	_app._history.clear()
	_app._redo.clear()
	_app.hud.set_history(false, false)
	await physics_frame
	await physics_frame


func _test_layout_files() -> void:
	var temp_root := OS.get_environment("TMPDIR")
	if temp_root.is_empty():
		temp_root = OS.get_environment("TEMP")
	if temp_root.is_empty():
		temp_root = "/tmp"
	_temp_directory = temp_root.path_join("home-application-tests-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var error := DirAccess.make_dir_recursive_absolute(_temp_directory)
	_check(error == OK, "A disposable test directory can be created")
	if error != OK:
		return
	var path := _temp_directory.path_join("layout.json")
	var expected: Dictionary = _app.get_layout().duplicate(true)
	_app.hud.export_requested.emit(path)
	var saved := LayoutStore.read_layout(path)
	_check(saved.get("ok", false), "The HUD export signal writes a valid layout")
	var sofa: HomeObject = _app.world.get_objects()["living-sofa"]
	_app.select_object(sofa)
	_app.hud.tint_requested.emit(Color("916440"))
	_app.hud.import_requested.emit(path)
	_check(_app.get_layout() == expected and _app._history.is_empty(), "Import restores all object states and clears stale history")
	var unknown := expected.duplicate(true)
	unknown.objects[0].tint = "#ff0000"
	unknown.objects.append({"id": "unavailable-furniture", "position": [1.0, 0.0, 1.0], "rotation_y": 0.0, "tint": ""})
	var unknown_path := _temp_directory.path_join("unknown-id.json")
	_write_text(unknown_path, JSON.stringify(unknown))
	_app.hud.import_requested.emit(unknown_path)
	_check(_app.get_layout() == expected, "An unknown identifier rejects the entire import without partial mutation")
	var malformed_path := _temp_directory.path_join("malformed.json")
	_write_text(malformed_path, "{ not a layout")
	_app.hud.import_requested.emit(malformed_path)
	_check(_app.get_layout() == expected, "Malformed JSON leaves every object unchanged")
	await physics_frame
	await physics_frame


func _test_walkthrough_spawns() -> void:
	for room: Dictionary in _app.world.get_rooms():
		_app.camera_rig.set_walkthrough(false)
		_app._set_room(str(room.id))
		await physics_frame
		_app.camera_rig.set_walkthrough(true)
		if not _app.camera_rig.is_walkthrough():
			_check(false, "A clear, grounded walking start exists for " + str(room.id))
			continue
		await physics_frame
		var body: CharacterBody3D = _app.camera_rig.get_node("WalkthroughBody")
		var capsule: CollisionShape3D = body.get_node("BodyShape")
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule.shape
		query.transform = capsule.global_transform
		query.collision_mask = 1 | 2
		query.exclude = [body.get_rid()]
		query.margin = 0.001
		var clear := _app.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
		for frame in range(8):
			await physics_frame
		var ray := PhysicsRayQueryParameters3D.create(body.global_position + Vector3.UP * 0.15, body.global_position - Vector3.UP * 0.3, 1 | 2)
		ray.exclude = [body.get_rid()]
		var support: Dictionary = _app.get_world_3d().direct_space_state.intersect_ray(ray)
		_check(clear and not support.is_empty() and body.global_position.y > -0.35, "A clear, grounded walking start exists for " + str(room.id))
	_app._set_room("facade")
	var walker: CharacterBody3D = _app.camera_rig.get_node("WalkthroughBody")
	walker.position.y = -6.0
	await physics_frame
	await physics_frame
	_check(_app.camera_rig.is_walkthrough() and walker.position.y > -0.35, "A fall revalidates and restores a safe supported start")
	_app.camera_rig.set_walkthrough(false)
	_app.camera_rig.set_room_view({"id": "missing-floor", "bounds": {"x1": 90.0, "x2": 91.0, "z1": 90.0, "z2": 91.0}, "inside": [90.5, 1.65, 90.5]})
	_app.camera_rig.set_walkthrough(true)
	_check(not _app.camera_rig.is_walkthrough() and _app.camera_rig.get_view_mode() == "overview", "A room without a walking floor returns to overview")


func _mouse_button(position: Vector2, pressed: bool) -> InputEventMouseButton:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	event.position = position
	event.pressed = pressed
	return event


func _motion(position: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	return event


func _write_text(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "Could not create the disposable import fixture")
		return
	file.store_string(contents)
	file.close()


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)


func _finish() -> void:
	if is_instance_valid(_app):
		_app.queue_free()
		await process_frame
	if not _temp_directory.is_empty():
		for name in DirAccess.get_files_at(_temp_directory):
			DirAccess.remove_absolute(_temp_directory.path_join(name))
		DirAccess.remove_absolute(_temp_directory)
	print("Application integration: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
