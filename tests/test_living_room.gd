extends SceneTree
## Real-main regressions for the refined living room and saved environment state.
## Run with: --script res://tests/test_living_room.gd -- --no-save --no-restore

const LayoutStore = preload("res://scripts/storage/layout_store.gd")
const DEFAULT_ENVIRONMENT := {"curtain_opening": 0.72, "night": false, "office_door_open": false}

var _app: Node3D
var _checks := 0
var _failures := 0
var _temp_directory := ""


func _initialize() -> void:
	var arguments := OS.get_cmdline_user_args()
	if not arguments.has("--no-save") or not arguments.has("--no-restore"):
		printerr("Living room tests require: -- --no-save --no-restore")
		quit(2)
		return
	create_timer(30.0).timeout.connect(func():
		printerr("FAIL: living room integration exceeded its 30-second deadline")
		_cleanup_temp()
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	await physics_frame
	_check(_app._world_ready, "The real application starts with the refined living room")
	_check(not _app._allow_disk_save, "The integration suite cannot overwrite personal saves")
	if not _app._world_ready:
		await _finish()
		return
	_test_assets()
	_test_environment_history()
	_test_cancellation()
	_test_layout_transfer()
	_test_environment_validation()
	await _finish()


func _test_assets() -> void:
	var objects: Dictionary = _app.world.get_objects()
	_check(objects.size() == 27, "Furniture IDs remain compatible with the original 27 objects")
	for id: String in objects:
		var object: HomeObject = objects[id]
		_check(_app.can_place(object, object.global_position), "New geometry leaves the original placement movable: " + id)
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/living_assets.json"))
	_check(manifest.get("format") == "home-living-assets", "The production asset manifest is available")
	_check(manifest.get("objects", {}).size() == 14, "Seven living and seven dining pieces have authored replacement assets")
	var total_triangles := 0
	var living_triangles := 0
	var dining_triangles := 0
	for id: String in manifest.objects:
		if not objects.has(id):
			_check(false, "Replacement furniture is present: " + id)
			continue
		var object: HomeObject = objects[id]
		var entry: Dictionary = manifest.objects[id]
		_check(object.visual.scene_file_path == str(entry.asset), "The scene instantiates the production GLB for " + id)
		_check(object.source_data.get("collision_parts", []) == entry.collision_parts, "The authored compound colliders are used for " + id)
		var triangles := 0
		for mesh: MeshInstance3D in object.visual.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh != null:
				triangles += mesh.mesh.get_faces().size() / 3
		_check(triangles > 0 and triangles < 120000, "Reviewed geometry stays below 120,000 triangles per piece: " + id)
		total_triangles += triangles
		if id.begins_with("living-"):
			living_triangles += triangles
		else:
			dining_triangles += triangles
	_check(living_triangles <= 260000, "The original living set keeps its 260,000-triangle ceiling before LOD")
	_check(dining_triangles <= 80000, "The seven dining pieces stay below their separate 80,000-triangle ceiling before LOD")
	_check(total_triangles == int(manifest.instanced_triangles), "All reviewed instances match the measured production manifest")
	_check(is_instance_valid(_app.world._curtains), "The real world contains its interactive curtains")
	_check(_app.world._curtains.get_triangle_count() == 15972, "The curtains retain their bounded geometry cost")
	var sofa: HomeObject = objects["living-sofa"]
	var chair: HomeObject = objects["living-chair"]
	var sofa_state := sofa.get_state().duplicate(true)
	var chair_state := chair.get_state().duplicate(true)
	var wood_colors: Array[Color] = []
	var wood: Array[StandardMaterial3D] = []
	var upholstered := 0
	for material in _materials(sofa):
		var key := material.resource_name.to_lower()
		if key in ["wood", "oak", "base_metal"]:
			wood.append(material)
			wood_colors.append(material.albedo_color)
		if key == "upholstery":
			upholstered += 1
			_check(material.normal_enabled and material.normal_texture != null and material.albedo_texture != null and material.roughness_texture != null, "Sofa upholstery has actual albedo, normal and roughness detail maps")
			_check(material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC, "Close-up maps use mipmapping and anisotropic filtering")
	_check(upholstered > 0 and not wood.is_empty(), "Sofa fabric and structural base remain separate material slots")
	_app.select_object(sofa)
	_app.hud.tint_requested.emit(Color("f2efe8"))
	_check(sofa.tint_override == "#f2efe8", "Refined upholstery remains recolorable")
	var wood_unchanged := true
	for index in wood.size():
		wood_unchanged = wood_unchanged and wood[index].albedo_color == wood_colors[index]
	_check(wood_unchanged and chair.get_state() == chair_state, "A sofa tint preserves its structural base and the other furniture")
	_app.undo()
	_check(sofa.get_state() == sofa_state, "Undo restores the authored sofa tint")
	_clear_history()
	_app.select_object(null)


func _test_environment_history() -> void:
	_app._apply_environment_state(DEFAULT_ENVIRONMENT, true)
	_clear_history()
	_check(_same_environment(_app._get_environment_state(), DEFAULT_ENVIRONMENT), "A fresh room uses the documented environment defaults")
	_app.hud.curtain_edit_started.emit()
	_app.hud.curtain_opening_preview.emit(0.45)
	_app.hud.curtain_opening_preview.emit(0.25)
	_check(is_equal_approx(_app.world.get_curtain_opening(), 0.25), "The HUD preview updates the real curtain target")
	_check(_app._history.is_empty(), "Intermediate curtain positions do not create undo entries")
	_app._autosave.stop()
	_app._autosave_due()
	_check(not _app._autosave.is_stopped(), "A due autosave is rescheduled while the curtain is being edited")
	_check(_app._history.is_empty() and is_equal_approx(_app.world.get_curtain_opening(), 0.25), "Autosave does not finish or reset the preview")
	_app._autosave.stop()
	_app.hud.curtain_opening_requested.emit(0.25)
	_check(_app._history.size() == 1 and _app._history[0].id == "@environment", "One completed curtain gesture creates one environment command")
	_check(is_equal_approx(_app._history[0].before.curtain_opening, 0.72) and is_equal_approx(_app._history[0].after.curtain_opening, 0.25), "The command retains the pre-gesture state and final target")
	_app.hud.undo_requested.emit()
	_check(_same_environment(_app._get_environment_state(), DEFAULT_ENVIRONMENT), "Undo restores the complete environment before the curtain gesture")
	_check(is_equal_approx(_app.hud._curtain_slider.value, 0.72), "Undo synchronizes the curtain slider")
	_app.hud.redo_requested.emit()
	_check(is_equal_approx(_app.world.get_curtain_opening(), 0.25) and is_equal_approx(_app.hud._curtain_slider.value, 0.25), "Redo restores the curtain and its control together")
	_app._apply_environment_state(DEFAULT_ENVIRONMENT, true)
	_clear_history()
	_app.hud.night_changed.emit(true)
	_check(_app._get_environment_state().night and _app._history.size() == 1, "Day/night is recorded as a discrete environment edit")
	_app.hud.office_door_changed.emit(true)
	_check(_app.world.is_office_door_open() and _app._history.size() == 2, "The office door is recorded as a discrete environment edit")
	_app.undo()
	_check(not _app.world.is_office_door_open() and _app._get_environment_state().night, "Undoing the door preserves the previous night state")
	_app.undo()
	_check(_same_environment(_app._get_environment_state(), DEFAULT_ENVIRONMENT), "Undoing night restores the original environment")
	_app.redo()
	_app.redo()
	_check(_app.world.is_office_door_open() and _app._get_environment_state().night, "Environment redo handles both door and lighting commands")
	_check(_app.hud._night.button_pressed and _app.hud._office_door.button_pressed, "Environment history keeps the native controls synchronized")
	_app._apply_environment_state(DEFAULT_ENVIRONMENT, true)
	_clear_history()


func _test_cancellation() -> void:
	var initial: Dictionary = _app._get_environment_state().duplicate(true)
	_app._begin_curtain_edit()
	_app._preview_curtain_opening(0.11)
	_app._cancel_curtain_edit()
	_check(_same_environment(_app._get_environment_state(), initial) and _app._history.is_empty(), "Explicit cancellation restores the old target without history")
	_app._begin_curtain_edit()
	_app._preview_curtain_opening(0.91)
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	_app._input(escape)
	_check(_same_environment(_app._get_environment_state(), initial) and _app._history.is_empty(), "Escape cancels an environment preview through the real input path")
	_app._begin_curtain_edit()
	_app._preview_curtain_opening(0.33)
	_app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_check(_same_environment(_app._get_environment_state(), initial) and _app._history.is_empty(), "Losing application focus cancels an unfinished curtain edit")
	_app._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	_app._autosave.stop()


func _test_layout_transfer() -> void:
	var temporary_root := OS.get_environment("TMPDIR")
	if temporary_root.is_empty():
		temporary_root = OS.get_environment("TEMP")
	if temporary_root.is_empty():
		temporary_root = "/tmp"
	_temp_directory = temporary_root.path_join("home-living-tests-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var error := DirAccess.make_dir_recursive_absolute(_temp_directory)
	_check(error == OK, "Environment transfer tests use a disposable directory")
	if error != OK:
		return
	_app._apply_environment_state({"curtain_opening": 0.38, "night": true, "office_door_open": true}, true)
	var sofa: HomeObject = _app.world.get_objects()["living-sofa"]
	_app.select_object(sofa)
	_app.hud.tint_requested.emit(Color("65705a"))
	var expected: Dictionary = _app.get_layout().duplicate(true)
	var saved_path := _temp_directory.path_join("environment-layout.json")
	_app.hud.export_requested.emit(saved_path)
	var saved := LayoutStore.read_layout(saved_path)
	_check(saved.get("ok", false) and saved.layout.has("environment"), "Export includes a validated environment object")
	_check(_same_environment(saved.layout.environment, expected.environment), "The saved layout retains curtain, lighting and door targets")
	_app._apply_environment_state(DEFAULT_ENVIRONMENT, true)
	_app.hud.tint_requested.emit(Color("c17c58"))
	_app.hud.import_requested.emit(saved_path)
	_check(_app.get_layout() == expected and _app._history.is_empty(), "Import restores furniture and environment atomically and clears stale history")
	var legacy := expected.duplicate(true)
	legacy.erase("environment")
	var legacy_path := _temp_directory.path_join("legacy-v1.json")
	_write_text(legacy_path, JSON.stringify(legacy))
	var old_checked := LayoutStore.read_layout(legacy_path)
	_check(old_checked.get("ok", false) and _same_environment(old_checked.layout.environment, DEFAULT_ENVIRONMENT), "Old version-1 files receive explicit compatible environment defaults")
	_app._begin_curtain_edit()
	_app._preview_curtain_opening(0.99)
	_app.hud.import_requested.emit(legacy_path)
	_check(_same_environment(_app._get_environment_state(), DEFAULT_ENVIRONMENT), "Import cancels an active preview and applies the old layout defaults")
	_check(_app.get_layout().objects == expected.objects and _app._history.is_empty(), "Old layouts preserve all furniture states")
	_check(is_equal_approx(_app.hud._curtain_slider.value, 0.72) and not _app.hud._night.button_pressed and not _app.hud._office_door.button_pressed, "Imported defaults also update every environment control")
	_app._autosave.stop()


func _test_environment_validation() -> void:
	var baseline: Dictionary = _app.get_layout().duplicate(true)
	var partial := baseline.duplicate(true)
	partial.environment = {"curtain_opening": 0.44}
	var checked := LayoutStore.validate(partial)
	_check(checked.get("ok", false) and _same_environment(checked.layout.environment, {"curtain_opening": 0.44, "night": false, "office_door_open": false}), "Optional environment fields receive defaults independently")
	for value in [true, "0.5", null, -0.01, 1.01, NAN, INF]:
		var invalid := baseline.duplicate(true)
		invalid.environment.curtain_opening = value
		_check(not LayoutStore.validate(invalid).get("ok", false), "Invalid opening is rejected before mutation: " + str(value))
	for key in ["night", "office_door_open"]:
		for value in [0, 1, "true", null]:
			var invalid := baseline.duplicate(true)
			invalid.environment[key] = value
			_check(not LayoutStore.validate(invalid).get("ok", false), "Environment flags require booleans: " + key + "=" + str(value))
	for invalid_environment in [null, [], "night"]:
		var invalid := baseline.duplicate(true)
		invalid.environment = invalid_environment
		_check(not LayoutStore.validate(invalid).get("ok", false), "A present environment must be an object")
	if _temp_directory.is_empty():
		return
	_app.hud.night_changed.emit(true)
	baseline = _app.get_layout().duplicate(true)
	var history: Array = _app._history.duplicate(true)
	var invalid := baseline.duplicate(true)
	invalid.objects[0].tint = "#ff0000"
	invalid.environment.curtain_opening = false
	var bad_path := _temp_directory.path_join("invalid-environment.json")
	_write_text(bad_path, JSON.stringify(invalid))
	_app.hud.import_requested.emit(bad_path)
	_check(_app.get_layout() == baseline and _app._history == history, "Invalid environment rejects the whole import without changing furniture, environment or history")
	var good_path := _temp_directory.path_join("preserved-layout.json")
	_check(LayoutStore.write_layout(baseline, good_path).get("ok", false), "A valid layout can be saved before testing rejected writes")
	var original := FileAccess.get_file_as_string(good_path)
	_check(not LayoutStore.write_layout(invalid, good_path).get("ok", false), "An invalid environment cannot replace an existing valid file")
	_check(FileAccess.get_file_as_string(good_path) == original, "Rejected writes preserve the existing layout byte for byte")
	_app._autosave.stop()


func _materials(object: HomeObject) -> Array[StandardMaterial3D]:
	var result: Array[StandardMaterial3D] = []
	for mesh: MeshInstance3D in object.visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface)
			if material is StandardMaterial3D:
				result.append(material)
	return result


func _same_environment(a: Dictionary, b: Dictionary) -> bool:
	return is_equal_approx(float(a.get("curtain_opening", -1.0)), float(b.get("curtain_opening", -2.0))) and a.get("night") == b.get("night") and a.get("office_door_open") == b.get("office_door_open")


func _clear_history() -> void:
	_app._history.clear()
	_app._redo.clear()
	_app.hud.set_history(false, false)
	_app._autosave.stop()


func _write_text(path: String, contents: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "Could not create a disposable layout fixture")
		return
	file.store_string(contents)
	file.close()


func _cleanup_temp() -> void:
	if _temp_directory.is_empty():
		return
	for name in DirAccess.get_files_at(_temp_directory):
		DirAccess.remove_absolute(_temp_directory.path_join(name))
	DirAccess.remove_absolute(_temp_directory)
	_temp_directory = ""


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)


func _finish() -> void:
	if is_instance_valid(_app):
		_app.queue_free()
		await process_frame
	_cleanup_temp()
	print("Living room integration: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)
