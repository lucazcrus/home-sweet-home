extends SceneTree
## Time/weather composition, explicit lamp intent, actual reflected-camera
## frusta, bounded dynamic refreshes, and the production compact weather panel.

const LightingScript = preload("res://scripts/world/home_lighting.gd")
const WorldScript = preload("res://scripts/world/world_builder.gd")
const MirrorsScript = preload("res://scripts/world/home_mirrors.gd")
const HUDScript = preload("res://scripts/ui/home_hud.gd")
const WindowScript = preload("res://scripts/platform/window_preferences.gd")
var _checks := 0
var _failures := 0
var _world: HomeWorld
var _lighting: HomeLighting
var _mirrors: HomeMirrors
var _viewer: Camera3D
var _motion_bounds: Array[AABB] = []
var _provider_calls := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(50.0).timeout.connect(func():
		printerr("FAIL: atmosphere validation timed out")
		quit(1))
	root.size = Vector2i(1440, 900)
	_test_profile_composition()
	_lighting = LightingScript.new()
	root.add_child(_lighting)
	_world = WorldScript.new()
	root.add_child(_world)
	_check(_world.build_world(), "The actual house builds for atmosphere verification")
	_lighting.bind_world(_world)
	await process_frame
	await physics_frame
	await _test_lighting_intent()
	await _test_reflected_motion()
	await _test_compact_weather_panel()
	_mirrors.queue_free()
	_viewer.queue_free()
	_lighting.queue_free()
	_world.queue_free()
	await process_frame
	print("Atmosphere: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_profile_composition() -> void:
	var unchanged := LightingScript.PROFILES.duplicate(true)
	for preset: String in ["day", "evening", "night"]:
		var baseline: Dictionary = LightingScript.PROFILES[preset]
		var clear: Dictionary = LightingScript.profile_for(preset, "clear")
		var identical := true
		for key: String in baseline:
			identical = identical and clear[key] == baseline[key]
		_check(identical and clear.angular_distance == 1.4, "Clear exactly preserves the reviewed %s lighting values and soft sun size" % preset)
		for weather: String in ["overcast", "rain"]:
			var composed: Dictionary = LightingScript.profile_for(preset, weather)
			_check(composed.exposure == baseline.exposure and composed.lamps == baseline.lamps and composed.rotation == baseline.rotation, "%s / %s preserves exposure, automatic lamp level and time-of-day sun direction" % [preset, weather])
			_check(composed.sun > 0 and composed.sun < baseline.sun and composed.window > 0 and composed.window < baseline.window and composed.angular_distance > clear.angular_distance, "%s / %s softens direct daylight without zeroing the environment" % [preset, weather])
		clear.sun = 999.0
	_check(LightingScript.PROFILES == unchanged, "Composing or editing a returned weather profile never mutates the reviewed constants")


func _test_lighting_intent() -> void:
	_check(_lighting.set_light_power("primary-bath-mirror", true, true) and _lighting.set_light_power("officeBath-mirror", false, true), "Two existing lamps accept explicit On and Off intent")
	var intent := _lighting.get_light_overrides()
	for preset: String in ["day", "evening", "night"]:
		for weather: String in ["clear", "overcast", "rain"]:
			_lighting.set_preset(preset, true)
			_lighting.set_weather(weather, true)
			var expected: Dictionary = LightingScript.profile_for(preset, weather)
			_check(_lighting.get_light_overrides() == intent and _lighting.is_light_on("primary-bath-mirror") and not _lighting.is_light_on("officeBath-mirror"), "Weather/time changes preserve explicit switch choices: %s / %s" % [preset, weather])
			_check(is_equal_approx(_lighting.sun.light_energy, expected.sun) and is_equal_approx(_lighting.sun.light_angular_distance, expected.angular_distance) and is_equal_approx(_lighting.environment.tonemap_exposure, expected.exposure), "Real light and environment resources match the composed profile: %s / %s" % [preset, weather])
			_check(_lighting._fixtures["officeBath-mirror"].light.light_energy == 0.0 and is_equal_approx(_lighting._fixtures["primary-bath-mirror"].light.light_energy, _lighting._fixtures["primary-bath-mirror"].on_energy), "Explicit Off and On preserve actual lamp energy through %s / %s" % [preset, weather])
	_lighting.set_weather("clear", true)
	_lighting.set_preset("day", true)
	_check(_lighting._sky_material.sky_top_color == LightingScript.PROFILES.day.sky_top and _lighting._sky_material.sky_horizon_color == LightingScript.PROFILES.day.sky_horizon, "Returning to Clear restores the original daytime sky colours")
	_lighting.environment.ssao_enabled = false
	_lighting.set_weather("overcast", true)
	_check(not _lighting.environment.ssao_enabled, "Changing weather does not re-enable a quality-disabled shading feature")
	_lighting.set_weather("rain", false)
	_lighting.set_light_power("primary-bath-mirror", false, false)
	_lighting.set_light_power("officeBath-mirror", true, false)
	await create_timer(0.95).timeout
	_check(_lighting._fixtures["primary-bath-mirror"].light.light_energy == 0.0 and is_equal_approx(_lighting._fixtures["officeBath-mirror"].light.light_energy, _lighting._fixtures["officeBath-mirror"].on_energy), "Manual clicks during the weather transition win after both tweens settle")
	_lighting.set_weather("clear", true)
	_lighting.set_preset("day", true)


func _test_reflected_motion() -> void:
	_viewer = Camera3D.new()
	root.add_child(_viewer)
	_viewer.current = true
	_mirrors = MirrorsScript.new()
	root.add_child(_mirrors)
	_mirrors.configure(_world, _viewer, _lighting.environment)
	_mirrors.set_dynamic_bounds_provider(func() -> Array[AABB]:
		_provider_calls += 1
		return _motion_bounds)
	_world.set_room("bath")
	_world.set_walls_mode("full")
	_world.set_roof_visible(true)
	var item: Dictionary = {}
	for definition: Dictionary in _mirrors._mirrors:
		if str(definition.id) == "primary-bath-mirror":
			item = definition
	_check(not item.is_empty(), "The test uses the actual primary mirror rather than a synthetic reflected camera")
	if item.is_empty():
		return
	var center: Vector3 = item.center
	var normal: Vector3 = item.normal
	var right: Vector3 = (item.up as Vector3).cross(-normal)
	_viewer.global_position = center + normal * .95 + right * .08
	_viewer.look_at(center)
	await physics_frame
	_mirrors._process(0.08)
	_mirrors._process(1.2)
	_check(_mirrors.get_active_id() == "primary-bath-mirror", "The off-axis reflected view is active before testing motion bounds")
	var before: int = _mirrors._render_requests
	_mirrors._process(0.08)
	_check(_mirrors._render_requests == before, "A settled mirror with no moving bounds stops requesting frames")
	var size := Vector3.ONE * .08
	_motion_bounds.assign([AABB(center + normal * .3 - size * .5, size)])
	_check(_mirrors._has_reflected_motion(), "A small moving volume inside the actual reflected frustum is detected")
	_mirrors._process(0.08)
	_check(_mirrors._render_requests == before + 1, "Reflected motion refreshes a stationary viewer without a blanket dirty event")
	for point: Vector3 in [center + right * 100.0, center - normal * .20, center + normal * 60.0]:
		_motion_bounds.assign([AABB(point - size * .5, size)])
		_check(not _mirrors._has_reflected_motion(), "A moving box outside a side, near or far plane does not invalidate the reflection")
	before = _mirrors._render_requests
	_mirrors._process(0.08)
	_check(_mirrors._render_requests == before, "Motion entirely outside the reflected view leaves its cached image idle")
	_motion_bounds.assign([AABB(center + normal * .3 - Vector3.ONE * .6, Vector3.ONE * 1.2)])
	_check(_mirrors._has_reflected_motion(), "A partially intersecting moving AABB is conservatively retained")
	for budget in [[640, 15.0], [480, 12.0], [320, 8.0]]:
		_mirrors.set_quality_budget(budget[0], budget[1])
		_mirrors._process(1.2)
		before = _mirrors._render_requests
		for frame in range(120):
			_mirrors._process(1.0 / 120.0)
		var updates: int = _mirrors._render_requests - before
		_check(updates > 0 and updates <= int(budget[1]) + 1, "Visible reflected motion respects the %.0f Hz quality ceiling" % budget[1])
	_mirrors.set_app_active(false)
	before = _mirrors._render_requests
	var calls := _provider_calls
	_mirrors._process(2.0)
	_check(_mirrors._render_requests == before and _provider_calls == calls, "A background mirror neither queries dynamic bounds nor requests frames")
	_mirrors.set_app_active(true)
	_motion_bounds.clear()
	_mirrors._process(1.2)
	before = _mirrors._render_requests
	_mirrors._process(.2)
	_check(_mirrors._render_requests == before, "Ending reflected motion returns the mirror to a settled cached state")


func _test_compact_weather_panel() -> void:
	root.size = Vector2i(1000, 680)
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	root.content_scale_size = Vector2i(1440, 900)
	var preferences := WindowScript.new()
	root.add_child(preferences)
	preferences.configure(root, false, false)
	var hud := HUDScript.new()
	root.add_child(hud)
	hud.setup([{"id": "living", "label": "Living & dining"}])
	hud.toggle_scene_controls()
	await process_frame
	await process_frame
	await process_frame
	_check(root.get_visible_rect().encloses(hud._scene_controls.get_global_rect()), "The expanded room settings panel fits inside the real 1000 × 680 canvas")
	_check(hud._scene_controls.get_global_rect().end.y < hud._navigation_panel.get_global_rect().position.y, "Weather controls leave the bottom navigation panel unobstructed")
	hud.set_weather("rain")
	_check(hud._weather_picker.get_item_metadata(hud._weather_picker.selected) == "rain", "The displayed weather selection follows the actual environment state")
	hud._weather_picker.get_popup().popup()
	_check(hud.has_modal_open(), "The weather menu guards scene input while choosing an option")
	hud._weather_picker.get_popup().hide()
	hud.queue_free()
	preferences.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
