class_name HomeHUD
extends CanvasLayer
## A quiet desktop shell: the scene remains the primary surface.
## Only visible cards and their controls intercept scene input.

signal view_requested(mode: String)
signal zoom_requested(steps: float)
signal room_requested(id: String)
signal edit_mode_requested(enabled: bool)
signal fullscreen_requested
signal lighting_preset_requested(preset: String)
signal weather_requested(mode: String)
signal deselect_requested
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
signal graphics_profile_requested(profile: String)
signal performance_visibility_changed(visible: bool)
signal performance_record_requested
signal performance_copy_requested
signal performance_export_requested(path: String)

const INK := Color("282b30")
const MUTED := Color("6b7078")
const ACCENT := Color("0877e8")
const SURFACE := Color(0.974, 0.975, 0.977, 0.97)
const EDGE := Color(0.22, 0.26, 0.32, 0.12)

enum MenuAction { OPEN, SAVE, EXPORT, UNDO, REDO, FRONT, POOL, HELP, STATS }

var _workspace_panel: PanelContainer
var _mode_panel: PanelContainer
var _top_tools: PanelContainer
var _navigation_panel: PanelContainer
var _scene_controls: PanelContainer
var _help_panel: PanelContainer
var _help_scrim: ColorRect
var _edit_hint: PanelContainer
var _status_panel: PanelContainer
var _status_timer: Timer
var _restore_controls: Button
var _scene_button: Button
var _fullscreen: Button
var _project_menu: MenuButton
var _lighting_picker: OptionButton
var _evening: Button
var _save_state: Label
var _explore: Button
var _edit: Button
var _solid_panels: Array[Control] = []
var _icons: Dictionary = {}
var _editing := false
var _chrome_visible := true
var _native_dialog_open := false
var _current_view := "overview"
var _room_id := "all"
var _root: Control
var _room_picker: OptionButton
var _weather_picker: OptionButton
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
var _performance_note: Label
var _graphics_picker: OptionButton
var _graphics_description: Label
var _record_status: Label
var _record_button: Button
var _copy_report: Button
var _export_report: Button
var _report_dialog: FileDialog
var _recording_state := "idle"
var _import_dialog: FileDialog
var _export_dialog: FileDialog
var _selected: Node3D
var _changing_ui := false
var _selection_time := 0.0
var _interaction_hint: PanelContainer
var _interaction_label: Label


func _ready() -> void:
	layer = 20
	_build()
	set_history(false, false)
	set_edit_mode(false)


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
	_build_help()
	_build_dialogs()
	_interaction_hint = _panel(true)
	_interaction_hint.name = "ObjectActionHint"
	_interaction_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_interaction_hint)
	_interaction_label = _label("", 12, INK)
	_interaction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_interaction_hint.add_child(_interaction_label)
	_interaction_hint.hide()


func _make_theme() -> Theme:
	var theme := Theme.new()
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["SF Pro Text", ".AppleSystemUIFont", "Helvetica Neue", "Inter", "Noto Sans"])
	theme.default_font = font
	theme.default_font_size = 13
	theme.set_color("font_color", "Label", INK)
	for type in ["Button", "OptionButton", "MenuButton", "ColorPickerButton"]:
		theme.set_stylebox("normal", type, _button_style(Color(1, 1, 1, 0)))
		theme.set_stylebox("hover", type, _button_style(Color(0.20, 0.26, 0.34, 0.065)))
		theme.set_stylebox("pressed", type, _button_style(Color(0.08, 0.42, 0.92, 0.10)))
		theme.set_stylebox("hover_pressed", type, _button_style(Color(0.08, 0.42, 0.92, 0.14)))
		theme.set_stylebox("disabled", type, _button_style(Color(1, 1, 1, 0)))
		theme.set_stylebox("focus", type, _focus_style())
		for state in ["font_color", "font_hover_color", "icon_normal_color", "icon_hover_color"]:
			theme.set_color(state, type, INK)
		for state in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
			theme.set_color(state, type, ACCENT)
		for state in ["font_disabled_color", "icon_disabled_color"]:
			theme.set_color(state, type, Color("a5a9b0"))
		theme.set_constant("h_separation", type, 7)
		theme.set_constant("icon_max_width", type, 20)
	theme.set_constant("separation", "HBoxContainer", 8)
	theme.set_constant("separation", "VBoxContainer", 12)
	theme.set_constant("outline_size", "Label", 0)
	var popup_style := _card_style(12, 8)
	popup_style.bg_color = Color("f8f9fb")
	theme.set_stylebox("panel", "PopupMenu", popup_style)
	theme.set_stylebox("hover", "PopupMenu", _button_style(Color("dfebfc")))
	theme.set_color("font_color", "PopupMenu", INK)
	theme.set_color("font_hover_color", "PopupMenu", INK)
	theme.set_color("font_disabled_color", "PopupMenu", MUTED)
	theme.set_constant("v_separation", "PopupMenu", 11)
	return theme


func _button_style(color: Color, radius: int = 8) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.content_margin_left = 10
	style.content_margin_right = 10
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


func _panel(compact: bool = false) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.mouse_force_pass_scroll_events = false
	panel.add_theme_stylebox_override("panel", _card_style(15 if compact else 18, 8 if compact else 18))
	_solid_panels.append(panel)
	return panel


func _build_header() -> void:
	_workspace_panel = _panel(true)
	_workspace_panel.name = "WorkspaceControls"
	_root.add_child(_workspace_panel)
	_pin(_workspace_panel, 0, 0, 0, 0, 18, 18, 342, 76)
	var workspace := _row()
	workspace.add_theme_constant_override("separation", 4)
	_workspace_panel.add_child(workspace)
	var home := TextureRect.new()
	home.texture = _icon("home")
	home.custom_minimum_size = Vector2(30, 26)
	home.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	home.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	home.modulate = INK
	home.mouse_filter = Control.MOUSE_FILTER_IGNORE
	workspace.add_child(home)
	_room_picker = _option()
	_room_picker.name = "RoomPicker"
	_room_picker.custom_minimum_size = Vector2(218, 40)
	_room_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_picker.item_selected.connect(func(index: int):
		room_requested.emit(str(_room_picker.get_item_metadata(index)))
		_release_navigation_focus())
	_room_picker.tooltip_text = "Choose a room or explore your entire home"
	workspace.add_child(_room_picker)
	_project_menu = MenuButton.new()
	_project_menu.name = "HomeMenu"
	_project_menu.icon = _icon("more")
	_project_menu.expand_icon = true
	_project_menu.focus_mode = Control.FOCUS_NONE
	_project_menu.custom_minimum_size = Vector2(38, 40)
	_project_menu.tooltip_text = "Home menu · layouts, views and help"
	workspace.add_child(_project_menu)
	var popup := _project_menu.get_popup()
	popup.add_item("Open layout…", MenuAction.OPEN)
	popup.add_item("Save layout", MenuAction.SAVE)
	popup.add_item("Export layout…", MenuAction.EXPORT)
	popup.add_separator()
	popup.add_item("Undo", MenuAction.UNDO)
	popup.add_item("Redo", MenuAction.REDO)
	popup.add_separator()
	popup.add_item("Front of the house", MenuAction.FRONT)
	popup.add_item("Pool view", MenuAction.POOL)
	popup.add_separator()
	popup.add_item("Navigation help", MenuAction.HELP)
	popup.add_item("Graphics & performance…", MenuAction.STATS)
	popup.id_pressed.connect(_menu_action)
	popup.popup_hide.connect(_release_navigation_focus)
	_mode_panel = _panel(true)
	_mode_panel.name = "InteractionMode"
	_root.add_child(_mode_panel)
	_pin(_mode_panel, 0.5, 0, 0.5, 0, -102, 18, 102, 76)
	var modes := _row()
	modes.add_theme_constant_override("separation", 3)
	_mode_panel.add_child(modes)
	var group := ButtonGroup.new()
	_explore = _button("Explore", func(): edit_mode_requested.emit(false), "orbit")
	_edit = _button("Edit", func(): edit_mode_requested.emit(true), "cursor")
	for button in [_explore, _edit]:
		button.toggle_mode = true
		button.button_group = group
		button.custom_minimum_size = Vector2(91, 40)
		modes.add_child(button)
	_explore.tooltip_text = "Move freely around your home without moving furniture"
	_edit.tooltip_text = "Select furniture to move it or change its color"
	_top_tools = _panel(true)
	_top_tools.name = "ViewTools"
	_root.add_child(_top_tools)
	_pin(_top_tools, 1, 0, 1, 0, -282, 18, -18, 76)
	var tools_row := _row()
	tools_row.add_theme_constant_override("separation", 2)
	_top_tools.add_child(tools_row)
	_lighting_picker = _option()
	_lighting_picker.name = "LightingPicker"
	_lighting_picker.custom_minimum_size = Vector2(116, 40)
	for item in [["Day", "day"], ["Evening", "evening"], ["Night", "night"]]:
		_lighting_picker.add_icon_item(_icon(item[1]), item[0])
		_lighting_picker.set_item_metadata(_lighting_picker.item_count - 1, item[1])
	_lighting_picker.item_selected.connect(func(index: int):
		_request_lighting(str(_lighting_picker.get_item_metadata(index)))
		_release_navigation_focus())
	_lighting_picker.tooltip_text = "Change the atmosphere"
	tools_row.add_child(_lighting_picker)
	tools_row.add_child(_separator())
	_scene_button = _icon_button("sliders", "Room settings · weather, curtains, walls and roof", toggle_scene_controls)
	_scene_button.toggle_mode = true
	_scene_button.name = "RoomSettingsButton"
	tools_row.add_child(_scene_button)
	_fullscreen = _icon_button("expand", "Enter full screen · Control + Command + F", func(): fullscreen_requested.emit())
	_fullscreen.name = "FullscreenButton"
	tools_row.add_child(_fullscreen)
	tools_row.add_child(_icon_button("hide", "Hide controls · Tab", toggle_chrome))


func _build_navigation() -> void:
	_navigation_panel = _panel(true)
	_navigation_panel.name = "CameraControls"
	_root.add_child(_navigation_panel)
	_pin(_navigation_panel, 0, 1, 0, 1, 18, -76, 450, -18)
	var row := _row()
	row.add_theme_constant_override("separation", 2)
	_navigation_panel.add_child(row)
	var group := ButtonGroup.new()
	for item in [["overview", "3D", "orbit"], ["floor_plan", "Plan", "plan"], ["walkthrough", "Walk", "walk"]]:
		var mode: String = item[0]
		var button := _button(item[1], func(): view_requested.emit(mode), item[2])
		button.name = "View_" + mode
		button.toggle_mode = true
		button.button_group = group
		button.set_pressed_no_signal(mode == "overview")
		button.custom_minimum_size = Vector2(72, 40)
		button.tooltip_text = "Walk inside your home · 2" if mode == "walkthrough" else ("Look down at the floor plan" if mode == "floor_plan" else "Orbit around your home · 1")
		row.add_child(button)
		_views[mode] = button
	row.add_child(_separator())
	var zoom_out := _icon_button("minus", "Zoom out · scroll down or −", func(): zoom_requested.emit(-1.0))
	zoom_out.name = "ZoomOutButton"
	row.add_child(zoom_out)
	var zoom_in := _icon_button("plus", "Zoom in · scroll up, pinch or +", func(): zoom_requested.emit(1.0))
	zoom_in.name = "ZoomInButton"
	row.add_child(zoom_in)
	row.add_child(_icon_button("fit", "Reset the view", func(): view_requested.emit("overview")))
	row.add_child(_icon_button("help", "Navigation help", toggle_help))
	_edit_hint = _panel(true)
	_edit_hint.name = "EditHint"
	_edit_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_edit_hint)
	_pin(_edit_hint, 0, 1, 0, 1, 18, -124, 350, -88)
	_edit_hint.add_child(_label("Select a piece of furniture to edit", 12, MUTED))
	_edit_hint.hide()
	setup([])


func _build_appearance() -> void:
	_scene_controls = _panel()
	_scene_controls.name = "SceneControls"
	_root.add_child(_scene_controls)
	_pin(_scene_controls, 0, 0, 0, 0, 18, 90, 366, 506)
	var column := _column()
	_scene_controls.add_child(column)
	var heading := _row()
	column.add_child(heading)
	heading.add_child(_label("Room settings", 16, INK))
	heading.add_child(_spacer())
	heading.add_child(_icon_button("close", "Close room settings", toggle_scene_controls, 30))
	column.add_child(_label("Atmosphere", 12, MUTED))
	var lights := _row()
	lights.add_theme_constant_override("separation", 3)
	column.add_child(lights)
	var group := ButtonGroup.new()
	_day = _button("Day", func(): _request_lighting("day"), "day")
	_evening = _button("Evening", func(): _request_lighting("evening"), "evening")
	_night = _button("Night", func(): _request_lighting("night"), "night")
	for button in [_day, _evening, _night]:
		button.toggle_mode = true
		button.button_group = group
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lights.add_child(button)
	_day.set_pressed_no_signal(true)
	var weather_row := _row()
	column.add_child(weather_row)
	weather_row.add_child(_label("Weather", 13, INK))
	weather_row.add_child(_spacer())
	_weather_picker = _option()
	_weather_picker.name = "WeatherPicker"
	_weather_picker.custom_minimum_size = Vector2(146, 36)
	_weather_picker.tooltip_text = "Set the atmosphere outside your home"
	for item in [["Clear", "clear"], ["Cloudy", "overcast"], ["Rain", "rain"]]:
		_weather_picker.add_item(item[0])
		_weather_picker.set_item_metadata(_weather_picker.item_count - 1, item[1])
	_weather_picker.item_selected.connect(func(index: int):
		weather_requested.emit(str(_weather_picker.get_item_metadata(index)))
		_release_navigation_focus())
	weather_row.add_child(_weather_picker)
	column.add_child(_rule())
	var curtains_heading := _row()
	column.add_child(curtains_heading)
	curtains_heading.add_child(_label("Living room curtains", 13, INK))
	curtains_heading.add_child(_spacer())
	_curtain_percentage = _label("72%", 12, MUTED)
	curtains_heading.add_child(_curtain_percentage)
	var curtains := _row()
	curtains.add_theme_constant_override("separation", 8)
	column.add_child(curtains)
	_curtain_closed = _button("Closed", func(): _request_curtain_opening(0.0))
	_curtain_closed.add_theme_font_size_override("font_size", 12)
	curtains.add_child(_curtain_closed)
	_curtain_slider = HSlider.new()
	_curtain_slider.name = "CurtainOpening"
	_curtain_slider.min_value = 0.0
	_curtain_slider.max_value = 1.0
	_curtain_slider.step = 0.01
	_curtain_slider.value = 0.72
	_curtain_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_curtain_slider.custom_minimum_size = Vector2(120, 32)
	_curtain_slider.tooltip_text = "Adjust the opening of the living room curtains"
	_curtain_slider.value_changed.connect(_preview_curtain_opening)
	_curtain_slider.drag_started.connect(func(): _curtain_dragging = true)
	_curtain_slider.drag_ended.connect(_end_curtain_drag)
	curtains.add_child(_curtain_slider)
	_curtain_open = _button("Open", func(): _request_curtain_opening(1.0))
	_curtain_open.add_theme_font_size_override("font_size", 12)
	curtains.add_child(_curtain_open)
	_curtain_commit_timer = Timer.new()
	_curtain_commit_timer.one_shot = true
	_curtain_commit_timer.wait_time = 0.2
	_curtain_commit_timer.timeout.connect(func():
		if not _curtain_dragging:
			_finish_curtain_edit())
	add_child(_curtain_commit_timer)
	column.add_child(_rule())
	var walls := _row()
	column.add_child(walls)
	walls.add_child(_label("Walls", 13, INK))
	walls.add_child(_spacer())
	_walls_picker = _option()
	for item in [["Low", "low"], ["Full height", "full"], ["Hidden", "hidden"]]:
		_walls_picker.add_item(item[0])
		_walls_picker.set_item_metadata(_walls_picker.item_count - 1, item[1])
	_walls_picker.custom_minimum_size = Vector2(146, 36)
	_walls_picker.item_selected.connect(func(index: int):
		walls_changed.emit(str(_walls_picker.get_item_metadata(index)))
		_release_navigation_focus())
	walls.add_child(_walls_picker)
	var roof_row := _row()
	column.add_child(roof_row)
	roof_row.add_child(_label("Roof & ceilings", 13, INK))
	roof_row.add_child(_spacer())
	_roof = _button("Show", func(): roof_changed.emit(_roof.button_pressed), "roof")
	_roof.toggle_mode = true
	roof_row.add_child(_roof)
	var door_row := _row()
	column.add_child(door_row)
	door_row.add_child(_label("Office door", 13, INK))
	door_row.add_child(_spacer())
	_office_door = _button("Open", func(): office_door_changed.emit(_office_door.button_pressed), "door")
	_office_door.toggle_mode = true
	_office_door.tooltip_text = "Open or close the concealed office door"
	door_row.add_child(_office_door)
	_scene_controls.hide()


func _build_inspector() -> void:
	_inspector = _panel()
	_inspector.name = "ObjectInspector"
	_root.add_child(_inspector)
	_pin(_inspector, 1, 0, 1, 1, -306, 90, -18, -92)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.mouse_force_pass_scroll_events = false
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inspector.add_child(scroll)
	var column := _column()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.custom_minimum_size.x = 242
	scroll.add_child(column)
	var heading := _row()
	column.add_child(heading)
	heading.add_child(_label("Furniture", 12, MUTED))
	heading.add_child(_spacer())
	heading.add_child(_icon_button("close", "Deselect furniture · Esc", func(): deselect_requested.emit(), 30))
	_object_title = _label("", 21, INK)
	_object_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_object_title)
	_object_size = _label("", 12, MUTED)
	column.add_child(_object_size)
	column.add_child(_rule())
	var tint_row := _row()
	column.add_child(tint_row)
	tint_row.add_child(_label("Color", 13, INK))
	tint_row.add_child(_spacer())
	tint_row.add_child(_label("Custom", 12, MUTED))
	_tint = ColorPickerButton.new()
	_tint.name = "FurnitureColor"
	_tint.custom_minimum_size = Vector2(52, 32)
	_tint.focus_mode = Control.FOCUS_NONE
	_tint.tooltip_text = "Choose a custom color"
	_tint.add_theme_stylebox_override("normal", _button_style(Color("e8eaed")))
	_tint.color_changed.connect(func(color: Color):
		if not _changing_ui:
			tint_requested.emit(color))
	tint_row.add_child(_tint)
	_tint.get_picker().edit_alpha = false
	_tint.get_popup().popup_hide.connect(_release_navigation_focus)
	var swatches := _row()
	swatches.add_theme_constant_override("separation", 8)
	column.add_child(swatches)
	for item in [["e5dccb", "Linen"], ["b26a46", "Clay"], ["747f6f", "Sage"], ["b58b5f", "Sand"], ["394c59", "Slate"], ["303330", "Graphite"]]:
		var color := Color(item[0])
		var swatch := _button("", func(): tint_requested.emit(color))
		swatch.name = "Swatch" + item[1]
		swatch.custom_minimum_size = Vector2(32, 32)
		swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.tooltip_text = item[1]
		var normal := _button_style(color, 16)
		normal.border_color = Color(0, 0, 0, 0.1)
		normal.set_border_width_all(1)
		swatch.add_theme_stylebox_override("normal", normal)
		var hover := normal.duplicate() as StyleBoxFlat
		hover.border_color = ACCENT
		hover.set_border_width_all(2)
		swatch.add_theme_stylebox_override("hover", hover)
		swatches.add_child(swatch)
	column.add_child(_rule())
	column.add_child(_label("Placement", 13, INK))
	var rotation_row := _row()
	column.add_child(rotation_row)
	for item in [[-15.0, "−15°", "rotate_left"], [15.0, "+15°", "rotate_right"]]:
		var degrees: float = item[0]
		var button := _button(item[1], func(): rotate_requested.emit(degrees), item[2])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.add_theme_stylebox_override("normal", _button_style(Color("e8eaed")))
		rotation_row.add_child(button)
	_object_position = _label("", 11, MUTED)
	column.add_child(_object_position)
	var hint := _label("Drag to move. Hold Shift to snap to 10 cm.", 11, MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(hint)
	column.add_child(_button("Look closer", func(): focus_requested.emit(), "focus"))
	column.add_child(_rule())
	var history := _row()
	column.add_child(history)
	_undo = _button("Undo", func(): undo_requested.emit(), "undo")
	_redo = _button("Redo", func(): redo_requested.emit(), "redo")
	_undo.tooltip_text = "Undo · Command / Control + Z"
	_redo.tooltip_text = "Redo · Command / Control + Shift + Z"
	for button in [_undo, _redo]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		history.add_child(button)
	var reset := _button("Restore original", func(): reset_requested.emit())
	reset.tooltip_text = "Restore this piece of furniture's original position, rotation and color"
	column.add_child(reset)
	_save_state = _label("Changes save automatically", 11, MUTED)
	_save_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_save_state)
	_inspector.hide()


func _build_footer() -> void:
	_status_panel = _panel(true)
	_status_panel.name = "StatusMessage"
	_status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_status_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_status_panel.add_theme_stylebox_override("panel", _card_style(14, 12))
	_root.add_child(_status_panel)
	_pin(_status_panel, 1, 1, 1, 1, -178, -70, -18, -24)
	_status = _label("", 12, INK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_panel.add_child(_status)
	_status_panel.hide()
	_status_timer = Timer.new()
	_status_timer.one_shot = true
	_status_timer.timeout.connect(func(): _status_panel.hide())
	add_child(_status_timer)
	_restore_controls = _button("Show controls", toggle_chrome, "sliders")
	_restore_controls.name = "ShowControlsButton"
	_restore_controls.tooltip_text = "Show controls · Tab"
	_restore_controls.add_theme_stylebox_override("normal", _card_style(12, 10))
	_root.add_child(_restore_controls)
	_pin(_restore_controls, 1, 1, 1, 1, -166, -62, -18, -18)
	_restore_controls.hide()
	_solid_panels.append(_restore_controls)


func _build_performance() -> void:
	_performance = _panel()
	_performance.name = "PerformancePanel"
	_root.add_child(_performance)
	_pin(_performance, 0, 1, 0, 1, 18, -478, 414, -92)
	var column := _column()
	column.add_theme_constant_override("separation", 10)
	_performance.add_child(column)
	var heading := _row()
	column.add_child(heading)
	heading.add_child(_label("Graphics & performance", 16, INK))
	heading.add_child(_spacer())
	heading.add_child(_icon_button("close", "Close graphics & performance · F3", toggle_performance, 30))
	_graphics_picker = _option()
	_graphics_picker.name = "GraphicsProfile"
	for item in [["detailed", "Detailed"], ["balanced", "Balanced"], ["quiet", "Quiet"]]:
		_graphics_picker.add_item(item[1])
		_graphics_picker.set_item_metadata(_graphics_picker.item_count - 1, item[0])
	_graphics_picker.item_selected.connect(func(index: int):
		graphics_profile_requested.emit(str(_graphics_picker.get_item_metadata(index)))
		_release_navigation_focus())
	column.add_child(_graphics_picker)
	_graphics_description = _label("", 12, MUTED)
	_graphics_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_graphics_description.custom_minimum_size = Vector2(350, 36)
	column.add_child(_graphics_description)
	set_graphics_profile("detailed")
	column.add_child(_rule())
	_performance_text = _label("Collecting a sample…", 12, INK)
	_performance_text.custom_minimum_size.y = 64
	column.add_child(_performance_text)
	_record_status = _label("Record while you explore, then share the report.", 12, MUTED)
	_record_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_record_status.custom_minimum_size.y = 34
	column.add_child(_record_status)
	var actions := _row()
	actions.add_theme_constant_override("separation", 6)
	column.add_child(actions)
	_record_button = _button("Record 30 seconds", func(): performance_record_requested.emit())
	_record_button.name = "RecordPerformance"
	_copy_report = _button("Copy", func(): performance_copy_requested.emit())
	_copy_report.name = "CopyPerformance"
	_copy_report.tooltip_text = "Copy the completed report"
	_export_report = _button("Export…", export_performance_dialog)
	_export_report.name = "ExportPerformance"
	_copy_report.disabled = true
	_export_report.disabled = true
	for button in [_record_button, _copy_report, _export_report]:
		actions.add_child(button)
	_performance_note = _label("Frame pacing, not GPU time or temperature.\nReports stay on this Mac until you share them.", 11, MUTED)
	_performance_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_performance_note)
	_performance.hide()
	_performance.visibility_changed.connect(func(): performance_visibility_changed.emit(_performance.visible))


func _build_dialogs() -> void:
	_import_dialog = FileDialog.new()
	_import_dialog.title = "Open a Home layout"
	_import_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_import_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_import_dialog.filters = PackedStringArray(["*.json ; Home layout"])
	_import_dialog.use_native_dialog = true
	_import_dialog.file_selected.connect(func(path: String):
		_native_dialog_open = false
		import_requested.emit(path)
		_release_navigation_focus())
	_import_dialog.canceled.connect(func():
		_native_dialog_open = false
		_release_navigation_focus())
	_root.add_child(_import_dialog)
	_export_dialog = FileDialog.new()
	_export_dialog.title = "Export Home layout"
	_export_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_export_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_export_dialog.filters = PackedStringArray(["*.json ; Home layout"])
	_export_dialog.current_file = "home-layout.json"
	_export_dialog.use_native_dialog = true
	_export_dialog.file_selected.connect(func(path: String):
		_native_dialog_open = false
		export_requested.emit(path)
		_release_navigation_focus())
	_export_dialog.canceled.connect(func():
		_native_dialog_open = false
		_release_navigation_focus())
	_root.add_child(_export_dialog)
	_report_dialog = FileDialog.new()
	_report_dialog.title = "Export performance report"
	_report_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_report_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_report_dialog.filters = PackedStringArray(["*.json ; Home performance report"])
	_report_dialog.current_file = "home-performance.json"
	_report_dialog.use_native_dialog = true
	_report_dialog.file_selected.connect(func(path: String):
		_native_dialog_open = false
		performance_export_requested.emit(path)
		_release_navigation_focus())
	_report_dialog.canceled.connect(func():
		_native_dialog_open = false
		_release_navigation_focus())
	_root.add_child(_report_dialog)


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
	_update_inspector_visibility()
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
	_object_position.text = "Position  %.2f / %.2f m" % [p.x, p.z]
	var value: Variant = _selected.get("size")
	if value is Vector3:
		_object_size.text = "%.2f × %.2f × %.2f m" % [value.x, value.z, value.y]
		_object_size.tooltip_text = "Width × depth × height"


func set_interaction_hint(text: String, point: Vector2) -> void:
	if _interaction_hint == null:
		return
	_interaction_hint.visible = not text.is_empty() and _chrome_visible and not has_modal_open()
	if not _interaction_hint.visible:
		return
	_interaction_label.text = text
	_interaction_hint.reset_size()
	var extent := get_viewport().get_visible_rect().size
	_interaction_hint.position = Vector2(minf(point.x + 18.0, extent.x - _interaction_hint.size.x - 12.0), minf(point.y + 22.0, extent.y - _interaction_hint.size.y - 12.0))


func set_status(text: String, error: bool = false) -> void:
	if _status == null:
		return
	_status.text = text
	_status.tooltip_text = text
	_status.add_theme_color_override("font_color", Color("a13228") if error else INK)
	# Small confirmations should not cover a large strip of the scene. Longer
	# messages wrap inside a bounded card, which grows upward from the lower edge.
	var font := _status.get_theme_font("font")
	var font_size := _status.get_theme_font_size("font_size")
	var text_width := 0.0
	for line in text.split("\n"):
		text_width = maxf(text_width, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var card_width := clampf(ceilf(text_width) + 24.0, 160.0, 470.0)
	_pin(_status_panel, 1, 1, 1, 1, -18.0 - card_width, -70, -18, -24)
	_status_panel.visible = not text.is_empty() and _chrome_visible
	_status_timer.start(12.0 if error else 6.0)


func set_dirty(dirty: bool) -> void:
	if _save_state != null:
		_save_state.text = "Unsaved changes" if dirty else "Saved on this Mac"
	if _project_menu != null:
		var popup := _project_menu.get_popup()
		popup.set_item_text(popup.get_item_index(MenuAction.SAVE), "Save layout •" if dirty else "Save layout")


func set_history(can_undo: bool, can_redo: bool) -> void:
	if _undo != null:
		_undo.disabled = not can_undo
		_redo.disabled = not can_redo
	if _project_menu != null:
		var popup := _project_menu.get_popup()
		popup.set_item_disabled(popup.get_item_index(MenuAction.UNDO), not can_undo)
		popup.set_item_disabled(popup.get_item_index(MenuAction.REDO), not can_redo)


func set_view(mode: String) -> void:
	_current_view = mode
	for key in _views:
		var button: Button = _views[key]
		button.set_pressed_no_signal(key == mode)
	if _edit != null:
		_edit.disabled = mode == "walkthrough"
		_edit.tooltip_text = "Return to 3D to arrange furniture" if _edit.disabled else "Select furniture to move it or change its color"
	if _walls_picker != null:
		_walls_picker.disabled = mode == "walkthrough"
		_walls_picker.tooltip_text = "Walls stay full height while walking" if mode == "walkthrough" else "Choose how walls appear"
	if _roof != null:
		_roof.disabled = mode == "walkthrough"
	_update_inspector_visibility()


func set_roof_state(visible: bool) -> void:
	if _roof != null:
		_roof.set_pressed_no_signal(visible)
		_roof.text = "Shown" if visible else "Show"


func set_walls_state(mode: String) -> void:
	_select_metadata(_walls_picker, mode)


func set_room_state(id: String) -> void:
	_room_id = id
	_select_metadata(_room_picker, id)
	if _office_door != null:
		_office_door.disabled = id not in ["all", "office", "officeBath"]
		_office_door.tooltip_text = "Open or close the concealed office door" if not _office_door.disabled else "Choose Office or Entire home to see the door"


func set_night_state(enabled: bool) -> void:
	set_lighting_preset("night" if enabled else "day")


func set_office_door_state(open: bool) -> void:
	if _office_door != null:
		_office_door.set_pressed_no_signal(open)
		_office_door.text = "Opened" if open else "Open"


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
		if not _chrome_visible:
			toggle_chrome()
		_performance.visible = not _performance.visible
		if _performance.visible:
			_scene_controls.hide()
			_scene_button.set_pressed_no_signal(false)
			_help_panel.hide()
			_help_scrim.hide()
			_finish_curtain_edit()
		_update_inspector_visibility()
		_release_navigation_focus()


func set_graphics_profile(profile: String) -> void:
	_select_metadata(_graphics_picker, profile)
	var descriptions := {
		"detailed": "Full 3D resolution and the clearest mirrors.\n60 fps limit · saved on this Mac",
		"balanced": "Lighter 3D rendering; controls stay crisp.\n60 fps limit · saved on this Mac",
		"quiet": "A smaller rendering workload and simpler shading.\n30 fps limit · saved on this Mac",
	}
	_graphics_description.text = descriptions.get(profile, descriptions.detailed)


func set_recording_state(state: String) -> void:
	_recording_state = state
	var active := state in ["warming", "recording", "paused"]
	_record_button.text = "Cancel recording" if active else "Record 30 seconds"
	_copy_report.disabled = state != "complete"
	_export_report.disabled = state != "complete"
	match state:
		"warming": _record_status.text = "Getting ready… Keep exploring your home."
		"recording": _record_status.text = "Recording while you explore…"
		"paused": _record_status.text = "Paused. Return to the scene to continue."
		"complete": _record_status.text = "Recording complete. Copy or export your report."
		_: _record_status.text = "Record while you explore, then share the report."


func set_performance_snapshot(snapshot: Dictionary) -> void:
	if bool(snapshot.get("headless", false)):
		_performance_note.text = "Headless timing · no graphics benchmark.\nReports stay on this Mac until you share them."
	elif bool(snapshot.get("software_renderer", false)):
		_performance_note.text = "Software renderer · not a Mac benchmark.\nReports stay on this device until you share them."
	else:
		_performance_note.text = "Frame pacing, not GPU time or temperature.\nReports stay on this Mac until you share them."
	var state := str(snapshot.get("state", "idle"))
	if state != _recording_state:
		set_recording_state(state)
	if snapshot.get("fps") == null:
		_performance_text.text = "Collecting frame timings…\nKeep this window in the foreground."
	else:
		var process_ms: Variant = snapshot.get("engine_process_ms")
		var calls: Variant = snapshot.get("draw_calls")
		var memory: Variant = snapshot.get("engine_memory_bytes")
		var process_text := "Engine timing unavailable" if process_ms == null else "Engine process %.2f ms" % float(process_ms)
		var calls_text := "Draw calls unavailable" if calls == null else "%d draw calls" % int(calls)
		var memory_text := "Engine memory unavailable in this build" if memory == null else "Engine allocations %.0f MiB" % (float(memory) / 1048576.0)
		_performance_text.text = "Live · %.0f fps  ·  frame p95 %.1f ms\n%s  ·  %s\n%s" % [float(snapshot.fps), float(snapshot.p95_ms), process_text, calls_text, memory_text]
	if state == "recording":
		_record_status.text = "Recording %.0f / %.0f seconds · explore as usual" % [float(snapshot.get("progress_seconds", 0.0)), float(snapshot.get("target_seconds", 30.0))]


func export_performance_dialog() -> void:
	if _recording_state != "complete":
		return
	_native_dialog_open = true
	_report_dialog.popup_centered_ratio(0.70)


func _process(delta: float) -> void:
	if _curtain_cancelled_until_release and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_curtain_cancelled_until_release = false
		_curtain_dragging = false
		set_curtain_opening(_curtain_cancelled_value)
	_selection_time += delta
	if _selection_time >= 0.15:
		_selection_time = 0.0
		_update_selection_details()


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


func _button(text: String, callback: Callable, icon: String = "") -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.custom_minimum_size.y = 36
	if not icon.is_empty():
		button.icon = _icon(icon)
		button.expand_icon = true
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


func _card_style(radius: int = 16, inset: int = 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = SURFACE
	style.set_corner_radius_all(radius)
	style.border_color = EDGE
	style.set_border_width_all(1)
	style.content_margin_left = inset
	style.content_margin_right = inset
	style.content_margin_top = inset
	style.content_margin_bottom = inset
	style.shadow_color = Color(0.06, 0.08, 0.12, 0.12)
	style.shadow_size = 12
	style.shadow_offset = Vector2(0, 3)
	return style


func _option() -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.fit_to_longest_item = false
	option.expand_icon = true
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	option.get_popup().popup_hide.connect(_release_navigation_focus)
	return option


func _icon_button(icon: String, hint: String, callback: Callable, extent: int = 38) -> Button:
	var button := _button("", callback, icon)
	button.custom_minimum_size = Vector2(extent, extent)
	button.tooltip_text = hint
	return button


func _rule() -> HSeparator:
	var rule := HSeparator.new()
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.add_theme_constant_override("separation", 10)
	return rule


func _release_navigation_focus() -> void:
	# Mouse-operated controls must not retain WASD/arrows after closing a popup.
	if not has_modal_open():
		get_viewport().gui_release_focus()


func open_layout_dialog() -> void:
	_native_dialog_open = true
	_import_dialog.popup_centered_ratio(0.65)


func export_layout_dialog() -> void:
	_native_dialog_open = true
	_export_dialog.popup_centered_ratio(0.65)


func _menu_action(id: int) -> void:
	match id:
		MenuAction.OPEN: open_layout_dialog()
		MenuAction.SAVE: save_requested.emit()
		MenuAction.EXPORT: export_layout_dialog()
		MenuAction.UNDO: undo_requested.emit()
		MenuAction.REDO: redo_requested.emit()
		MenuAction.FRONT: view_requested.emit("front")
		MenuAction.POOL: view_requested.emit("pool")
		MenuAction.HELP: toggle_help()
		MenuAction.STATS: toggle_performance()
	_release_navigation_focus()


func set_edit_mode(enabled: bool) -> void:
	_editing = enabled
	if _edit != null:
		_edit.set_pressed_no_signal(enabled)
		_explore.set_pressed_no_signal(not enabled)
	_update_inspector_visibility()


func _update_inspector_visibility() -> void:
	if _inspector == null:
		return
	var show_editor := _editing and _chrome_visible and _current_view != "walkthrough"
	_inspector.visible = show_editor and is_instance_valid(_selected)
	_edit_hint.visible = show_editor and not is_instance_valid(_selected) and not _performance.visible
	if not _inspector.visible and _tint.get_popup().visible:
		_tint.get_popup().hide()


func set_fullscreen_state(enabled: bool) -> void:
	if _fullscreen != null:
		_fullscreen.icon = _icon("collapse" if enabled else "expand")
		_fullscreen.tooltip_text = ("Leave full screen" if enabled else "Enter full screen") + " · Control + Command + F"


func set_lighting_preset(preset: String) -> void:
	if _night == null:
		return
	_day.set_pressed_no_signal(preset == "day")
	_evening.set_pressed_no_signal(preset == "evening")
	_night.set_pressed_no_signal(preset == "night")
	_select_metadata(_lighting_picker, preset)


func set_weather(mode: String) -> void:
	if _weather_picker != null:
		_select_metadata(_weather_picker, mode)


func _request_lighting(preset: String) -> void:
	if lighting_preset_requested.get_connections().is_empty():
		night_changed.emit(preset == "night")
	else:
		lighting_preset_requested.emit(preset)


func toggle_scene_controls() -> void:
	if not _chrome_visible:
		toggle_chrome()
	_scene_controls.visible = not _scene_controls.visible
	_scene_button.set_pressed_no_signal(_scene_controls.visible)
	if _scene_controls.visible:
		_performance.hide()
		_help_scrim.hide()
		_help_panel.hide()
	else:
		_finish_curtain_edit()
	_release_navigation_focus()


func toggle_help() -> void:
	var show_help := not _help_panel.visible
	_help_panel.visible = show_help
	_help_scrim.visible = show_help
	if show_help:
		_performance.hide()
		_scene_controls.hide()
		_scene_button.set_pressed_no_signal(false)
		_finish_curtain_edit()
	_release_navigation_focus()


func dismiss_overlay() -> bool:
	if _performance.visible:
		_performance.hide()
		_update_inspector_visibility()
		return true
	if _help_panel.visible:
		toggle_help()
		return true
	if _scene_controls.visible:
		toggle_scene_controls()
		return true
	return false


func toggle_chrome() -> void:
	_interaction_hint.hide()
	_chrome_visible = not _chrome_visible
	for panel in [_workspace_panel, _mode_panel, _top_tools, _navigation_panel]:
		panel.visible = _chrome_visible
	_restore_controls.visible = not _chrome_visible
	_scene_controls.hide()
	_scene_button.set_pressed_no_signal(false)
	_help_panel.hide()
	_help_scrim.hide()
	_status_panel.hide()
	_performance.hide()
	_finish_curtain_edit()
	_update_inspector_visibility()
	_release_navigation_focus()


func is_pointer_over_ui(position: Vector2) -> bool:
	if has_modal_open():
		return true
	for panel in _solid_panels:
		if panel.is_visible_in_tree() and panel.mouse_filter != Control.MOUSE_FILTER_IGNORE and panel.get_global_rect().has_point(position):
			return true
	return false


func has_modal_open() -> bool:
	if _native_dialog_open or (_help_panel != null and _help_panel.visible):
		return true
	if _tint != null and _tint.get_popup().visible:
		return true
	if _project_menu != null and _project_menu.get_popup().visible:
		return true
	for option in [_room_picker, _walls_picker, _lighting_picker, _weather_picker, _graphics_picker]:
		if option != null and option.get_popup().visible:
			return true
	return false


func _build_help() -> void:
	_help_scrim = ColorRect.new()
	_help_scrim.name = "HelpScrim"
	_help_scrim.color = Color(0.02, 0.03, 0.05, 0.18)
	_help_scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_help_scrim.mouse_force_pass_scroll_events = false
	_root.add_child(_help_scrim)
	_help_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_help_scrim.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			toggle_help())
	_help_panel = _panel()
	_help_panel.name = "NavigationHelp"
	_root.add_child(_help_panel)
	_pin(_help_panel, 0.5, 0.5, 0.5, 0.5, -258, -280, 258, 280)
	var column := _column()
	column.add_theme_constant_override("separation", 8)
	_help_panel.add_child(column)
	var heading := _row()
	column.add_child(heading)
	heading.add_child(_label("Make yourself at home", 21, INK))
	heading.add_child(_spacer())
	heading.add_child(_icon_button("close", "Close help · Esc", toggle_help, 32))
	column.add_child(_label("Explore", 13, INK))
	_help_line(column, "Look around", "Drag on the scene")
	_help_line(column, "Pan", "Space + drag, middle mouse or sideways scroll")
	_help_line(column, "Zoom", "Scroll, pinch, or + / −")
	_help_line(column, "Move", "W A S D or arrow keys")
	_help_line(column, "Use objects", "Click lights, TV, curtains or bath fittings")
	column.add_child(_rule())
	column.add_child(_label("Walk inside", 13, INK))
	_help_line(column, "Enter / leave", "2 to walk · 1 for 3D")
	_help_line(column, "Look / move", "Drag to look · W A S D to move")
	_help_line(column, "Move faster", "Hold Shift")
	column.add_child(_rule())
	column.add_child(_label("Arrange your home", 13, INK))
	_help_line(column, "Select / move", "Choose Edit, then click or drag furniture")
	_help_line(column, "Rotate / focus", "R to rotate · F to look closer")
	_help_line(column, "Cancel / undo", "Esc · Command / Control + Z")
	column.add_child(_rule())
	_help_line(column, "Hide controls", "Tab · easy to restore")
	_help_line(column, "Full screen", "Control + Command + F · F11")
	_help_scrim.hide()
	_help_panel.hide()


func _help_line(column: VBoxContainer, title: String, shortcut: String) -> void:
	var row := _row()
	row.add_theme_constant_override("separation", 12)
	column.add_child(row)
	var label := _label(title, 12, MUTED)
	label.custom_minimum_size.x = 106
	row.add_child(label)
	var value := _label(shortcut, 12, INK)
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(value)


func _icon(kind: String) -> Texture2D:
	if _icons.has(kind):
		return _icons[kind] as Texture2D
	# Original line icons use theme modulation; no external font glyphs required.
	var paths := {
		"home": '<path d="M3 10 12 3l9 7M5 9v12h5v-7h4v7h5V9"/>',
		"more": '<circle cx="5" cy="12" r="1"/><circle cx="12" cy="12" r="1"/><circle cx="19" cy="12" r="1"/>',
		"orbit": '<path d="m12 3 8 4.5v9L12 21l-8-4.5v-9L12 3Zm0 9 8-4.5M12 12 4 7.5M12 12v9"/>',
		"cursor": '<path d="m5 3 14 10-7 1-3 7L5 3Z"/>',
		"day": '<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5"/>',
		"evening": '<path d="M2 16h20M6 16a6 6 0 0 1 12 0M12 3v3M3 8l2 2m14 0 2-2M5 20h14"/>',
		"night": '<path d="M20.5 14A9 9 0 0 1 10 3.5 9 9 0 1 0 20.5 14Z"/>',
		"sliders": '<path d="M4 6h5m4 0h7M4 12h11m4 0h1M4 18h2m4 0h10M9 3v6m6 0v6M6 15v6"/>',
		"expand": '<path d="M9 3H3v6m12-6h6v6M3 15v6h6m12-6v6h-6"/>',
		"collapse": '<path d="M3 9h6V3m6 0v6h6M3 15h6v6m6 0v-6h6"/>',
		"hide": '<rect x="3" y="4" width="18" height="16" rx="3"/><path d="M3 9h18M9 9v11"/>',
		"plan": '<path d="M3 3h18v18H3V3Zm0 7h8V3m0 7v5h10M8 21v-5"/>',
		"walk": '<circle cx="13" cy="4" r="2"/><path d="m9 21 2-7 3 3 1 4M6 13l3-5 4 1 3 4h3M11 9l-1 5"/>',
		"minus": '<path d="M5 12h14"/>',
		"plus": '<path d="M5 12h14M12 5v14"/>',
		"fit": '<path d="M8 3H3v5m13-5h5v5M3 16v5h5m13-5v5h-5"/><circle cx="12" cy="12" r="3"/>',
		"focus": '<circle cx="10" cy="10" r="6"/><path d="m15 15 6 6M10 7v6m-3-3h6"/>',
		"help": '<circle cx="12" cy="12" r="9"/><path d="M9.5 8.5a2.5 2.5 0 1 1 4 2c-1 .5-1.5 1-1.5 2.5M12 17v.1"/>',
		"close": '<path d="m6 6 12 12M6 18 18 6"/>',
		"roof": '<path d="m2 12 10-9 10 9M5 10v11h14V10"/>',
		"door": '<path d="M4 21h16M6 21V3h12v18M6 3l8 3v15m-3-8h.1"/>',
		"rotate_left": '<path d="M4 10a8 8 0 1 1 2 8M4 4v6h6"/>',
		"rotate_right": '<path d="M20 10a8 8 0 1 0-2 8M20 4v6h-6"/>',
		"undo": '<path d="m8 4-5 5 5 5M3 9h11a6 6 0 0 1 0 12"/>',
		"redo": '<path d="m16 4 5 5-5 5m5-5H10a6 6 0 0 0 0 12"/>'
	}
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="white" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round">%s</svg>' % str(paths.get(kind, paths["orbit"]))
	var image := Image.new()
	if image.load_svg_from_string(svg, 2.0) != OK:
		return null
	var texture := ImageTexture.create_from_image(image)
	_icons[kind] = texture
	return texture
