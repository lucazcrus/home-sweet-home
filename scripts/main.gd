extends Node3D
## Coordinates the world, input, UI and persistence without owning asset geometry.

const WorldScript = preload("res://scripts/world/world_builder.gd")
const LayoutStore = preload("res://scripts/storage/layout_store.gd")
const LightingScript = preload("res://scripts/world/home_lighting.gd")
const WindowPreferences = preload("res://scripts/platform/window_preferences.gd")
const AppUpdates = preload("res://scripts/platform/app_updates.gd")
const MediaScript = preload("res://scripts/interaction/home_media.gd")
const InteractionsScript = preload("res://scripts/interaction/scene_interactions.gd")
const MirrorsScript = preload("res://scripts/world/home_mirrors.gd")
const GraphicsScript = preload("res://scripts/platform/graphics_preferences.gd")
const PerformanceScript = preload("res://scripts/platform/performance_recorder.gd")
const WeatherScript = preload("res://scripts/world/home_weather.gd")
const VegetationScript = preload("res://scripts/world/home_vegetation.gd")
const FixturesScript = preload("res://scripts/interaction/home_fixtures.gd")

@onready var camera_rig: HomeCameraRig = $CameraRig
@onready var hud: CanvasLayer = $Interface

var world: HomeWorld
var selected: HomeObject
var _sun: DirectionalLight3D
var _environment: Environment
var _night_lights: Array[OmniLight3D] = []
var _night := false
var _lighting: Node3D
var _window_preferences: Node
var _app_updates: Node
var _lighting_preset := "day"
var _weather_mode := "clear"
var _editing := false
var _room := "all"
var _roof := false
var _walls := "low"
var _dirty := false
var _autosave: Timer
var _history: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _pointer_down := false
var _dragging := false
var _press_at := Vector2.ZERO
var _grab_offset := Vector3.ZERO
var _drag_before: Dictionary = {}
var _allow_disk_save := true
var _world_ready := false
var _curtain_before: Dictionary = {}
var _media: Node3D
var _interactions: Node
var _action_press: Dictionary = {}
var _action_origin := Vector2.ZERO
var _action_moved := false
var _hover_clock := 0.0
var _window_focused := true
var _mirrors: HomeMirrors
var _graphics: HomeGraphicsPreferences
var _performance_recorder: Node
var _weather: HomeWeather
var _vegetation: HomeVegetation
var _fixtures: HomeFixtures


func _ready() -> void:
	_allow_disk_save = not OS.get_cmdline_user_args().has("--no-save")
	get_tree().auto_accept_quit = false
	get_window().min_size = Vector2i(1000, 680)
	Engine.max_fps = 60
	_create_lighting()
	world = WorldScript.new()
	world.name = "World"
	add_child(world)
	if not world.build_world():
		hud.set_status("The home could not be loaded. Reimport the project assets in Godot.", true)
		return
	_world_ready = true
	_lighting.bind_world(world)
	_weather = WeatherScript.new()
	_weather.name = "Weather"
	add_child(_weather)
	_weather.configure(world)
	_vegetation = VegetationScript.new()
	_vegetation.name = "Vegetation"
	add_child(_vegetation)
	_vegetation.configure(world)
	_fixtures = FixturesScript.new()
	_fixtures.name = "RoomFixtures"
	add_child(_fixtures)
	if not _fixtures.configure(world):
		_world_ready = false
		hud.set_status("The room fixtures could not be loaded. Reimport the project assets.", true)
		return
	_fixtures.blocked.connect(func(message: String): hud.set_status(message, true))
	_mirrors = MirrorsScript.new()
	_mirrors.name = "Mirrors"
	add_child(_mirrors)
	_mirrors.configure(world, camera_rig.get_camera(), _environment)
	_mirrors.set_dynamic_bounds_provider(_dynamic_scene_bounds)
	_fixtures.motion_changed.connect(_mirrors.request_refresh)
	_lighting.reflection_refresh_requested.connect(_mirrors.request_refresh)
	_create_living_lamp()
	_media = MediaScript.new()
	_media.name = "LivingMedia"
	world.add_child(_media)
	if not _media.configure(world.data):
		_world_ready = false
		hud.set_status("The media devices could not be loaded. Reimport the project assets.", true)
		return
	_interactions = InteractionsScript.new()
	_interactions.name = "SceneInteractions"
	add_child(_interactions)
	_interactions.configure(world, _lighting, _media, _fixtures)
	hud.setup(world.get_rooms())
	_connect_hud()
	camera_rig.set_modal_guard(hud.has_modal_open)
	camera_rig.set_pointer_guard(hud.is_pointer_over_ui)
	hud.set_edit_mode(false)
	hud.set_lighting_preset(_lighting_preset)
	hud.set_weather(_weather_mode)
	_window_preferences = WindowPreferences.new()
	add_child(_window_preferences)
	_window_preferences.fullscreen_changed.connect(hud.set_fullscreen_state)
	_window_preferences.configure(get_window(), _allow_disk_save, not OS.get_cmdline_user_args().has("--no-restore"))
	_graphics = GraphicsScript.new()
	_graphics.name = "GraphicsPreferences"
	add_child(_graphics)
	_graphics.profile_changed.connect(hud.set_graphics_profile)
	_graphics.profile_changed.connect(_apply_effects_quality)
	_graphics.save_failed.connect(func(): hud.set_status("Graphics changed for this session. The preference could not be saved.", true))
	_graphics.configure(get_viewport(), _environment, _mirrors, _allow_disk_save, not OS.get_cmdline_user_args().has("--no-restore"))
	_graphics.set_app_active(_window_focused)
	_apply_effects_quality(_graphics.get_profile())
	_set_effects_active(_window_focused)
	_mirrors.set_app_active(_window_focused)
	_performance_recorder = PerformanceScript.new()
	_performance_recorder.name = "PerformanceRecorder"
	add_child(_performance_recorder)
	_performance_recorder.configure(_performance_context)
	_performance_recorder.set_app_active(_window_focused)
	_performance_recorder.snapshot_changed.connect(hud.set_performance_snapshot)
	_performance_recorder.recording_changed.connect(hud.set_recording_state)
	_app_updates = AppUpdates.new()
	add_child(_app_updates)
	_app_updates.configure(_allow_disk_save)
	world.curtain_pose_changed.connect(_lighting.set_curtain_opening)
	_lighting.set_curtain_opening(world.get_curtain_opening())
	_autosave = Timer.new()
	_autosave.one_shot = true
	_autosave.wait_time = 0.8
	_autosave.timeout.connect(_autosave_due)
	add_child(_autosave)
	camera_rig.frame_bounds(world.get_home_bounds(), false)
	camera_rig.mode_changed.connect(_on_camera_mode)
	camera_rig.walkthrough_unavailable.connect(func(message: String): hud.set_status(message, true))
	world.set_roof_visible(_roof)
	world.set_walls_mode(_walls)
	_update_device_presentation()
	hud.set_roof_state(_roof)
	hud.set_walls_state(_walls)
	hud.set_history(false, false)
	hud.set_curtain_opening(world.get_curtain_opening())
	if not OS.get_cmdline_user_args().has("--no-restore"):
		var restored := LayoutStore.read_layout()
		if restored.get("ok", false):
			_apply_loaded_layout(restored["layout"], false)
		elif not restored.get("missing", false):
			hud.set_status(str(restored.error) + " Your previous file has been kept.", true)
		else:
			hud.set_status("Your home is ready. Explore, or choose Edit to arrange your furniture.")
	else:
		hud.set_status("Your home is ready.")


func _connect_hud() -> void:
	hud.edit_mode_requested.connect(set_edit_mode)
	hud.fullscreen_requested.connect(func(): _window_preferences.toggle_fullscreen())
	hud.lighting_preset_requested.connect(set_lighting_preset)
	hud.weather_requested.connect(set_weather)
	hud.deselect_requested.connect(func(): select_object(null))
	hud.view_requested.connect(_set_view)
	hud.zoom_requested.connect(func(steps: float): camera_rig.zoom_by_steps(steps))
	hud.room_requested.connect(_set_room)
	hud.night_changed.connect(set_night)
	hud.roof_changed.connect(_set_roof)
	hud.walls_changed.connect(_set_walls)
	hud.office_door_changed.connect(_set_office_door_open)
	hud.curtain_edit_started.connect(_begin_curtain_edit)
	hud.curtain_opening_preview.connect(_preview_curtain_opening)
	hud.curtain_opening_requested.connect(_set_curtain_opening)
	hud.save_requested.connect(save_layout)
	hud.import_requested.connect(import_layout)
	hud.export_requested.connect(export_layout)
	hud.undo_requested.connect(undo)
	hud.redo_requested.connect(redo)
	hud.rotate_requested.connect(rotate_selected)
	hud.tint_requested.connect(tint_selected)
	hud.focus_requested.connect(focus_selection)
	hud.reset_requested.connect(reset_selected)
	hud.graphics_profile_requested.connect(func(profile: String): _graphics.set_profile(profile))
	hud.performance_visibility_changed.connect(func(visible: bool):
		_performance_recorder.set_monitoring(visible)
		if visible:
			hud.set_performance_snapshot(_performance_recorder.get_snapshot()))
	hud.performance_record_requested.connect(_toggle_performance_recording)
	hud.performance_copy_requested.connect(_copy_performance_report)
	hud.performance_export_requested.connect(_export_performance_report)


func _performance_context() -> Dictionary:
	return {"room": _room, "view": camera_rig.get_view_mode(), "lighting": _lighting_preset, "weather": _weather_mode,
		"quality": _graphics.get_profile(), "render_scale": get_viewport().scaling_3d_scale,
		"window_size": [get_window().size.x, get_window().size.y],
		"ui_size": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
		"fullscreen": _window_preferences.is_fullscreen(), "frame_cap": Engine.max_fps}


func _toggle_performance_recording() -> void:
	if _performance_recorder.is_recording():
		_performance_recorder.cancel_recording()
		return
	_performance_recorder.start_recording(30.0)
	hud.set_status("Recording 30 seconds. Explore your home as usual.")


func _copy_performance_report() -> void:
	var report: Dictionary = _performance_recorder.get_report()
	if report.is_empty():
		return
	DisplayServer.clipboard_set(JSON.stringify(report, "\t") + "\n")
	hud.set_status("Performance report copied")


func _export_performance_report(path: String) -> void:
	var report: Dictionary = _performance_recorder.get_report()
	if report.is_empty():
		return
	var temporary := path + ".home-" + str(Time.get_ticks_usec()) + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		hud.set_status("The report could not be saved. Choose a writable folder.", true)
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.flush()
	var result := file.get_error()
	file.close()
	if result == OK:
		result = DirAccess.rename_absolute(temporary, path)
	if result != OK:
		DirAccess.remove_absolute(temporary)
		hud.set_status("The report could not be saved. Your recording is still available.", true)
	else:
		hud.set_status("Performance report saved")


func _create_lighting() -> void:
	_lighting = LightingScript.new()
	_lighting.name = "Lighting"
	add_child(_lighting)
	_sun = _lighting.sun
	_environment = _lighting.environment
	_night_lights = _lighting.warm_lights


func _create_living_lamp() -> void:
	_lighting.attach_table_lamp(world.get_objects().get("living-lamp"))


func set_night(enabled: bool, record_history: bool = true, immediate: bool = false) -> void:
	# Keep the original API and version-1 layouts compatible.
	set_lighting_preset("night" if enabled else "day", record_history, immediate)


func set_lighting_preset(preset: String, record_history: bool = true, immediate: bool = false) -> void:
	if preset not in ["day", "evening", "night"]:
		return
	if record_history:
		_cancel_curtain_edit()
	var before := _get_environment_state() if record_history else {}
	_lighting_preset = preset
	_night = preset == "night"
	_lighting.set_preset(preset, immediate)
	if world != null:
		world.set_lighting_preset(preset)
	hud.set_lighting_preset(preset)
	if record_history:
		_record_change("@environment", before, _get_environment_state())


func set_weather(mode: String, record_history: bool = true, immediate: bool = false) -> void:
	if mode not in ["clear", "overcast", "rain"]:
		return
	if record_history:
		_cancel_curtain_edit()
	var before := _get_environment_state() if record_history else {}
	_weather_mode = mode
	_lighting.set_weather(mode, immediate)
	_weather.set_weather(mode, immediate)
	_vegetation.set_weather(mode)
	hud.set_weather(mode)
	if record_history:
		_record_change("@environment", before, _get_environment_state())


func _apply_effects_quality(profile: String) -> void:
	_weather.set_quality(profile)
	_vegetation.set_quality(profile)


func _set_effects_active(active: bool) -> void:
	for controller in [_weather, _vegetation, _fixtures]:
		if controller != null:
			controller.set_app_active(active)


func _dynamic_scene_bounds() -> Array[AABB]:
	var bounds: Array[AABB] = []
	for controller in [_weather, _vegetation, _fixtures]:
		if controller != null:
			bounds.append_array(controller.get_dynamic_bounds())
	return bounds


func set_edit_mode(enabled: bool) -> void:
	_cancel_action_click()
	_cancel_drag()
	_cancel_curtain_edit()
	if enabled and camera_rig.is_walkthrough():
		_set_view("overview")
	_editing = enabled
	if not enabled:
		select_object(null)
	hud.set_edit_mode(enabled)
	hud.set_status("Select furniture to move, rotate or change its colour." if enabled else "Drag to look around · Scroll to zoom · Space + drag to pan")


func is_editing() -> bool:
	return _editing


func _set_office_door_open(value: bool) -> void:
	_cancel_curtain_edit()
	var before := _get_environment_state()
	world.set_office_door_open(value)
	hud.set_office_door_state(value)
	_record_change("@environment", before, _get_environment_state())


func _get_environment_state() -> Dictionary:
	return {"curtain_opening": world.get_curtain_opening(), "night": _night, "lighting_preset": _lighting_preset, "office_door_open": world.is_office_door_open(),
		"light_overrides": _lighting.get_light_overrides(), "media_power": _media.is_powered() if _media != null else false,
		"weather": _weather_mode, "fixture_states": _fixtures.get_states() if _fixtures != null else {}}


func _apply_environment_state(state: Dictionary, immediate: bool = true, candidate_objects: Variant = null) -> bool:
	# A physical leaf/drawer can be obstructed. Check/apply the complete fixture
	# set first, so a blocked restore changes no lighting, weather or other state.
	if not _fixtures.apply_states(state.get("fixture_states", {}), immediate, candidate_objects):
		return false
	world.set_curtain_opening(float(state.get("curtain_opening", 0.72)), immediate)
	_lighting.apply_light_overrides(state.get("light_overrides", {}), immediate)
	set_lighting_preset(str(state.get("lighting_preset", "night" if state.get("night", false) else "day")), false, immediate)
	set_weather(str(state.get("weather", "clear")), false, immediate)
	_media.set_power(bool(state.get("media_power", false)), immediate)
	world.set_office_door_open(bool(state.get("office_door_open", false)))
	hud.set_curtain_opening(world.get_curtain_opening())
	hud.set_office_door_state(world.is_office_door_open())
	return true


func _begin_curtain_edit() -> void:
	if _curtain_before.is_empty():
		_cancel_drag()
		_curtain_before = _get_environment_state()


func _preview_curtain_opening(value: float) -> void:
	if not is_finite(value):
		return
	_begin_curtain_edit()
	world.set_curtain_opening(value, true)


func _set_curtain_opening(value: float) -> void:
	if not is_finite(value):
		return
	var before := _get_environment_state() if _curtain_before.is_empty() else _curtain_before.duplicate(true)
	_curtain_before.clear()
	world.set_curtain_opening(value)
	hud.set_curtain_opening(world.get_curtain_opening())
	_record_change("@environment", before, _get_environment_state())


func _cancel_curtain_edit() -> void:
	if _curtain_before.is_empty():
		return
	var previous := float(_curtain_before.curtain_opening)
	_curtain_before.clear()
	hud.cancel_curtain_edit()
	world.set_curtain_opening(previous, true)
	hud.set_curtain_opening(previous)


func _finish_curtain_edit() -> void:
	if not _curtain_before.is_empty():
		var value := world.get_curtain_opening()
		hud.cancel_curtain_edit()
		_set_curtain_opening(value)


func _set_view(mode: String) -> void:
	_cancel_action_click()
	_cancel_drag()
	_cancel_curtain_edit()
	if mode == "walkthrough":
		set_edit_mode(false)
	if mode in ["front", "pool"]:
		_set_room("all")
	camera_rig.set_view(mode)


func _on_camera_mode(mode: String) -> void:
	hud.set_view(mode)
	if mode == "walkthrough":
		_set_walls("full")
		_set_roof(true)
	elif mode in ["overview", "floor_plan"]:
		_set_roof(false)
		_set_walls("low")
	elif mode in ["front", "pool"]:
		_set_roof(true)
		_set_walls("full")


func _set_room(id: String) -> void:
	_cancel_action_click()
	_cancel_drag()
	_cancel_curtain_edit()
	select_object(null)
	_room = id
	world.set_room(id)
	_lighting.set_room(id)
	_update_device_presentation()
	hud.set_room_state(id)
	hud.set_curtains_available(id in ["all", "living"])
	if id == "all":
		camera_rig.set_room_view({})
		camera_rig.frame_bounds(world.get_home_bounds())
		return
	for room: Dictionary in world.get_rooms():
		if room.id == id:
			if camera_rig.get_view_mode() not in ["overview", "floor_plan", "walkthrough"]:
				camera_rig.set_view("overview")
			camera_rig.set_room_view(room)
			return


func _set_roof(value: bool) -> void:
	_cancel_action_click()
	_roof = value or camera_rig.is_walkthrough()
	world.set_roof_visible(_roof)
	_update_device_presentation()
	_lighting.request_reflection_refresh()
	hud.set_roof_state(_roof)


func _set_walls(value: String) -> void:
	_cancel_action_click()
	_walls = "full" if camera_rig.is_walkthrough() else value
	world.set_walls_mode(_walls)
	_update_device_presentation()
	_lighting.request_reflection_refresh()
	hud.set_walls_state(_walls)


func _input(event: InputEvent) -> void:
	if not _world_ready:
		return
	_observe_action_input(event)
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_cancel_action_click()
			if not _curtain_before.is_empty():
				_cancel_curtain_edit()
			elif _pointer_down:
				_cancel_drag()
			elif hud.dismiss_overlay():
				pass
			elif hud.has_modal_open():
				# Let the native/color/menu popup consume its own cancellation.
				return
			else:
				select_object(null)
			get_viewport().set_input_as_handled()
			return
		if _text_has_focus() or hud.has_modal_open():
			return
		# The window helper owns this standard Mac shortcut.
		if event.keycode == KEY_F and event.ctrl_pressed and event.meta_pressed:
			return
		if event.is_command_or_control_pressed() and event.keycode == KEY_S:
			if event.shift_pressed:
				hud.export_layout_dialog()
			else:
				save_layout()
			get_viewport().set_input_as_handled()
		elif event.is_command_or_control_pressed() and event.keycode == KEY_Z:
			if event.shift_pressed:
				redo()
			else:
				undo()
			get_viewport().set_input_as_handled()
		elif event.is_command_or_control_pressed() and event.keycode == KEY_O:
			hud.open_layout_dialog()
			get_viewport().set_input_as_handled()
		elif event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
			return
		elif event.keycode == KEY_TAB:
			hud.toggle_chrome()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F1:
			hud.toggle_help()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_3:
			set_edit_mode(not _editing)
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_EQUAL, KEY_PLUS, KEY_KP_ADD]:
			camera_rig.zoom_by_steps(1.0)
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			camera_rig.zoom_by_steps(-1.0)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_1:
			_set_view("overview")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_2:
			_set_view("walkthrough")
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F3:
			hud.toggle_performance()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F:
			focus_selection()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R and selected != null and _editing:
			rotate_selected(90.0 if event.shift_pressed else 15.0)
			get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed and _pointer_down:
			_finish_drag()
			get_viewport().set_input_as_handled()
			return
		if not event.pressed or not _editing or camera_rig.is_walkthrough() or _pointer_over_ui(event.position) or hud.has_modal_open() or Input.is_physical_key_pressed(KEY_SPACE) or event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
			return
		var hit := _pick_object(event.position)
		if hit == null:
			select_object(null)
		if hit != null:
			select_object(hit)
			_pointer_down = true
			_dragging = false
			_press_at = event.position
			_drag_before = hit.get_state()
			var point: Variant = _floor_point(event.position, hit.global_position.y)
			_grab_offset = hit.global_position - point if point is Vector3 else Vector3.ZERO
			camera_rig.set_interaction_locked(true)
			get_viewport().set_input_as_handled()
	if event is InputEventMouseMotion and _pointer_down and selected != null:
		if not _dragging and event.position.distance_to(_press_at) < 6.0:
			return
		_dragging = true
		var point: Variant = _floor_point(event.position, selected.global_position.y)
		if point is Vector3:
			var candidate: Vector3 = point + _grab_offset
			if event.shift_pressed:
				candidate.x = snappedf(candidate.x, 0.1)
				candidate.z = snappedf(candidate.z, 0.1)
			var valid := can_place(selected, candidate)
			selected.set_placement_valid(valid)
			if valid:
				selected.global_position = candidate
				_mirrors.request_refresh()
				hud.set_status("Release to place · Shift snaps to 10 cm · Esc cancels")
			else:
				hud.set_status("That position is occupied. Move away from the wall or furniture.")
		get_viewport().set_input_as_handled()


func _update_device_presentation() -> void:
	for controller in [_weather, _vegetation, _fixtures]:
		if controller != null:
			controller.set_room(_room)
	if _media != null:
		_media.set_presentation(_room, _walls, _roof)
	if _lighting != null and _lighting.has_method("set_presentation"):
		_lighting.set_presentation(_room, _walls, _roof)


func _cancel_action_click() -> void:
	_action_press = {}
	_action_moved = false
	if hud != null and hud.has_method("set_interaction_hint"):
		hud.set_interaction_hint("", Vector2.ZERO)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _observe_action_input(event: InputEvent) -> void:
	if event is InputEventGesture or (event is InputEventKey and event.pressed):
		_cancel_action_click()
	if event is InputEventMouseMotion and not _action_press.is_empty():
		if event.position.distance_to(_action_origin) >= 6.0 or event.shift_pressed or event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
			_action_moved = true
	if not event is InputEventMouseButton:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		if event.pressed:
			_cancel_action_click()
		return
	if event.pressed:
		_cancel_action_click()
		if not _window_focused or _pointer_over_ui(event.position) or hud.has_modal_open() or Input.is_physical_key_pressed(KEY_SPACE) or event.shift_pressed or event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
			return
		_action_press = _interactions.pick(camera_rig.get_camera(), event.position).duplicate()
		_action_origin = event.position
		return
	var pending := _action_press.duplicate()
	var moved: bool = _action_moved or _dragging or event.position.distance_to(_action_origin) >= 6.0
	_cancel_action_click()
	if pending.is_empty() or moved or not _window_focused or _pointer_over_ui(event.position) or hud.has_modal_open() or Input.is_physical_key_pressed(KEY_SPACE) or event.shift_pressed or event.alt_pressed or event.ctrl_pressed or event.meta_pressed:
		return
	var released: Dictionary = _interactions.pick(camera_rig.get_camera(), event.position)
	if released.get("id", "") == pending.id and released.get("kind", "") == pending.kind:
		_activate_scene_action(pending)


func _activate_scene_action(action: Dictionary) -> void:
	if action.is_empty():
		return
	_cancel_curtain_edit()
	if action.kind == "curtain":
		_set_curtain_opening(0.0 if world.get_curtain_opening() >= 0.5 else 1.0)
		hud.set_status("Curtain opening" if world.get_curtain_opening() > 0.5 else "Curtain closing")
		return
	var before := _get_environment_state()
	if action.kind == "light":
		var enabled: bool = not _lighting.is_light_on(action.id)
		_lighting.set_light_power(action.id, enabled, false)
		hud.set_status(str(action.label) + (" on" if enabled else " off"))
	elif action.kind == "media":
		_media.set_power(not _media.is_powered(), false)
		hud.set_status("TV and soundbar on" if _media.is_powered() else "TV and soundbar off")
	elif action.kind == "fixture":
		if not _fixtures.toggle(str(action.id)):
			return
		hud.set_status(_fixture_hint(str(action.id), str(action.label), true))
	_record_change("@environment", before, _get_environment_state())


func _process(delta: float) -> void:
	if _performance_recorder != null:
		_performance_recorder.set_sampling_paused(hud.has_modal_open())
	if not _world_ready or _interactions == null:
		return
	_hover_clock += delta
	if _hover_clock < 0.12:
		return
	_hover_clock = 0.0
	var point := get_viewport().get_mouse_position()
	var action: Dictionary = {}
	if _window_focused and not _pointer_down and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE) and not hud.has_modal_open() and not _pointer_over_ui(point):
		action = _interactions.pick(camera_rig.get_camera(), point)
	var text := ""
	if not action.is_empty():
		if action.kind == "curtain":
			text = "Close curtain" if world.get_curtain_opening() >= 0.5 else "Open curtain"
		elif action.kind == "media":
			text = "Turn TV and soundbar off" if _media.is_powered() else "Turn TV and soundbar on"
		elif action.kind == "fixture":
			text = _fixture_hint(str(action.id), str(action.label))
		else:
			text = ("Turn off " if _lighting.is_light_on(action.id) else "Turn on ") + str(action.label).to_lower()
	Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if not text.is_empty() else Input.CURSOR_ARROW)
	hud.set_interaction_hint(text, point)


func _fixture_hint(id: String, label: String, completed: bool = false) -> String:
	var active := _fixtures.is_active(id)
	if _fixtures.get_fixture_type(id) == "water":
		return (label + (" on" if active else " off")) if completed else (("Turn off " if active else "Turn on ") + label.to_lower())
	return (label + (" opening" if active else " closing")) if completed else (("Close " if active else "Open ") + label.to_lower())


func _pointer_over_ui(position: Vector2 = Vector2.INF) -> bool:
	if position.is_finite():
		return hud.is_pointer_over_ui(position)
	var control: Control = get_viewport().gui_get_hovered_control()
	while control != null:
		if control.mouse_filter == Control.MOUSE_FILTER_STOP:
			return true
		control = control.get_parent_control()
	return false


func _text_has_focus() -> bool:
	var control: Control = get_viewport().gui_get_focus_owner()
	return control is LineEdit or control is TextEdit or control is SpinBox or control is Slider


func _pick_object(screen_position: Vector2) -> HomeObject:
	var camera := camera_rig.get_camera()
	var origin := camera.project_ray_origin(screen_position)
	var query := PhysicsRayQueryParameters3D.create(origin, origin + camera.project_ray_normal(screen_position) * 200.0, 2 | 8)
	var excluded: Array[RID] = []
	# Invisible furniture from another isolated room must never steal the click.
	for attempt in world.get_objects().size() + 1:
		query.exclude = excluded
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.is_empty():
			return null
		var object: Object = hit.get("collider")
		if object is HomeObject and object.is_visible_in_tree():
			return object
		excluded.append(hit["rid"])
	return null


func _floor_point(screen_position: Vector2, height: float) -> Variant:
	var camera := camera_rig.get_camera()
	var plane := Plane(Vector3.UP, height)
	return plane.intersects_ray(camera.project_ray_origin(screen_position), camera.project_ray_normal(screen_position))


func can_place(object: HomeObject, candidate: Vector3) -> bool:
	if not candidate.is_finite():
		return false
	var target_transform := object.global_transform
	target_transform.origin = candidate
	var bounds: AABB = target_transform * object.local_bounds
	var home_bounds := world.get_home_bounds()
	if bounds.position.x < home_bounds.position.x - 0.1 or bounds.end.x > home_bounds.end.x + 0.1 or bounds.position.z < home_bounds.position.z - 0.1 or bounds.end.z > home_bounds.end.z + 0.1:
		return false
	for part: CollisionShape3D in object.collision_shapes:
		var query := PhysicsShapeQueryParameters3D.new()
		var shape := BoxShape3D.new()
		shape.size = (part.shape.size - Vector3.ONE * 0.02).max(Vector3.ONE * 0.003)
		query.shape = shape
		query.transform = target_transform * part.transform
		# Rugs belong beneath furniture and small lamps may rest on it.
		query.collision_mask = 1 | 2 if object.placement_blocker else 1
		query.exclude = [object.get_rid()]
		query.margin = 0.001
		if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return false
	return true


func select_object(object: HomeObject) -> void:
	if is_instance_valid(selected):
		selected.set_selected(false)
	selected = object
	if selected != null:
		selected.set_selected(true)
	hud.show_selection(selected)


func _finish_drag() -> void:
	if selected != null:
		selected.set_placement_valid(true)
		if _dragging:
			_record_change(selected.object_id, _drag_before, selected.get_state())
			hud.show_selection(selected)
	_pointer_down = false
	_dragging = false
	camera_rig.set_interaction_locked(false)


func _cancel_drag() -> void:
	if _pointer_down and selected != null and not _drag_before.is_empty():
		selected.apply_state(_drag_before)
		selected.set_placement_valid(true)
		_mirrors.request_refresh()
	_pointer_down = false
	_dragging = false
	if is_instance_valid(camera_rig):
		camera_rig.set_interaction_locked(false)


func rotate_selected(degrees: float) -> void:
	if selected == null:
		return
	var before := selected.get_state()
	selected.rotation.y += deg_to_rad(degrees)
	if not can_place(selected, selected.global_position):
		selected.apply_state(before)
		hud.set_status("There is not enough space to rotate here. Move the object first.")
		return
	_record_change(selected.object_id, before, selected.get_state())
	hud.show_selection(selected)


func tint_selected(color: Color) -> void:
	if selected == null:
		return
	var before := selected.get_state()
	selected.set_tint(color)
	_record_change(selected.object_id, before, selected.get_state())


func focus_selection() -> void:
	if selected != null:
		camera_rig.focus_point(selected.get_world_bounds().get_center(), maxf(2.0, selected.local_bounds.size.length() * 1.9))
	else:
		camera_rig.frame_bounds(world.get_home_bounds())


func reset_selected() -> void:
	if selected == null:
		return
	var before := selected.get_state()
	selected.apply_state(selected.original_state)
	_record_change(selected.object_id, before, selected.get_state())
	hud.show_selection(selected)


func _record_change(id: String, before: Dictionary, after: Dictionary) -> void:
	if before == after:
		return
	_lighting.request_reflection_refresh()
	_history.append({"id": id, "before": before.duplicate(true), "after": after.duplicate(true)})
	if _history.size() > 80:
		_history.pop_front()
	_redo.clear()
	_mark_dirty()


func undo() -> void:
	_cancel_drag()
	_cancel_curtain_edit()
	if _history.is_empty():
		return
	var command: Dictionary = _history.back()
	if command.id == "@environment":
		if not _apply_environment_state(command.before):
			return
		_history.pop_back()
		_redo.append(command)
		_mark_dirty()
		return
	_history.pop_back()
	var object: HomeObject = world.get_objects().get(command.id)
	if object != null:
		object.apply_state(command.before)
		_redo.append(command)
		select_object(object)
		_mark_dirty()


func redo() -> void:
	_cancel_drag()
	_cancel_curtain_edit()
	if _redo.is_empty():
		return
	var command: Dictionary = _redo.back()
	if command.id == "@environment":
		if not _apply_environment_state(command.after):
			return
		_redo.pop_back()
		_history.append(command)
		_mark_dirty()
		return
	_redo.pop_back()
	var object: HomeObject = world.get_objects().get(command.id)
	if object != null:
		object.apply_state(command.after)
		_history.append(command)
		select_object(object)
		_mark_dirty()


func _mark_dirty() -> void:
	_dirty = true
	_mirrors.request_refresh()
	hud.set_dirty(true)
	hud.set_history(not _history.is_empty(), not _redo.is_empty())
	if _allow_disk_save:
		_autosave.start()


func _autosave_due() -> void:
	# An edit completed just before a new drag must not end that gesture.
	if _pointer_down or not _curtain_before.is_empty() or hud.is_editing_curtain():
		_autosave.start()
		return
	save_layout()


func get_layout() -> Dictionary:
	var states: Array[Dictionary] = []
	for object: HomeObject in world.get_objects().values():
		states.append(object.get_state())
	return {"format": "home-godot-layout", "version": LayoutStore.FORMAT_VERSION, "source_commit": world.data.get("source_commit", ""), "objects": states, "environment": _get_environment_state()}


func save_layout() -> void:
	if not _world_ready or not _allow_disk_save:
		return
	_finish_curtain_edit()
	if _pointer_down:
		_finish_drag()
	var result := LayoutStore.write_layout(get_layout())
	if result.get("ok", false):
		_dirty = false
		hud.set_dirty(false)
		hud.set_status("Saved on this Mac.")
	else:
		hud.set_status(str(result.error), true)


func export_layout(path: String) -> void:
	_finish_curtain_edit()
	if _pointer_down:
		_finish_drag()
	var result := LayoutStore.write_layout(get_layout(), path)
	hud.set_status("Layout exported. You can open it on the other Mac." if result.get("ok", false) else str(result.error), not result.get("ok", false))


func import_layout(path: String) -> void:
	_cancel_drag()
	_cancel_curtain_edit()
	var result := LayoutStore.read_layout(path)
	if not result.get("ok", false):
		hud.set_status(str(result.error), true)
		return
	_apply_loaded_layout(result["layout"], true)


func _apply_loaded_layout(layout: Dictionary, is_import: bool) -> bool:
	var checked := LayoutStore.validate(layout)
	if not checked.get("ok", false):
		hud.set_status(str(checked.error), true)
		return false
	layout = checked.layout
	# Validate every identifier before mutation so incompatible files are atomic.
	for state: Dictionary in layout.objects:
		if not world.get_objects().has(state.id):
			hud.set_status("This layout includes furniture that is not available in this version. Nothing was changed.", true)
			return false
	for id: String in layout.environment.light_overrides:
		if not _lighting.has_light(id):
			hud.set_status("This layout includes a light that is not available in this version. Nothing was changed.", true)
			return false
	for id: String in layout.environment.fixture_states:
		if not _fixtures.has_fixture(id):
			hud.set_status("This layout includes a room fixture that is not available in this version. Nothing was changed.", true)
			return false
	# Test fixture clearance against the incoming furniture, while leaving the
	# current world untouched on rejection. The walking capsule remains physical.
	if not _apply_environment_state(layout.environment, true, layout.objects):
		return false
	_cancel_action_click()
	for state: Dictionary in layout.objects:
		var object: HomeObject = world.get_objects()[state.id]
		object.apply_state(state)
	_history.clear()
	_redo.clear()
	select_object(null)
	world.set_room(_room)
	hud.set_history(false, false)
	if is_import:
		_mark_dirty()
		hud.set_status("Layout opened.")
	else:
		hud.set_status("Your saved layout is ready.")
	return true


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_window_focused = false
		_set_effects_active(false)
		if _graphics != null:
			_graphics.set_app_active(false)
		if _performance_recorder != null:
			_performance_recorder.set_app_active(false)
		if _mirrors != null:
			_mirrors.set_app_active(false)
		_cancel_action_click()
		_cancel_drag()
		_cancel_curtain_edit()
		Engine.max_fps = 15
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_window_focused = true
		_set_effects_active(true)
		if _performance_recorder != null:
			_performance_recorder.set_app_active(true)
		if _mirrors != null:
			_mirrors.set_app_active(true)
		if _graphics != null:
			_graphics.set_app_active(true)
		else:
			Engine.max_fps = 60
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_cancel_action_click()
		_cancel_drag()
		_cancel_curtain_edit()
		if _dirty and _allow_disk_save:
			save_layout()
			if _dirty:
				return
		if _window_preferences != null:
			_window_preferences.save_preferences()
		if _graphics != null:
			_graphics.save_preferences()
		get_tree().quit()
