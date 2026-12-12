class_name HomeHUD
extends CanvasLayer
## A desktop shell around the scene. Only visible panels intercept mouse input.

signal view_requested(mode: String)
signal zoom_requested(steps: float)
signal room_requested(id: String)
signal night_changed(enabled: bool)
signal roof_changed(visible: bool)
signal walls_changed(mode: String)
signal office_door_changed(open: bool)
signal curtain_edit_started
signal curtain_opening_preview(amount: float)
signal curtain_opening_requested(amount: float)
signal save_requested
signal import_requested(path: String)
signal export_requested(path: String)
signal undo_requested
signal redo_requested
signal rotate_requested(degrees: float)
signal tint_requested(color: Color)
signal focus_requested
signal reset_requested

const INK := Color("29343e")
const MUTED := Color("71808d")
const ACCENT := Color("166df1")
const SURFACE := Color(0.97, 0.98, 0.99, 0.95)
const EDGE := Color(0.35, 0.43, 0.50, 0.18)

var _root: Control
var _room_picker: OptionButton
var _walls_picker: OptionButton
var _roof: Button
var _day: Button
var _night: Button
var _office_door: Button
var _curtain_slider: HSlider
var _curtain_percentage: Label
var _curtain_closed: Button
var _curtain_open: Button
var _curtain_commit_timer: Timer
var _curtain_dragging := false
var _curtain_editing := false
var _curtain_cancelled_until_release := false
var _curtain_cancelled_value := 0.72
var _save: Button
var _undo: Button
var _redo: Button
var _views: Dictionary = {}
var _inspector: PanelContainer
var _object_title: Label
var _object_position: Label
var _object_size: Label
var _tint: ColorPickerButton
var _status: Label
var _performance: PanelContainer
var _performance_text: Label
var _import_dialog: FileDialog
var _export_dialog: FileDialog
var _selected: Node3D
var _changing_ui := false
var _perf_time := 0.0
var _selection_time := 0.0
var _frame_times: Array[float] = []


func _ready() -> void:
	layer = 20
	_build()
	set_history(false, false)


func _build() -> void:
	_root = Control.new()
	_root.name = "HUD"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = _make_theme()
	_build_header()
	_build_navigation()
	_build_appearance()
	_build_inspector()
	_build_footer()
	_build_performance()
	_build_dialogs()


func _make_theme() -> Theme:
	var theme := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["SF Pro Text", "Inter", "Helvetica Neue", "Noto Sans"])
	theme.default_font = font
	theme.default_font_size = 13
	theme.set_color("font_color", "Label", INK)
	for type in ["Button", "OptionButton", "ColorPickerButton"]:
		theme.set_stylebox("normal", type, _button_style(Color("edf1f4")))
		theme.set_stylebox("hover", type, _button_style(Color("e1ebfa")))
		theme.set_stylebox("pressed", type, _button_style(Color("d4e5ff")))
		theme.set_stylebox("disabled", type, _button_style(Color("f2f3f5")))
		theme.set_stylebox("focus", type, _focus_style())
		theme.set_color("font_color", type, INK)
		theme.set_color("font_hover_color", type, INK)
		theme.set_color("font_pressed_color", type, ACCENT)
		theme.set_color("font_disabled_color", type, Color("a9b2ba"))
	theme.set_constant("separation", "HBoxContainer", 8)
	theme.set_constant("separation", "VBoxContainer", 10)
	theme.set_constant("outline_size", "Label", 0)
	return theme


func _button_style(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(9)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style


func _focus_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = ACCENT
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	return style


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = SURFACE
	style.set_corner_radius_all(12)
	style.border_color = EDGE
	style.set_border_width_all(1)
	style.content_margin_left = 15
	style.content_margin_right = 15
	style.content_margin_top = 13
	style.content_margin_bottom = 13
	style.shadow_color = Color(0.02, 0.05, 0.09, 0.13)
	style.shadow_size = 10
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _build_header() -> void:
	var panel := _panel()
	_root.add_child(panel)
	_pin(panel, 0, 0, 1, 0, 22, 18, -22, 91)
	var row := _row()
	panel.add_child(row)
	var identity := _column()
	identity.add_theme_constant_override("separation", 3)
	row.add_child(identity)
	var wordmark := _label("HOME", 19, INK)
	identity.add_child(wordmark)
	identity.add_child(_label("Your place to explore", 12, MUTED))
	row.add_child(_spacer())
	_undo = _button("Undo", func(): undo_requested.emit())
	_undo.tooltip_text = "Undo the last layout edit · Cmd/Ctrl + Z"
	row.add_child(_undo)
	_redo = _button("Redo", func(): redo_requested.emit())
	_redo.tooltip_text = "Redo the last edit · Cmd/Ctrl + Shift + Z"
	row.add_child(_redo)
	row.add_child(_separator())
	row.add_child(_button("Open layout", func(): _import_dialog.popup_centered_ratio(0.65)))
	row.add_child(_button("Export", func(): _export_dialog.popup_centered_ratio(0.65)))
	_save = _button("Save", func(): save_requested.emit())
	_save.custom_minimum_size.x = 88
	_save.add_theme_stylebox_override("normal", _button_style(ACCENT))
	_save.add_theme_stylebox_override("hover", _button_style(ACCENT.lightened(0.1)))
	_save.add_theme_stylebox_override("pressed", _button_style(ACCENT.darkened(0.1)))
	_save.add_theme_color_override("font_color", Color.WHITE)
	_save.add_theme_color_override("font_hover_color", Color.WHITE)
	_save.add_theme_color_override("font_pressed_color", Color.WHITE)
	_save.tooltip_text = "Save this layout on this Mac · Cmd/Ctrl + S"
	row.add_child(_save)


func _build_navigation() -> void:
	var panel := _panel()
	_root.add_child(panel)
	_pin(panel, 0, 0, 1, 0, 22, 103, -22, 158)
	var row := _row()
	panel.add_child(row)
	row.add_child(_label("SPACE", 10, MUTED))
	_room_picker = OptionButton.new()
	_room_picker.custom_minimum_size.x = 208
	_room_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_picker.item_selected.connect(func(index: int): room_requested.emit(str(_room_picker.get_item_metadata(index))))
	row.add_child(_room_picker)
	row.add_child(_separator())
	var group := ButtonGroup.new()
	for item in [["overview", "Overview"], ["floor_plan", "Floor plan"], ["walkthrough", "Walk"], ["front", "Front"], ["pool", "Pool"]]:
		var mode: String = item[0]
		var button := _button(item[1], func(): view_requested.emit(mode))
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(mode == "overview")
		row.add_child(button)
		_views[mode] = button
	row.add_child(_separator())
	var zoom_out := _button("−", func(): zoom_requested.emit(-1.0))
	zoom_out.tooltip_text = "Zoom out · scroll down or press -"
	zoom_out.custom_minimum_size.x = 40
	row.add_child(zoom_out)
	var zoom_in := _button("+", func(): zoom_requested.emit(1.0))
	zoom_in.tooltip_text = "Zoom in · scroll up or press +"
	zoom_in.custom_minimum_size.x = 40
	row.add_child(zoom_in)
	setup([])


func _build_appearance() -> void:
	var panel := _panel()
	panel.name = "SceneControls"
	_root.add_child(panel)
	_pin(panel, 0, 0, 0, 0, 22, 170, 692, 280)
	var column := _column()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var row := _row()
	column.add_child(row)
	var light_group := ButtonGroup.new()
	_day = _button("Day", func(): night_changed.emit(false))
	_night = _button("Night", func(): night_changed.emit(true))
	for button in [_day, _night]:
		button.toggle_mode = true
		button.button_group = light_group
		row.add_child(button)
	_day.set_pressed_no_signal(true)
	row.add_child(_separator())
	_roof = _button("Roof", func(): roof_changed.emit(_roof.button_pressed))
	_roof.toggle_mode = true
	_roof.tooltip_text = "Show the roof and interior ceilings"
	row.add_child(_roof)
	_walls_picker = OptionButton.new()
	for item in [["Low walls", "low"], ["Full walls", "full"], ["Hide walls", "hidden"]]:
		_walls_picker.add_item(item[0])
		_walls_picker.set_item_metadata(_walls_picker.item_count - 1, item[1])
	_walls_picker.item_selected.connect(func(index: int): walls_changed.emit(str(_walls_picker.get_item_metadata(index))))
	row.add_child(_walls_picker)
	_office_door = _button("Office door", func(): office_door_changed.emit(_office_door.button_pressed))
	_office_door.toggle_mode = true
	_office_door.tooltip_text = "Open or close the office's hidden door"
	row.add_child(_office_door)
	row.add_child(_button("Stats", toggle_performance))
	column.add_child(HSeparator.new())
	var curtains := _row()
	column.add_child(curtains)
	curtains.add_child(_label("Curtains", 12, INK))
	_curtain_closed = _button("Closed", func(): _request_curtain_opening(0.0))
	curtains.add_child(_curtain_closed)
	_curtain_slider = HSlider.new()
	_curtain_slider.name = "CurtainOpening"
	_curtain_slider.min_value = 0.0
	_curtain_slider.max_value = 1.0
	_curtain_slider.step = 0.01
	_curtain_slider.value = 0.72
	_curtain_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_curtain_slider.custom_minimum_size = Vector2(120, 24)
	_curtain_slider.tooltip_text = "Open or gather the living room's linen curtains"
	_curtain_slider.value_changed.connect(_preview_curtain_opening)
	_curtain_slider.drag_started.connect(func(): _curtain_dragging = true)
	_curtain_slider.drag_ended.connect(_end_curtain_drag)
	curtains.add_child(_curtain_slider)
	_curtain_open = _button("Open", func(): _request_curtain_opening(1.0))
	curtains.add_child(_curtain_open)
	_curtain_percentage = _label("72%", 11, MUTED)
	_curtain_percentage.custom_minimum_size.x = 38
	_curtain_percentage.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	curtains.add_child(_curtain_percentage)
	_curtain_commit_timer = Timer.new()
	_curtain_commit_timer.one_shot = true
	_curtain_commit_timer.wait_time = 0.2
	_curtain_commit_timer.timeout.connect(func():
		if not _curtain_dragging:
			_finish_curtain_edit())
	add_child(_curtain_commit_timer)


func _build_inspector() -> void:
	_inspector = _panel()
	_root.add_child(_inspector)
	_pin(_inspector, 1, 0, 1, 1, -302, 236, -22, -88)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.add_child(scroll)
	var column := _column()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(column)
	column.add_child(_label("SELECTED OBJECT", 10, MUTED))
	_object_title = _label("", 17, INK)
	_object_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_object_title.custom_minimum_size.x = 220
	column.add_child(_object_title)
	_object_position = _label("", 12, MUTED)
	column.add_child(_object_position)
	_object_size = _label("", 11, MUTED)
	column.add_child(_object_size)
	column.add_child(HSeparator.new())
	var tint_row := _row()
	column.add_child(tint_row)
	tint_row.add_child(_label("Color", 13, INK))
	tint_row.add_child(_spacer())
	_tint = ColorPickerButton.new()
	_tint.custom_minimum_size = Vector2(64, 30)
	_tint.tooltip_text = "Change this object's tint"
	_tint.color_changed.connect(func(color: Color):
		if not _changing_ui:
			tint_requested.emit(color))
	tint_row.add_child(_tint)
	_tint.get_picker().edit_alpha = false
	var swatches := _row()
	swatches.add_theme_constant_override("separation", 7)
	column.add_child(swatches)
	for hex in ["e5dccb", "b26a46", "747f6f", "b58b5f", "394c59", "303330"]:
		var color := Color(hex)
		var swatch := _button("", func(): tint_requested.emit(color))
		swatch.custom_minimum_size = Vector2(34, 25)
		swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.tooltip_text = "#" + hex
		swatch.add_theme_stylebox_override("normal", _button_style(color))
		swatch.add_theme_stylebox_override("hover", _button_style(color.lightened(0.15)))
		swatches.add_child(swatch)
	var rotation_row := _row()
	column.add_child(rotation_row)
	var rotate_left := _button("−15°", func(): rotate_requested.emit(-15.0))
	var rotate_right := _button("+15°", func(): rotate_requested.emit(15.0))
	rotate_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rotate_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rotation_row.add_child(rotate_left)
	rotation_row.add_child(rotate_right)
	var focus := _button("Focus object", func(): focus_requested.emit())
	focus.tooltip_text = "Move the camera closer · F"
	column.add_child(focus)
	column.add_child(_button("Reset object", func(): reset_requested.emit()))
	column.add_child(_label("Drag to move · Shift for 10 cm snap", 11, MUTED))
	_inspector.hide()


func _build_footer() -> void:
	var panel := _panel()
	_root.add_child(panel)
	_pin(panel, 0, 1, 1, 1, 22, -72, -22, -18)
	var row := _row()
	panel.add_child(row)
	_status = _label("Explore your home", 12, ACCENT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 200
	row.add_child(_status)
	var hints := _label("Drag to orbit   ·   Space + drag to pan   ·   Scroll or +/- to zoom   ·   2 to walk", 11, MUTED)
	hints.name = "ControlHints"
	row.add_child(hints)


func _build_performance() -> void:
	_performance = _panel()
	_root.add_child(_performance)
	_pin(_performance, 0, 1, 0, 1, 22, -220, 405, -86)
	var column := _column()
	_performance.add_child(column)
	column.add_child(_label("PERFORMANCE  /  F3 TO HIDE", 10, ACCENT))
	_performance_text = _label("Collecting a sample…", 12, INK)
	column.add_child(_performance_text)
	column.add_child(_label("Frame timings are CPU-side; GPU time is not measured.", 10, MUTED))
	_performance.hide()


func _build_dialogs() -> void:
	_import_dialog = FileDialog.new()
	_import_dialog.title = "Open a Home layout"
	_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.filters = PackedStringArray(["*.json ; Home layout"])
	_import_dialog.use_native_dialog = true
	_import_dialog.file_selected.connect(func(path: String): import_requested.emit(path))
	_root.add_child(_import_dialog)
	_export_dialog = FileDialog.new()
	_export_dialog.title = "Export Home layout"
	_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.filters = PackedStringArray(["*.json ; Home layout"])
	_export_dialog.current_file = "home-layout.json"
	_export_dialog.use_native_dialog = true
	_export_dialog.file_selected.connect(func(path: String): export_requested.emit(path))
	_root.add_child(_export_dialog)


func setup(rooms: Array) -> void:
	if _room_picker == null:
		return
	_room_picker.clear()
	_room_picker.add_item("Entire home")
	_room_picker.set_item_metadata(0, "all")
	for room in rooms:
		if room is Dictionary:
			_room_picker.add_item(str(room.get("label", room.get("id", "Room"))))
			_room_picker.set_item_metadata(_room_picker.item_count - 1, str(room.get("id", "all")))


func show_selection(object: Node3D) -> void:
	_selected = object
	if _inspector == null:
		return
	_inspector.visible = is_instance_valid(object)
	if not is_instance_valid(object):
		return
	_object_title.text = str(object.get("display_name"))
	_update_selection_details()
	_changing_ui = true
	var value: Variant = object.get("tint_override")
	if value is Color:
		_tint.color = value
	elif value is String and not value.is_empty():
		_tint.color = Color.from_string(value, Color("e5dccb"))
	else:
		_tint.color = Color("e5dccb")
	_changing_ui = false


func _update_selection_details() -> void:
	if not is_instance_valid(_selected):
		return
	var p := _selected.position
	_object_position.text = "Position   %.2f  /  %.2f  /  %.2f m" % [p.x, p.y, p.z]
	var value: Variant = _selected.get("size")
	if value is Vector3:
		_object_size.text = "Size   %.2f × %.2f × %.2f m" % [value.x, value.z, value.y]


func set_status(text: String, error: bool = false) -> void:
	if _status != null:
		_status.text = text
		_status.add_theme_color_override("font_color", Color("efb18d") if error else ACCENT)


func set_dirty(dirty: bool) -> void:
	if _save != null:
		_save.text = "Save •" if dirty else "Save"


func set_history(can_undo: bool, can_redo: bool) -> void:
	if _undo != null:
		_undo.disabled = not can_undo
		_redo.disabled = not can_redo


func set_view(mode: String) -> void:
	for key in _views:
		var button: Button = _views[key]
		button.set_pressed_no_signal(key == mode)
	var hints := _root.find_child("ControlHints", true, false) as Label
	if hints != null:
		hints.text = "W A S D to move   ·   Drag to look   ·   Shift to move faster   ·   1 to exit" if mode == "walkthrough" else "Drag to orbit   ·   Space + drag to pan   ·   Scroll or +/- to zoom   ·   2 to walk"


func set_roof_state(visible: bool) -> void:
	if _roof != null:
		_roof.set_pressed_no_signal(visible)


func set_walls_state(mode: String) -> void:
	_select_metadata(_walls_picker, mode)


func set_room_state(id: String) -> void:
	_select_metadata(_room_picker, id)


func set_night_state(enabled: bool) -> void:
	if _night != null:
		_night.set_pressed_no_signal(enabled)
		_day.set_pressed_no_signal(not enabled)


func set_office_door_state(open: bool) -> void:
	if _office_door != null:
		_office_door.set_pressed_no_signal(open)


func set_curtain_opening(amount: float) -> void:
	if _curtain_slider == null or not is_finite(amount):
		return
	_curtain_slider.set_value_no_signal(clampf(amount, 0.0, 1.0))
	_curtain_percentage.text = "%d%%" % roundi(_curtain_slider.value * 100.0)
	if _curtain_cancelled_until_release:
		_curtain_cancelled_value = _curtain_slider.value


func set_curtains_available(available: bool) -> void:
	if _curtain_slider != null:
		_curtain_slider.editable = available
		_curtain_closed.disabled = not available
		_curtain_open.disabled = not available


func _preview_curtain_opening(amount: float) -> void:
	if _changing_ui:
		return
	if _curtain_cancelled_until_release:
		set_curtain_opening(_curtain_cancelled_value)
		return
	if not _curtain_editing:
		_curtain_editing = true
		curtain_edit_started.emit()
	_curtain_percentage.text = "%d%%" % roundi(amount * 100.0)
	curtain_opening_preview.emit(amount)
	_curtain_commit_timer.start()


func _end_curtain_drag(_changed: bool) -> void:
	_curtain_dragging = false
	if _curtain_cancelled_until_release:
		_curtain_cancelled_until_release = false
		set_curtain_opening(_curtain_cancelled_value)
		return
	_finish_curtain_edit()


func cancel_curtain_edit() -> void:
	# Main restores the old target with set_curtain_opening after cancelling.
	_curtain_commit_timer.stop()
	_curtain_editing = false
	_curtain_cancelled_until_release = _curtain_dragging or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_curtain_dragging = false
	_curtain_cancelled_value = _curtain_slider.value


func is_editing_curtain() -> bool:
	return _curtain_editing


func _finish_curtain_edit() -> void:
	_curtain_commit_timer.stop()
	if not _curtain_editing:
		return
	_curtain_editing = false
	curtain_opening_requested.emit(_curtain_slider.value)


func _request_curtain_opening(amount: float) -> void:
	_finish_curtain_edit()
	set_curtain_opening(amount)
	curtain_opening_requested.emit(amount)


func toggle_performance() -> void:
	if _performance != null:
		_performance.visible = not _performance.visible
		_frame_times.clear()
		_perf_time = 0.0


func _process(delta: float) -> void:
	if _curtain_cancelled_until_release and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_curtain_cancelled_until_release = false
		_curtain_dragging = false
		set_curtain_opening(_curtain_cancelled_value)
	_selection_time += delta
	if _selection_time >= 0.15:
		_selection_time = 0.0
		_update_selection_details()
	if _performance == null or not _performance.visible:
		return
	_frame_times.append(delta * 1000.0)
	if _frame_times.size() > 120:
		_frame_times.pop_front()
	_perf_time += delta
	if _perf_time < 0.5:
		return
	_perf_time = 0.0
	var samples := _frame_times.duplicate()
	samples.sort()
	var p95: float = samples[clampi(int(samples.size() * 0.95), 0, samples.size() - 1)]
	var process_ms := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	var calls := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var primitives := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var renderer := RenderingServer.get_current_rendering_method()
	_performance_text.text = "%d FPS    ·    frame p95 %.1f ms\nProcess %.2f ms    ·    %d draw calls\n%s primitives    ·    %s" % [Engine.get_frames_per_second(), p95, process_ms, calls, _compact_number(primitives), renderer]


func _compact_number(value: int) -> String:
	return "%.1fk" % (value / 1000.0) if value >= 1000 else str(value)


func _select_metadata(option: OptionButton, value: String) -> void:
	if option == null:
		return
	for index in option.item_count:
		if str(option.get_item_metadata(index)) == value:
			option.select(index)
			return


func _row() -> HBoxContainer:
	var container := HBoxContainer.new()
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.alignment = BoxContainer.ALIGNMENT_CENTER
	return container


func _column() -> VBoxContainer:
	var container := VBoxContainer.new()
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return container


func _spacer() -> Control:
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return spacer


func _separator() -> VSeparator:
	var separator := VSeparator.new()
	separator.custom_minimum_size.x = 6
	separator.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return separator


func _label(text: String, font_size: int = 13, color: Color = INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(callback)
	return button


func _pin(control: Control, left: float, top: float, right: float, bottom: float, x1: float, y1: float, x2: float, y2: float) -> void:
	control.anchor_left = left
	control.anchor_top = top
	control.anchor_right = right
	control.anchor_bottom = bottom
	control.offset_left = x1
	control.offset_top = y1
	control.offset_right = x2
	control.offset_bottom = y2
