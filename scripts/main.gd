extends Node3D
## Coordinates the world, input, UI and persistence without owning asset geometry.

const WorldScript = preload("res://scripts/world/world_builder.gd")
const LayoutStore = preload("res://scripts/storage/layout_store.gd")

@onready var camera_rig: HomeCameraRig = $CameraRig
@onready var hud: CanvasLayer = $Interface

var world: HomeWorld
var selected: HomeObject
var _sun: DirectionalLight3D
var _environment: Environment
var _night_lights: Array[OmniLight3D] = []
var _night := false
var _light_tween: Tween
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
	_create_living_lamp()
	hud.setup(world.get_rooms())
	_connect_hud()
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
			hud.set_status("Your home is ready. Select a piece of furniture to make it yours.")
	else:
		hud.set_status("Your home is ready.")


func _connect_hud() -> void:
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


func _create_lighting() -> void:
	var world_environment := WorldEnvironment.new()
	world_environment.name = "Atmosphere"
	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = Color("172222")
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color("c7d6df")
	_environment.ambient_light_energy = 0.34
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	_environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("7398b0")
	sky_material.sky_horizon_color = Color("d5d9d0")
	sky_material.ground_bottom_color = Color("63706b")
	sky_material.ground_horizon_color = Color("d5d9d0")
	sky.sky_material = sky_material
	_environment.sky = sky
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		_environment.ssao_enabled = true
		_environment.ssao_radius = 0.45
		_environment.ssao_intensity = 1.1
	world_environment.environment = _environment
	add_child(world_environment)
	_sun = DirectionalLight3D.new()
	_sun.name = "Sunlight"
	_sun.rotation_degrees = Vector3(-52, -30, 0)
	_sun.light_color = Color("fff1d6")
	_sun.light_energy = 0.82
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = 70.0
	_sun.shadow_bias = 0.025
	add_child(_sun)
	for point in [Vector3(8.05, 2.40, 14.60), Vector3(4.3, 2.4, 11.6), Vector3(8.3, 2.45, 3.2), Vector3(5.1, 2.45, 1.8), Vector3(8.4, 2.45, 9.2)]:
		var lamp := OmniLight3D.new()
		lamp.position = point
		lamp.light_color = Color("ffd1a0")
		lamp.light_energy = 0.0
		lamp.omni_range = 5.5
		# Only the living-room pendant adds local shadow work; other rooms keep
		# the lightweight baseline lights until they receive their own art pass.
		lamp.shadow_enabled = _night_lights.is_empty()
		add_child(lamp)
		_night_lights.append(lamp)


func _create_living_lamp() -> void:
	var lamp_object: HomeObject = world.get_objects().get("living-lamp")
	if lamp_object == null:
		return
	var bulb := OmniLight3D.new()
	bulb.name = "WarmBulb"
	bulb.position.y = 0.22
	bulb.light_color = Color("ffd3a3")
	bulb.light_energy = 0.0
	bulb.omni_range = 2.3
	bulb.shadow_enabled = false
	lamp_object.add_child(bulb)
	_night_lights.append(bulb)


func set_night(enabled: bool, record_history: bool = true, immediate: bool = false) -> void:
	if record_history:
		_cancel_curtain_edit()
	var before := _get_environment_state() if record_history else {}
	_night = enabled
	if _light_tween != null:
		_light_tween.kill()
	_light_tween = create_tween().set_parallel(true)
	_light_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var duration := 0.0 if immediate else 0.7
	_light_tween.tween_property(_sun, "light_energy", 0.08 if enabled else 0.82, duration)
	_light_tween.tween_property(_sun, "light_color", Color("99b5df") if enabled else Color("fff1d6"), duration)
	_light_tween.tween_property(_environment, "ambient_light_energy", 0.14 if enabled else 0.34, duration)
	_light_tween.tween_property(_environment, "background_color", Color("10181f") if enabled else Color("172222"), duration)
	for light in _night_lights:
		_light_tween.tween_property(light, "light_energy", 1.15 if enabled else 0.0, duration)
	hud.set_night_state(enabled)
	if record_history:
		_record_change("@environment", before, _get_environment_state())


func _set_office_door_open(value: bool) -> void:
	_cancel_curtain_edit()
	var before := _get_environment_state()
	world.set_office_door_open(value)
	hud.set_office_door_state(value)
	_record_change("@environment", before, _get_environment_state())


func _get_environment_state() -> Dictionary:
	return {"curtain_opening": world.get_curtain_opening(), "night": _night, "office_door_open": world.is_office_door_open()}


func _apply_environment_state(state: Dictionary, immediate: bool = true) -> void:
	world.set_curtain_opening(float(state.get("curtain_opening", 0.72)), immediate)
	set_night(bool(state.get("night", false)), false, immediate)
	world.set_office_door_open(bool(state.get("office_door_open", false)))
	hud.set_curtain_opening(world.get_curtain_opening())
	hud.set_office_door_state(world.is_office_door_open())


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
	_cancel_drag()
	_cancel_curtain_edit()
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
	_cancel_drag()
	_cancel_curtain_edit()
	select_object(null)
	_room = id
	world.set_room(id)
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
	_roof = value or camera_rig.is_walkthrough()
	world.set_roof_visible(_roof)
	hud.set_roof_state(_roof)


func _set_walls(value: String) -> void:
	_walls = "full" if camera_rig.is_walkthrough() else value
	world.set_walls_mode(_walls)
	hud.set_walls_state(_walls)


func _input(event: InputEvent) -> void:
	if not _world_ready:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			if not _curtain_before.is_empty():
				_cancel_curtain_edit()
			elif _pointer_down:
				_cancel_drag()
			else:
				select_object(null)
			get_viewport().set_input_as_handled()
			return
		if _text_has_focus():
			return
		if event.is_command_or_control_pressed() and event.keycode == KEY_S:
			save_layout()
			get_viewport().set_input_as_handled()
		elif event.is_command_or_control_pressed() and event.keycode == KEY_Z:
			if event.shift_pressed:
				redo()
			else:
				undo()
			get_viewport().set_input_as_handled()
		elif event.keycode in [KEY_EQUAL, KEY_KP_ADD]:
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
		elif event.keycode == KEY_R and selected != null:
			rotate_selected(90.0 if event.shift_pressed else 15.0)
			get_viewport().set_input_as_handled()
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if not event.pressed and _pointer_down:
			_finish_drag()
			get_viewport().set_input_as_handled()
			return
		if not event.pressed or _pointer_over_ui() or Input.is_physical_key_pressed(KEY_SPACE):
			return
		var hit := _pick_object(event.position)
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
				hud.set_status("Release to place · Shift snaps to 10 cm · Esc cancels")
			else:
				hud.set_status("That position is occupied. Move away from the wall or furniture.")
		get_viewport().set_input_as_handled()


func _pointer_over_ui() -> bool:
	var control: Control = get_viewport().gui_get_hovered_control()
	while control != null:
		if control.mouse_filter == Control.MOUSE_FILTER_STOP:
			return true
		control = control.get_parent_control()
	return false


func _text_has_focus() -> bool:
	var control: Control = get_viewport().gui_get_focus_owner()
	return control is LineEdit or control is TextEdit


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
	var command: Dictionary = _history.pop_back()
	if command.id == "@environment":
		_apply_environment_state(command.before)
		_redo.append(command)
		_mark_dirty()
		return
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
	var command: Dictionary = _redo.pop_back()
	if command.id == "@environment":
		_apply_environment_state(command.after)
		_history.append(command)
		_mark_dirty()
		return
	var object: HomeObject = world.get_objects().get(command.id)
	if object != null:
		object.apply_state(command.after)
		_history.append(command)
		select_object(object)
		_mark_dirty()


func _mark_dirty() -> void:
	_dirty = true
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
		hud.set_status("Saved on this Mac. Export your layout to use it on another Mac.")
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
	for state: Dictionary in layout.objects:
		var object: HomeObject = world.get_objects()[state.id]
		object.apply_state(state)
	_apply_environment_state(layout.environment)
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
		_cancel_drag()
		_cancel_curtain_edit()
		Engine.max_fps = 15
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		Engine.max_fps = 60
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_cancel_drag()
		_cancel_curtain_edit()
		if _dirty and _allow_disk_save:
			save_layout()
			if _dirty:
				return
		get_tree().quit()
