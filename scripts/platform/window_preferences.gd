class_name HomeWindowPreferences
extends Node
## Normal macOS fullscreen with a separate, small presentation preference.
## Layout files remain independent. --no-save/--no-restore apply here as well.

signal fullscreen_changed(enabled: bool)

const DEFAULT_PATH := "user://window.cfg"
const DEFAULT_SIZE := Vector2i(1440, 900)
const MINIMUM_SIZE := Vector2i(1000, 680)

var _window: Window
var _configured := false
var _allow_save := false
var _headless := false
var _path := DEFAULT_PATH
var _desired_fullscreen := true
var _windowed_size := DEFAULT_SIZE
var _windowed_position := Vector2i(-1, -1)
var _last_mode := Window.MODE_WINDOWED
var _save_timer: Timer
var _poll_elapsed := 0.0
var _explicit_windowed := false
var _applying_mode := false
var _applying_ui_scale := false


func configure(window: Window, allow_save: bool = true, allow_restore: bool = true, preferences_path: String = DEFAULT_PATH) -> void:
	_window = window
	_path = preferences_path
	_headless = DisplayServer.get_name() == "headless"
	var user_arguments := OS.get_cmdline_user_args()
	_allow_save = allow_save and not user_arguments.has("--no-save") and not _headless
	if allow_restore and not user_arguments.has("--no-restore"):
		_read_preferences()
	var arguments := OS.get_cmdline_args()
	_explicit_windowed = arguments.has("--windowed") or arguments.has("-w")
	if _explicit_windowed:
		_desired_fullscreen = false
	elif arguments.has("--fullscreen") or arguments.has("-f"):
		_desired_fullscreen = true
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.8
	_save_timer.timeout.connect(save_preferences)
	add_child(_save_timer)
	_configured = true
	_window.size_changed.connect(_window_state_changed)
	_update_ui_reference()
	# A headless test has no real window; never mutate its dummy display or write
	# personal settings while validating scene behavior. Canvas sizing is local
	# viewport state and follows the same production path in engine tests.
	if _headless:
		fullscreen_changed.emit(_desired_fullscreen)
		return
	_window.titlebar_changed.connect(_window_state_changed)
	call_deferred("_apply_initial_mode")


func _read_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(_path) != OK:
		return
	var fullscreen: Variant = config.get_value("window", "fullscreen", true)
	if fullscreen is bool:
		_desired_fullscreen = fullscreen
	var width: Variant = config.get_value("window", "width", DEFAULT_SIZE.x)
	var height: Variant = config.get_value("window", "height", DEFAULT_SIZE.y)
	if width is int and height is int and width >= MINIMUM_SIZE.x and height >= MINIMUM_SIZE.y and width <= 16384 and height <= 16384:
		_windowed_size = Vector2i(width, height)
	var x: Variant = config.get_value("window", "x", -1)
	var y: Variant = config.get_value("window", "y", -1)
	if x is int and y is int and absi(x) <= 65536 and absi(y) <= 65536:
		_windowed_position = Vector2i(x, y)


func _apply_initial_mode() -> void:
	if not _configured or _headless or not is_instance_valid(_window):
		return
	_applying_mode = true
	if _explicit_windowed:
		# Preview/CI command lines may also specify --resolution/--position.
		# Keep their geometry instead of silently restoring a personal setting.
		_window.mode = Window.MODE_WINDOWED
		_window.borderless = false
		_windowed_size = _window.size
		_windowed_position = _window.position
	else:
		_restore_windowed_geometry()
		_window.mode = Window.MODE_FULLSCREEN if _desired_fullscreen else Window.MODE_WINDOWED
	_last_mode = _window.mode
	_applying_mode = false
	fullscreen_changed.emit(is_fullscreen())


func is_fullscreen() -> bool:
	if _headless or not is_instance_valid(_window):
		return _desired_fullscreen
	return _window.mode in [Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]


func toggle_fullscreen() -> void:
	set_fullscreen(not is_fullscreen())


func set_fullscreen(enabled: bool) -> void:
	if not _configured:
		return
	_desired_fullscreen = enabled
	if _headless:
		fullscreen_changed.emit(enabled)
		return
	_applying_mode = true
	if enabled:
		if _window.mode == Window.MODE_WINDOWED:
			_windowed_size = _window.size
			_windowed_position = _window.position
		# MODE_FULLSCREEN creates a normal macOS Space and allows system controls.
		_window.mode = Window.MODE_FULLSCREEN
	else:
		_window.mode = Window.MODE_WINDOWED
		_window.borderless = false
		_restore_windowed_geometry()
	_last_mode = _window.mode
	_applying_mode = false
	fullscreen_changed.emit(is_fullscreen())
	_schedule_save()


func _restore_windowed_geometry() -> void:
	var screen := clampi(_window.current_screen, 0, maxi(0, DisplayServer.get_screen_count() - 1))
	var available := DisplayServer.screen_get_usable_rect(screen)
	if available.size.x <= 0 or available.size.y <= 0:
		available = Rect2i(Vector2i.ZERO, DEFAULT_SIZE)
	var minimum := Vector2i(mini(MINIMUM_SIZE.x, available.size.x), mini(MINIMUM_SIZE.y, available.size.y))
	_window.min_size = minimum
	_windowed_size = Vector2i(clampi(_windowed_size.x, minimum.x, available.size.x), clampi(_windowed_size.y, minimum.y, available.size.y))
	if _windowed_position == Vector2i(-1, -1):
		_windowed_position = available.position + (available.size - _windowed_size) / 2
	else:
		_windowed_position.x = clampi(_windowed_position.x, available.position.x, available.end.x - _windowed_size.x)
		_windowed_position.y = clampi(_windowed_position.y, available.position.y, available.end.y - _windowed_size.y)
	_window.size = _windowed_size
	_window.position = _windowed_position


func _input(event: InputEvent) -> void:
	if not _configured or not event is InputEventKey or not event.pressed or event.echo:
		return
	var code: Key = event.keycode if event.keycode != KEY_NONE else event.physical_keycode
	var native_shortcut: bool = code == KEY_F and event.ctrl_pressed and event.meta_pressed and not event.alt_pressed
	var standard_shortcut: bool = code == KEY_F11 and not event.ctrl_pressed and not event.meta_pressed and not event.alt_pressed
	if native_shortcut or standard_shortcut:
		toggle_fullscreen()
		get_viewport().set_input_as_handled()


func _window_state_changed() -> void:
	_update_ui_reference()
	if not _headless and not _applying_mode:
		call_deferred("_observe_window")


func _update_ui_reference() -> void:
	if _applying_ui_scale or not is_instance_valid(_window):
		return
	if _window.content_scale_mode != Window.CONTENT_SCALE_MODE_CANVAS_ITEMS or _window.size.x <= 0 or _window.size.y <= 0:
		return
	# The headless display starts with an unrenderable 64 px dummy. Tests that
	# exercise layout explicitly set a supported window size; scene-only tests
	# keep the project's original logical canvas instead of shrinking it to 64.
	if _headless and (_window.size.x < MINIMUM_SIZE.x or _window.size.y < MINIMUM_SIZE.y):
		return
	# The 1440 x 900 reference previously shrank every 13 px label to roughly
	# 9 px in a 1000 px-wide window. Let compact windows lay out at 1:1 instead.
	# Larger windows retain the original reference and HiDPI/fullscreen scaling;
	# controls, camera projection and input still use the same viewport space.
	var reference := Vector2i(mini(_window.size.x, DEFAULT_SIZE.x), mini(_window.size.y, DEFAULT_SIZE.y))
	if _window.content_scale_size == reference:
		return
	_applying_ui_scale = true
	_window.content_scale_size = reference
	_applying_ui_scale = false


func _process(delta: float) -> void:
	if not _configured or _headless:
		return
	# Also catches native green-button changes and window moves, whose signal
	# timing differs between display servers. Four inexpensive checks per second.
	_poll_elapsed += delta
	if _poll_elapsed >= 0.25:
		_poll_elapsed = 0.0
		_observe_window()


func _observe_window() -> void:
	if _headless or _applying_mode or not is_instance_valid(_window):
		return
	var mode := _window.mode
	if mode == Window.MODE_MINIMIZED:
		return
	var changed := false
	if mode != _last_mode:
		_last_mode = mode
		_desired_fullscreen = is_fullscreen()
		fullscreen_changed.emit(_desired_fullscreen)
		changed = true
	if mode == Window.MODE_WINDOWED and (_windowed_size != _window.size or _windowed_position != _window.position):
		_windowed_size = _window.size
		_windowed_position = _window.position
		changed = true
	if changed:
		_schedule_save()


func _schedule_save() -> void:
	if _allow_save and is_instance_valid(_save_timer):
		_save_timer.start()


func save_preferences() -> void:
	if not _configured or not _allow_save or _headless:
		return
	var config := ConfigFile.new()
	config.set_value("window", "fullscreen", _desired_fullscreen)
	config.set_value("window", "width", _windowed_size.x)
	config.set_value("window", "height", _windowed_size.y)
	config.set_value("window", "x", _windowed_position.x)
	config.set_value("window", "y", _windowed_position.y)
	var temporary := _path + ".tmp"
	if config.save(temporary) == OK:
		var error := DirAccess.rename_absolute(ProjectSettings.globalize_path(temporary), ProjectSettings.globalize_path(_path))
		if error != OK:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary))


func _exit_tree() -> void:
	if is_instance_valid(_window):
		if _window.size_changed.is_connected(_window_state_changed):
			_window.size_changed.disconnect(_window_state_changed)
		if _window.titlebar_changed.is_connected(_window_state_changed):
			_window.titlebar_changed.disconnect(_window_state_changed)
