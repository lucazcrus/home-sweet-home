class_name HomeCameraRig
extends Node3D
## Shared desktop navigation. All world coordinates are in metres, with Y up.
## Pointer gestures are accepted only after the HUD. Keyboard navigation tracks
## accepted events instead of polling global key state after dialogs/focus changes.

signal mode_changed(mode: String)
signal walkthrough_unavailable(message: String)

const EYE_HEIGHT := 1.65
const MIN_DISTANCE := 0.45
const MAX_DISTANCE := 85.0
const DRAG_THRESHOLD := 6.0
const DEFAULT_EYE := Vector3(7.1, EYE_HEIGHT, 19.1)
const DEFAULT_LOOK := Vector3(8.1, 1.25, 15.3)
const WALKING_STARTS := {
	"living": Vector3(6.8, EYE_HEIGHT, 19.0),
	"kitchen": Vector3(5.8, EYE_HEIGHT, 13.8),
	"facade": Vector3(1.0, EYE_HEIGHT, 23.8),
}

@export var orbit_sensitivity := 0.006
@export var look_sensitivity := 0.0035
@export var damping := 13.0
@export var walking_speed := 2.1

var _camera: Camera3D
var _walker: CharacterBody3D
var _walker_shape: CollisionShape3D
var _focus := Vector3(5.0, 0.8, 10.0)
var _goal_focus := Vector3(5.0, 0.8, 10.0)
var _yaw := 0.65
var _goal_yaw := 0.65
var _pitch := 0.72
var _goal_pitch := 0.72
var _distance := 33.0
var _goal_distance := 33.0
var _walk_yaw := 0.0
var _walk_pitch := 0.0
var _walk_goal_yaw := 0.0
var _walk_goal_pitch := 0.0
var _walk_goal_fov := 65.0
var _walkthrough := false
var _locked := false
var _drag_mode := ""
var _drag_button := 0
var _drag_origin := Vector2.ZERO
var _drag_started := false
var _view_mode := "overview"
var _room: Dictionary = {}
var _last_bounds := AABB(Vector3(-0.15, 0, -0.15), Vector3(10.3, 4.6, 25.5))
var _held_keys: Dictionary = {}
var _window_focused := true
var _modal_guard := Callable()
var _pointer_guard := Callable()

const NAVIGATION_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_Q, KEY_E, KEY_SHIFT, KEY_SPACE]


func _ready() -> void:
	_ensure_nodes()
	_apply_orbit()


func _ensure_nodes() -> void:
	if is_instance_valid(_camera):
		return
	_camera = get_node_or_null("Camera3D") as Camera3D
	if _camera == null:
		_camera = Camera3D.new()
		_camera.name = "Camera3D"
		add_child(_camera)
	_camera.current = true
	_camera.fov = 45.0
	_camera.near = 0.04
	_camera.far = 200.0
	_walker = CharacterBody3D.new()
	_walker.name = "WalkthroughBody"
	_walker.collision_layer = 4
	_walker.collision_mask = 3
	_walker.floor_snap_length = 0.22
	_walker.floor_max_angle = deg_to_rad(46.0)
	_walker.safe_margin = 0.005
	add_child(_walker)
	_walker_shape = CollisionShape3D.new()
	_walker_shape.name = "BodyShape"
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.21
	capsule.height = 1.60
	_walker_shape.shape = capsule
	_walker_shape.position.y = 0.81
	_walker_shape.disabled = true
	_walker.add_child(_walker_shape)


func get_camera() -> Camera3D:
	_ensure_nodes()
	return _camera


func is_walkthrough() -> bool:
	return _walkthrough


func get_view_mode() -> String:
	return _view_mode


func set_modal_guard(guard: Callable) -> void:
	# A dialog blocks the scene, but merely hovering a toolbar must not prevent
	# walking. The application supplies the HUD's current popup/dialog state.
	_modal_guard = guard


func set_pointer_guard(guard: Callable) -> void:
	# Some display servers propagate wheel/gesture events even through a STOP
	# Control. The HUD can provide explicit visible-panel hit testing as well.
	_pointer_guard = guard


func set_interaction_locked(value: bool) -> void:
	_locked = value
	if value:
		_held_keys.clear()
		_clear_drag()
		_goal_focus = _focus
		_goal_yaw = _yaw
		_goal_pitch = _pitch
		_goal_distance = _distance
		_walk_goal_yaw = _walk_yaw
		_walk_goal_pitch = _walk_pitch
		if is_instance_valid(_camera):
			_walk_goal_fov = _camera.fov


func frame_bounds(bounds: AABB, animate: bool = true) -> void:
	_ensure_nodes()
	_last_bounds = bounds
	if _walkthrough:
		return
	_goal_focus = bounds.get_center()
	var viewport_size := get_viewport().get_visible_rect().size
	var aspect := viewport_size.x / maxf(viewport_size.y, 1.0)
	if _view_mode == "floor_plan":
		_goal_focus.y = 0.0
		_goal_distance = maxf(bounds.size.x / maxf(aspect, 0.2), bounds.size.z) * 1.18
		_goal_yaw = 0.0
		_goal_pitch = deg_to_rad(89.8)
	else:
		var vertical_fov := deg_to_rad(_camera.fov)
		var horizontal_fov := 2.0 * atan(tan(vertical_fov * 0.5) * aspect)
		var narrow_fov := minf(vertical_fov, horizontal_fov)
		var radius := maxf(bounds.size.length() * 0.5, 0.5)
		_goal_distance = clampf(radius / sin(narrow_fov * 0.5) * 1.08, 2.0, MAX_DISTANCE)
		_goal_pitch = 0.76
	_goal_distance = clampf(_goal_distance, MIN_DISTANCE, MAX_DISTANCE)
	if not animate:
		_snap_orbit()


func focus_point(point: Vector3, distance: float = 5.0) -> void:
	_ensure_nodes()
	if _walkthrough:
		set_walkthrough(false)
	_goal_focus = point
	_goal_distance = clampf(distance, MIN_DISTANCE, MAX_DISTANCE)
	if _view_mode != "floor_plan":
		_goal_pitch = clampf(_goal_pitch, 0.15, 1.3)


func set_view(mode: String) -> void:
	_ensure_nodes()
	_held_keys.clear()
	_clear_drag()
	var next := mode.to_lower()
	match next:
		"3d", "overview": next = "overview"
		"planta", "plan", "floor plan", "floor_plan": next = "floor_plan"
		"frente", "front": next = "front"
		"piscina", "pool": next = "pool"
		"entrar", "walkthrough", "walk": next = "walkthrough"
		_: next = "overview"
	if next == "walkthrough":
		set_walkthrough(true)
		return
	if _walkthrough:
		set_walkthrough(false)
	_view_mode = next
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL if next == "floor_plan" else Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = 45.0
	match next:
		"front": _set_orbit_pose(Vector3(1.0, 1.9, 32.7), Vector3(5.0, 2.3, 19.6))
		"pool": _set_orbit_pose(Vector3(5.18, 2.55, 8.90), Vector3(2.55, 1.10, 6.0))
		_: frame_bounds(_last_bounds)
	mode_changed.emit(_view_mode)


func set_room_view(room: Dictionary) -> void:
	_held_keys.clear()
	_clear_drag()
	_room = room.duplicate(true)
	if _walkthrough:
		if not _enter_walk_room():
			_walkthrough_fallback()
		return
	var bounds: Dictionary = room.get("bounds", {})
	if bounds.is_empty():
		return
	var low := Vector3(float(bounds.get("x1", 0)), 0, float(bounds.get("z1", 0)))
	var high := Vector3(float(bounds.get("x2", 10)), float(room.get("height", 2.82)), float(bounds.get("z2", 20)))
	frame_bounds(AABB(low, high - low))


func set_walkthrough(enabled: bool) -> void:
	_ensure_nodes()
	if _walkthrough == enabled:
		return
	_walkthrough = enabled
	_held_keys.clear()
	_clear_drag()
	_walker.velocity = Vector3.ZERO
	_walker_shape.set_deferred("disabled", not enabled)
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	if enabled:
		_view_mode = "walkthrough"
		_walk_goal_fov = 65.0
		_camera.fov = _walk_goal_fov
		if not _enter_walk_room():
			_walkthrough_fallback()
			return
	else:
		_view_mode = "overview"
		_camera.fov = 45.0
		var point := _camera.global_position - _camera.global_basis.z * 4.0
		_set_orbit_pose(_camera.global_position, point)
		_snap_orbit()
	mode_changed.emit(_view_mode)


func _enter_walk_room() -> bool:
	# Photo/orbit camera positions can be outside the floor or inside furniture.
	# A walking start is validated independently against the actual physics world.
	var feet: Variant = _find_walk_spawn()
	if feet == null:
		return false
	var eye: Vector3 = feet + Vector3.UP * EYE_HEIGHT
	var look := _vector(_room.get("look", []), DEFAULT_LOOK)
	_walker.global_position = feet
	_walker.velocity = Vector3.ZERO
	var direction := (look - eye).normalized()
	_walk_yaw = atan2(-direction.x, -direction.z)
	_walk_pitch = asin(clampf(direction.y, -1.0, 1.0))
	_walk_goal_yaw = _walk_yaw
	_walk_goal_pitch = _walk_pitch
	_camera.global_position = eye
	_camera.global_rotation = Vector3(_walk_pitch, _walk_yaw, 0)
	return true


func _find_walk_spawn() -> Variant:
	var room_id := str(_room.get("id", "living"))
	var preferred := _vector(_room.get("inside", []), DEFAULT_EYE)
	if WALKING_STARTS.has(room_id):
		preferred = WALKING_STARTS[room_id]
	preferred = _vector(_room.get("walking_inside", []), preferred)
	var bounds: Dictionary = _room.get("bounds", {"x1": 6.35, "x2": 9.85, "z1": 12.75, "z2": 20.10})
	var margin := 0.26
	var x1 := float(bounds.get("x1", 0)) + margin
	var x2 := float(bounds.get("x2", 10)) - margin
	var z1 := float(bounds.get("z1", 0)) + margin
	var z2 := float(bounds.get("z2", 25)) - margin
	if x1 > x2 or z1 > z2:
		return null
	preferred.x = clampf(preferred.x, x1, x2)
	preferred.z = clampf(preferred.z, z1, z2)
	var candidates: Array[Vector3] = [preferred]
	# Try a close, free patch first, keeping the original composition when safe.
	for ring in range(1, 7):
		for spoke in range(16):
			var angle := float(spoke) * TAU / 16.0
			var candidate := preferred + Vector3(cos(angle), 0, sin(angle)) * float(ring) * 0.32
			if candidate.x >= x1 and candidate.x <= x2 and candidate.z >= z1 and candidate.z <= z2:
				candidates.append(candidate)
	# A rearranged room may have blocked every nearby start; search its floor.
	var nx := maxi(1, ceili((x2 - x1) / 0.38))
	var nz := maxi(1, ceili((z2 - z1) / 0.38))
	for ix in range(nx + 1):
		for iz in range(nz + 1):
			candidates.append(Vector3(lerpf(x1, x2, float(ix) / nx), preferred.y, lerpf(z1, z2, float(iz) / nz)))
	for candidate in candidates:
		var feet: Variant = _safe_walk_feet(candidate)
		if feet != null:
			return feet
	return null


func _safe_walk_feet(candidate: Vector3) -> Variant:
	var floor: Variant = _walk_floor(candidate)
	if floor == null:
		return null
	var feet: Vector3 = floor + Vector3.UP * 0.02
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = _walker_shape.shape
	query.transform = Transform3D(Basis.IDENTITY, feet + _walker_shape.position)
	query.collision_mask = 1 | 2
	query.exclude = [_walker.get_rid()]
	query.margin = 0.004
	if not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
		return null
	# Confirm support across the capsule, so a pool edge is not a valid spawn.
	for offset in [Vector3(0.17, 0, 0), Vector3(-0.17, 0, 0), Vector3(0, 0, 0.17), Vector3(0, 0, -0.17)]:
		var support: Variant = _walk_floor(candidate + offset)
		if support == null or absf(float(support.y) - float(floor.y)) > 0.12:
			return null
	return feet


func _walk_floor(point: Vector3) -> Variant:
	# This is a single-storey house. Reject counters, beds and the pool bottom;
	# future storeys can declare walking_floor_y without changing the algorithm.
	var floor_y := float(_room.get("walking_floor_y", 0.0))
	var from := Vector3(point.x, floor_y + 2.0, point.z)
	var to := Vector3(point.x, floor_y - 0.35, point.z)
	var query := PhysicsRayQueryParameters3D.create(from, to, 1 | 2)
	query.exclude = [_walker.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return null
	var position: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	if normal.y < 0.75 or position.y > floor_y + 0.35:
		return null
	return position


func _walkthrough_fallback() -> void:
	_walkthrough = false
	_view_mode = "overview"
	_walker.velocity = Vector3.ZERO
	_walker_shape.set_deferred("disabled", true)
	_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	_camera.fov = 45.0
	_clear_drag()
	frame_bounds(_last_bounds, false)
	mode_changed.emit(_view_mode)
	walkthrough_unavailable.emit("No clear walking space was found here. The overview is still available.")


func _set_orbit_pose(eye: Vector3, target: Vector3) -> void:
	var offset := eye - target
	_goal_focus = target
	_goal_distance = maxf(offset.length(), MIN_DISTANCE)
	_goal_yaw = atan2(offset.x, offset.z)
	_goal_pitch = asin(clampf(offset.y / _goal_distance, -1.0, 1.0))


func _snap_orbit() -> void:
	_focus = _goal_focus
	_yaw = _goal_yaw
	_pitch = _goal_pitch
	_distance = _goal_distance
	_apply_orbit()


func _apply_orbit() -> void:
	var offset := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch)) * _distance
	_camera.global_position = _focus + offset
	_camera.look_at(_focus, Vector3.UP)
	if _camera.projection == Camera3D.PROJECTION_ORTHOGONAL:
		_camera.size = _distance


func _process(delta: float) -> void:
	_ensure_nodes()
	var weight := 1.0 - exp(-damping * delta)
	if _walkthrough:
		_walk_yaw = lerp_angle(_walk_yaw, _walk_goal_yaw, weight)
		_walk_pitch = lerpf(_walk_pitch, _walk_goal_pitch, weight)
		_camera.fov = lerpf(_camera.fov, _walk_goal_fov, weight)
		_camera.global_position = _walker.global_position + Vector3.UP * EYE_HEIGHT
		_camera.global_rotation = Vector3(_walk_pitch, _walk_yaw, 0)
		return
	_focus = _focus.lerp(_goal_focus, weight)
	_yaw = lerp_angle(_yaw, _goal_yaw, weight)
	_pitch = lerpf(_pitch, _goal_pitch, weight)
	_distance = lerpf(_distance, _goal_distance, weight)
	_apply_orbit()


func _physics_process(delta: float) -> void:
	var available := not _locked and _window_focused and not _keyboard_has_focus() and not _modal_is_open()
	if not available:
		_held_keys.clear()
		_clear_drag()
	var x := float(_held(KEY_D) or _held(KEY_RIGHT)) - float(_held(KEY_A) or _held(KEY_LEFT))
	var z := float(_held(KEY_S) or _held(KEY_DOWN)) - float(_held(KEY_W) or _held(KEY_UP))
	var movement := Vector3(x, 0, z).normalized() if available else Vector3.ZERO
	var fast := 1.7 if _held(KEY_SHIFT) else 1.0
	if not _walkthrough:
		# The previous web app allowed WASD/arrows while exploring from above.
		# Keep that useful behavior; walking is the collision-aware eye-level mode.
		var speed := clampf(_goal_distance * 0.55, 2.0, 20.0) * fast
		_goal_focus += Basis(Vector3.UP, _yaw) * movement * speed * minf(delta, 0.1)
		if available and _view_mode != "floor_plan":
			_goal_yaw += (float(_held(KEY_Q)) - float(_held(KEY_E))) * 0.95 * minf(delta, 0.1)
		return
	if not is_instance_valid(_walker):
		return
	var direction := Basis(Vector3.UP, _walk_yaw) * movement
	_walker.velocity.x = direction.x * walking_speed * fast
	_walker.velocity.z = direction.z * walking_speed * fast
	if not _walker.is_on_floor():
		_walker.velocity.y -= 18.0 * delta
	else:
		_walker.velocity.y = -0.2
	_walker.move_and_slide()
	if _walker.global_position.y < -5.0:
		# Never repeat an unsafe respawn after a layout change or missing floor.
		if not _enter_walk_room():
			_walkthrough_fallback()


func _input(event: InputEvent) -> void:
	# Release events must be seen even when a popup or Control consumes them.
	# Otherwise releasing the mouse above an inspector can leave an orbit stuck.
	if event is InputEventMouseButton and not event.pressed and int(event.button_index) == _drag_button:
		_clear_drag()
	if not event is InputEventKey:
		return
	var code: Key = event.physical_keycode if event.physical_keycode in NAVIGATION_KEYS else event.keycode
	if code not in NAVIGATION_KEYS:
		return
	if not event.pressed:
		_held_keys.erase(code)
		return
	if event.echo:
		return
	if _locked or not _window_focused or _keyboard_has_focus() or _modal_is_open():
		_held_keys.erase(code)
		return
	# Command shortcuts and modified arrow actions belong to the application/UI.
	if event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
		_held_keys.erase(code)
		return
	_held_keys[code] = true
	if code not in [KEY_SHIFT, KEY_SPACE]:
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if _locked or not _window_focused or _modal_is_open():
		return
	if _pointer_guard.is_valid() and (event is InputEventMouse or event is InputEventGesture):
		if bool(_pointer_guard.call(event.position)):
			return
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			if not event.pressed:
				return
			_release_scene_focus()
			var amount := clampf(event.factor, 0.01, 8.0)
			if event.button_index in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
				var horizontal := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_LEFT else 1.0
				if _walkthrough:
					_look(Vector2(horizontal * amount * 18.0, 0))
				else:
					_pan(Vector2(horizontal * amount * 24.0, 0))
			elif event.shift_pressed or _held(KEY_SPACE):
				var vertical := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
				if _walkthrough:
					_look(Vector2(0, vertical * amount * 18.0))
				else:
					_pan(Vector2(0, vertical * amount * 24.0))
			else:
				zoom_by_steps(amount if event.button_index == MOUSE_BUTTON_WHEEL_UP else -amount)
			get_viewport().set_input_as_handled()
			return
		if event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE] and event.pressed:
			_release_scene_focus()
			_drag_button = int(event.button_index)
			_drag_origin = event.position
			_drag_started = false
			_drag_mode = "pan" if event.button_index == MOUSE_BUTTON_MIDDLE or _held(KEY_SPACE) or event.shift_pressed else "orbit"
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and not _drag_mode.is_empty():
		# Use the event mask as well as Input: imported/remote event sources can
		# deliver motion and release in the same frame, unlike a physical mouse.
		var drag_mask := 1 << (_drag_button - 1)
		if (int(event.button_mask) & drag_mask) == 0:
			_clear_drag()
			return
		var motion: Vector2 = event.relative
		if not _drag_started:
			# Scene actions use the same six logical pixels to distinguish a
			# click from a drag. A lamp click must not also nudge the camera.
			motion = event.position - _drag_origin
			if motion.length() < DRAG_THRESHOLD:
				get_viewport().set_input_as_handled()
				return
			_drag_started = true
		if _walkthrough:
			_look(motion)
		elif _drag_mode == "pan" or _held(KEY_SPACE) or _view_mode == "floor_plan":
			_pan(motion)
		else:
			_orbit(motion)
		get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture:
		_release_scene_focus()
		if is_finite(event.factor) and event.factor > 0.0:
			if _walkthrough:
				_walk_goal_fov = clampf(_walk_goal_fov / event.factor, 40.0, 80.0)
			else:
				_zoom(1.0 / event.factor)
		get_viewport().set_input_as_handled()
	elif event is InputEventPanGesture:
		_release_scene_focus()
		if not event.delta.is_finite():
			return
		if event.shift_pressed or _held(KEY_SPACE):
			if _walkthrough:
				_look(event.delta * 12.0)
			else:
				_pan(event.delta * 12.0)
		elif event.alt_pressed:
			if _walkthrough:
				_look(event.delta * 12.0)
			else:
				_orbit(event.delta * 12.0)
		elif absf(event.delta.x) > absf(event.delta.y) * 1.5:
			# Horizontal mouse wheels already pan/turn. Preserve that route for
			# a two-finger horizontal gesture, without zooming from minor drift.
			if _walkthrough:
				_look(Vector2(event.delta.x * 12.0, 0))
			else:
				_pan(Vector2(event.delta.x * 12.0, 0))
		else:
			# macOS high-resolution scrolling arrives as PanGesture, not always
			# wheel buttons. Match scroll-to-zoom on both input paths.
			zoom_by_steps(-clampf(event.delta.y, -12.0, 12.0) * 0.3)
		get_viewport().set_input_as_handled()


func _orbit(pixels: Vector2) -> void:
	if _view_mode == "floor_plan":
		_pan(pixels)
		return
	_goal_yaw -= pixels.x * orbit_sensitivity
	_goal_pitch = clampf(_goal_pitch + pixels.y * orbit_sensitivity, 0.04, 1.56)


func _pan(pixels: Vector2) -> void:
	var viewport_height := maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var span := _goal_distance if _view_mode == "floor_plan" else 2.0 * _goal_distance * tan(deg_to_rad(_camera.fov) * 0.5)
	var right := _camera.global_basis.x
	var up := _camera.global_basis.y
	_goal_focus += (-right * pixels.x + up * pixels.y) * span / viewport_height


func _look(pixels: Vector2) -> void:
	_walk_goal_yaw -= pixels.x * look_sensitivity
	_walk_goal_pitch = clampf(_walk_goal_pitch - pixels.y * look_sensitivity, deg_to_rad(-82), deg_to_rad(82))


func zoom_by_steps(steps: float) -> void:
	if not is_finite(steps) or _locked or _modal_is_open():
		return
	_ensure_nodes()
	if _walkthrough:
		_walk_goal_fov = clampf(_walk_goal_fov - steps * 4.0, 40.0, 80.0)
	else:
		_zoom(pow(0.82, clampf(steps, -20.0, 20.0)))


func _zoom(factor: float) -> void:
	if is_finite(factor) and factor > 0.0:
		_goal_distance = clampf(_goal_distance * factor, MIN_DISTANCE, MAX_DISTANCE)


func _keyboard_has_focus() -> bool:
	var focused := get_viewport().gui_get_focus_owner()
	# Sliders and spin boxes need their arrow keys. Clicking the 3D view returns
	# that focus explicitly, so a previously edited field cannot disable zoom.
	return focused is LineEdit or focused is TextEdit or focused is SpinBox or focused is Range or focused is OptionButton


func _release_scene_focus() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null:
		focused.release_focus()


func _modal_is_open() -> bool:
	return _modal_guard.is_valid() and bool(_modal_guard.call())


func _held(code: Key) -> bool:
	return _held_keys.has(code)


func _key(code: Key) -> bool:
	# Kept for existing callers; logical keys are accepted on keyboard layouts
	# and synthetic events that do not provide a physical_keycode.
	return _held(code) or Input.is_physical_key_pressed(code) or Input.is_key_pressed(code)


func _clear_drag() -> void:
	_drag_mode = ""
	_drag_button = 0
	_drag_started = false


func reset_navigation_input() -> void:
	_held_keys.clear()
	_clear_drag()
	_goal_focus = _focus
	_goal_yaw = _yaw
	_goal_pitch = _pitch
	_goal_distance = _distance
	_walk_goal_yaw = _walk_yaw
	_walk_goal_pitch = _walk_pitch
	if is_instance_valid(_camera):
		_walk_goal_fov = _camera.fov
	if is_instance_valid(_walker):
		_walker.velocity.x = 0.0
		_walker.velocity.z = 0.0


func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_FOCUS_OUT]:
		_window_focused = false
		_locked = false
		reset_navigation_input()
	elif what in [NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_FOCUS_IN]:
		_window_focused = true


func _vector(value: Variant, fallback: Vector3) -> Vector3:
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return fallback
