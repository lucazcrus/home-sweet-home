class_name HomeLighting
extends Node3D
## Art-directed, bounded lighting for the interactive home. No baked furniture
## shadows: direct lighting follows edits, and reflections refresh after edits.

signal light_power_changed(id: String, enabled: bool)
signal reflection_refresh_requested

const Catalog = preload("res://scripts/world/light_catalog.gd")
const FixtureFactory = preload("res://scripts/world/light_fixture_factory.gd")
const LOCAL_REFLECTIONS_SETTING := "home/rendering/local_reflections"
const ROOM_WINDOW_FILLS := [
	{"room": "kitchen", "position": Vector3(3.325, 2.13, 9.50), "look": Vector3(3.60, 0.95, 12.0), "range": 5.6, "strength": 0.90},
	{"room": "master", "position": Vector3(4.35, 2.05, 3.35), "look": Vector3(5.05, 0.85, 1.55), "range": 4.4, "strength": 0.65},
	{"room": "office", "position": Vector3(8.325, 2.10, 4.36), "look": Vector3(8.35, 0.95, 2.45), "range": 4.0, "strength": 0.75},
	{"room": "guest", "position": Vector3(8.325, 2.10, 7.99), "look": Vector3(8.25, 0.80, 9.25), "range": 3.8, "strength": 0.70},
	{"room": "bath", "position": Vector3(1.05, 2.06, 3.48), "look": Vector3(1.40, 1.00, 1.80), "range": 3.0, "strength": 0.40},
	{"room": "corridor", "position": Vector3(6.60, 2.10, 6.165), "look": Vector3(6.00, 0.80, 6.00), "range": 3.5, "strength": 0.50},
]

const PROFILES := {
	"day": {"sun": 0.30, "sun_color": Color("fff5e6"), "rotation": Vector3(-46, -24, 0), "ambient": 0.30, "ambient_color": Color("d7dfe5"), "background": Color("e1e5e7"), "exposure": 0.88, "window": 0.32, "lamps": 0.0, "sky_top": Color("91aec5"), "sky_horizon": Color("e1e3dc")},
	"evening": {"sun": 0.26, "sun_color": Color("ffd4a0"), "rotation": Vector3(-18, -42, 0), "ambient": 0.23, "ambient_color": Color("cbd2de"), "background": Color("c4bbb3"), "exposure": 0.90, "window": 0.22, "lamps": 0.32, "sky_top": Color("8c98b4"), "sky_horizon": Color("e8bf96")},
	"night": {"sun": 0.035, "sun_color": Color("b5c9e8"), "rotation": Vector3(-38, -24, 0), "ambient": 0.12, "ambient_color": Color("a4b5cc"), "background": Color("242c38"), "exposure": 0.95, "window": 0.035, "lamps": 0.60, "sky_top": Color("26364f"), "sky_horizon": Color("626e87")}
}

var environment: Environment
var sun: DirectionalLight3D
var warm_lights: Array[OmniLight3D] = []
var window_lights: Array[SpotLight3D] = []
var room_window_lights: Array[SpotLight3D] = []
var reflection: ReflectionProbe
var _sky_material: ProceduralSkyMaterial
var _transition: Tween
var _reflection_timer: Timer
var _preset := "day"
var _weather := "clear"
var _curtain_opening := 0.72
var _window_level := 0.32
var _living_visible := true
var _probe_offset := false
var _default_lamp_level := 0.0
var _light_overrides: Dictionary = {}
var _fixtures: Dictionary = {}
var _fixture_tweens: Dictionary = {}
var _bound_world: Node3D
var _active_room := "all"
var _factory = FixtureFactory.new()
var _local_reflections_enabled := false


func _ready() -> void:
	_local_reflections_enabled = bool(ProjectSettings.get_setting(LOCAL_REFLECTIONS_SETTING, false))
	_create_environment()
	_create_lights()
	_create_reflection()
	set_preset("day", true)


func _create_environment() -> void:
	environment = Environment.new()
	# Preserve a real horizon behind the existing finite garden. A flat clear
	# color made the whole tall window look like an illuminated white panel.
	environment.background_mode = Environment.BG_SKY
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	environment.glow_enabled = false
	_sky_material = ProceduralSkyMaterial.new()
	_sky_material.ground_bottom_color = Color("777b75")
	_sky_material.ground_horizon_color = Color("c6c9c2")
	_sky_material.sky_energy_multiplier = 0.55
	_sky_material.ground_energy_multiplier = 0.40
	var sky := Sky.new()
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.sky_material = _sky_material
	environment.sky = sky
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		environment.ssao_enabled = true
		environment.ssao_radius = 0.22
		environment.ssao_intensity = 0.65
		environment.ssao_power = 1.10
		environment.ssao_light_affect = 0.0
		environment.ssao_ao_channel_affect = 0.0
	var atmosphere := WorldEnvironment.new()
	atmosphere.name = "Atmosphere"
	atmosphere.environment = environment
	add_child(atmosphere)


func _create_lights() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "SoftDaylight"
	sun.shadow_enabled = true
	sun.light_angular_distance = 1.4
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 48.0
	sun.shadow_bias = 0.025
	sun.shadow_normal_bias = 0.8
	add_child(sun)
	# A small, fixed number of broad sources approximate diffuse window light.
	# This is a deliberate approximation, not a claim of real-time GI.
	for x in [7.45, 8.80]:
		var light := SpotLight3D.new()
		light.name = "WindowFill%d" % window_lights.size()
		light.position = Vector3(x, 3.50, 19.30)
		light.spot_range = 7.6
		light.spot_angle = 68.0
		light.spot_angle_attenuation = 0.6
		light.spot_attenuation = 0.8
		light.light_specular = 0.15
		light.light_size = 0.55
		light.shadow_enabled = window_lights.is_empty()
		light.shadow_bias = 0.03
		add_child(light)
		light.look_at(Vector3(8.1, 1.25, 15.4))
		window_lights.append(light)
	# A bounded approximation of diffuse daylight at the six original openings.
	# These soft fills have no additional shadow maps and no per-frame script.
	# They follow the sky preset, independently of switchable household fixtures.
	for definition: Dictionary in ROOM_WINDOW_FILLS:
		var light := SpotLight3D.new()
		light.name = "Daylight_" + str(definition.room)
		light.position = definition.position
		light.spot_range = float(definition.range)
		light.spot_angle = 76.0
		light.spot_angle_attenuation = 0.55
		light.spot_attenuation = 0.75
		light.light_color = Color("edf2f5")
		# This approximates diffuse bounce, not a visible lamp reflected as a
		# large white oval in the nearby glazing or polished appliances.
		light.light_specular = 0.0
		light.light_size = 0.45
		light.shadow_enabled = false
		light.set_meta("room", str(definition.room))
		light.set_meta("strength", float(definition.strength))
		add_child(light)
		light.look_at(definition.look)
		room_window_lights.append(light)
	# Switchable fixture sources attach only after the real world has been built.
	# Daylight at an opening remains independent of the household lamp switches.


func bind_world(world: Node3D) -> void:
	if world == null or _bound_world == world:
		return
	# A controller belongs to one built world for its lifetime.
	if _bound_world != null:
		push_warning("Lighting is already bound to a different world.")
		return
	_bound_world = world
	_factory.setup(world)
	var objects: Dictionary = world.get_objects()
	for entry in _factory.definitions:
		var id := str(entry.id)
		if _fixtures.has(id):
			continue
		var fixture: Dictionary
		if entry.has("movable_id"):
			fixture = _factory.create_movable(entry, objects.get(str(entry.movable_id)))
		else:
			fixture = _factory.create_static(entry, self)
		_register_fixture(fixture)
	_factory.release_source_data()
	set_room(_active_room)


func attach_table_lamp(object: Node3D) -> void:
	if object == null:
		return
	var id := str(object.get("object_id"))
	if _fixtures.has(id):
		return
	for entry in Catalog.definitions():
		if str(entry.get("movable_id", "")) == id:
			_register_fixture(_factory.create_movable(entry, object))
			return


func _register_fixture(fixture: Dictionary) -> void:
	if fixture.is_empty():
		return
	var id := str(fixture.id)
	_fixtures[id] = fixture
	warm_lights.append(fixture.light)
	_set_fixture_level(_target_level(id), id)


func get_light_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in _fixtures:
		ids.append(id)
	return ids


func has_light(id: String) -> bool:
	return _fixtures.has(id)


func get_light_targets() -> Array[Dictionary]:
	var targets: Array[Dictionary] = []
	for fixture: Dictionary in _fixtures.values():
		targets.append({"id": fixture.id, "label": fixture.label, "room": fixture.room,
			"anchor": fixture.anchor, "bounds": fixture.bounds})
	return targets


func get_light_overrides() -> Dictionary:
	return _light_overrides.duplicate(true)


func apply_light_overrides(states: Dictionary, immediate: bool = false) -> bool:
	# Validate the complete payload before touching one light. Empty state restores
	# preset-following behavior for old layouts and Reset.
	for id: Variant in states:
		if not id is String or not _fixtures.has(id) or not states[id] is bool:
			return false
	_light_overrides = states.duplicate(true)
	for id: String in _fixtures:
		_animate_fixture(id, _target_level(id), immediate)
	request_reflection_refresh()
	return true


func is_light_on(id: String) -> bool:
	if not _fixtures.has(id):
		return false
	return _target_level(id) > 0.0


func set_light_power(id: String, enabled: bool, immediate: bool = false) -> bool:
	if not _fixtures.has(id):
		return false
	# Keep explicit intent even when it currently equals the ambient preset.
	_light_overrides[id] = enabled
	_animate_fixture(id, 1.0 if enabled else 0.0, immediate)
	request_reflection_refresh()
	light_power_changed.emit(id, enabled)
	return true


func _target_level(id: String) -> float:
	if _light_overrides.has(id):
		return 1.0 if bool(_light_overrides[id]) else 0.0
	# Windowless rooms can retain a restrained automatic task light during Day.
	# Explicit user On/Off above always wins and remains the only saved override.
	return maxf(float(_fixtures[id].get("automatic_min_level", 0.0)), _default_lamp_level / float(PROFILES.night.lamps))


func _animate_fixture(id: String, level: float, immediate: bool) -> void:
	if _fixture_tweens.has(id):
		(_fixture_tweens[id] as Tween).kill()
		_fixture_tweens.erase(id)
	if immediate or is_equal_approx(float(_fixtures[id].level), level):
		_set_fixture_level(level, id)
		return
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fixture_tweens[id] = tween
	tween.tween_method(_set_fixture_level.bind(id), float(_fixtures[id].level), level, 0.18)
	tween.finished.connect(func(): _fixture_tweens.erase(id))


func _set_fixture_level(level: float, id: String) -> void:
	if not _fixtures.has(id):
		return
	var fixture: Dictionary = _fixtures[id]
	fixture.level = clampf(level, 0.0, 1.0)
	var light := fixture.light as OmniLight3D
	light.light_energy = float(fixture.on_energy) * float(fixture.level)
	light.visible = level > 0.0001 and _fixture_room_visible(fixture)
	for material: StandardMaterial3D in fixture.materials:
		# Modest diffuse glow keeps the shade detailed rather than clipping white.
		material.emission_energy_multiplier = float(fixture.level) * (0.22 if fixture.movable else 0.60)


func _set_default_lamp_level(level: float) -> void:
	_default_lamp_level = level
	for id: String in _fixtures:
		if not _light_overrides.has(id):
			# A scene mood transition cannot overwrite a manual click made midfade.
			_set_fixture_level(_target_level(id), id)


func _create_reflection() -> void:
	reflection = ReflectionProbe.new()
	reflection.name = "LivingReflection"
	# Forward+ probe captures currently produce black artifacts in this house.
	# Keep soft direct lights and sky reflections intact; local capture is an
	# explicit opt-in until validated on the target Mac renderer.
	reflection.visible = _local_reflections_enabled and _living_visible
	reflection.position = Vector3(8.10, 2.25, 16.42)
	reflection.size = Vector3(3.75, 4.65, 7.75)
	reflection.origin_offset = Vector3(0, -0.65, 0)
	reflection.interior = true
	reflection.box_projection = true
	reflection.intensity = 0.72
	reflection.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
	reflection.enable_shadows = true
	# Selection outlines use layer 20 and must never be captured in reflections.
	reflection.cull_mask = (1 << 19) - 1
	reflection.update_mode = ReflectionProbe.UPDATE_ONCE
	add_child(reflection)
	_reflection_timer = Timer.new()
	_reflection_timer.one_shot = true
	_reflection_timer.timeout.connect(_refresh_reflection)
	add_child(_reflection_timer)


func set_preset(value: String, immediate: bool = false) -> void:
	if not PROFILES.has(value):
		return
	_preset = value
	_apply_profile(immediate)


func set_weather(value: String, immediate: bool = false) -> void:
	if value not in ["clear", "overcast", "rain"]:
		return
	_weather = value
	_apply_profile(immediate)


func get_weather() -> String:
	return _weather


static func profile_for(preset: String, weather: String) -> Dictionary:
	# Compose independent time and weather choices. Clear is the reviewed 0.10
	# profile exactly; no global exposure lift or reset of individual switches.
	var profile: Dictionary = PROFILES.get(preset, PROFILES.day).duplicate(true)
	profile.angular_distance = 1.4
	if weather not in ["overcast", "rain"]:
		return profile
	var raining := weather == "rain"
	profile.sun *= 0.12 if raining else 0.24
	profile.window *= 0.66 if raining else 0.82
	profile.ambient *= 0.90 if raining else 1.02
	profile.angular_distance = 5.0 if raining else 3.6
	if preset == "night":
		profile.sky_top = (profile.sky_top as Color).lerp(Color("313b48"), 0.45)
		profile.sky_horizon = (profile.sky_horizon as Color).lerp(Color("626d78"), 0.55)
	else:
		var strength := 0.88 if raining else 0.72
		profile.sky_top = (profile.sky_top as Color).lerp(Color("758591") if raining else Color("a5b2ba"), strength)
		profile.sky_horizon = (profile.sky_horizon as Color).lerp(Color("aebac3") if raining else Color("d2d7d9"), strength)
		profile.sun_color = (profile.sun_color as Color).lerp(Color("d4e0e8"), 0.75)
		profile.ambient_color = (profile.ambient_color as Color).lerp(Color("c7d4de"), 0.30)
	profile.background = profile.sky_horizon
	return profile


func _apply_profile(immediate: bool) -> void:
	var profile := profile_for(_preset, _weather)
	if _transition != null:
		_transition.kill()
	for id: String in _fixture_tweens.keys():
		if not _light_overrides.has(id):
			(_fixture_tweens[id] as Tween).kill()
			_fixture_tweens.erase(id)
	_sky_material.sky_top_color = profile.sky_top
	_sky_material.sky_horizon_color = profile.sky_horizon
	for light in window_lights:
		light.light_color = profile.sun_color
	if immediate:
		sun.light_energy = profile.sun
		sun.light_angular_distance = profile.angular_distance
		sun.light_color = profile.sun_color
		sun.rotation_degrees = profile.rotation
		environment.ambient_light_energy = profile.ambient
		environment.ambient_light_color = profile.ambient_color
		environment.background_color = profile.background
		environment.tonemap_exposure = profile.exposure
		_set_window_level(profile.window)
		_set_default_lamp_level(profile.lamps)
		request_reflection_refresh()
		return
	_transition = create_tween().set_parallel(true)
	request_reflection_refresh()
	_transition.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_transition.tween_property(sun, "light_energy", profile.sun, 0.8)
	_transition.tween_property(sun, "light_angular_distance", profile.angular_distance, 0.8)
	_transition.tween_property(sun, "light_color", profile.sun_color, 0.8)
	_transition.tween_property(sun, "rotation_degrees", profile.rotation, 0.8)
	_transition.tween_property(environment, "ambient_light_energy", profile.ambient, 0.8)
	_transition.tween_property(environment, "ambient_light_color", profile.ambient_color, 0.8)
	_transition.tween_property(environment, "background_color", profile.background, 0.8)
	_transition.tween_property(environment, "tonemap_exposure", profile.exposure, 0.8)
	_transition.tween_method(_set_window_level, _window_level, float(profile.window), 0.8)
	_transition.tween_method(_set_default_lamp_level, _default_lamp_level, float(profile.lamps), 0.8)
	_transition.finished.connect(request_reflection_refresh)


func get_preset() -> String:
	return _preset


func set_curtain_opening(value: float) -> void:
	if not is_finite(value):
		return
	_curtain_opening = clampf(value, 0.0, 1.0)
	_set_window_level(_window_level)


func _set_window_level(value: float) -> void:
	_window_level = value
	# Closed linen still transmits diffuse light; opening admits more daylight.
	var transmission := lerpf(0.25, 1.0, _curtain_opening)
	for light in window_lights:
		light.light_energy = _window_level * transmission
	for light in room_window_lights:
		light.light_energy = _window_level * float(light.get_meta("strength"))


func set_room(id: String) -> void:
	_active_room = id
	_living_visible = id in ["all", "living"]
	reflection.visible = _local_reflections_enabled and _living_visible
	for light in window_lights:
		light.visible = _living_visible
	for light in room_window_lights:
		light.visible = id == "all" or id == str(light.get_meta("room"))
	for fixture: Dictionary in _fixtures.values():
		if not fixture.movable:
			(fixture.anchor as Node3D).visible = _fixture_room_visible(fixture)
		_set_fixture_level(float(fixture.level), str(fixture.id))
	request_reflection_refresh()


func set_presentation(room: String, _walls: String, _roof: bool) -> void:
	# Anchors inherit walls/roof visibility from their actual source mesh. The
	# local light remains useful in a roof cutaway, without an invisible hotspot.
	set_room(room)


func _fixture_room_visible(fixture: Dictionary) -> bool:
	if fixture.movable:
		# A moved lamp belongs to its current visible object, not its original room.
		return true
	var room := str(fixture.room)
	if _active_room == "all" or _active_room == room:
		return true
	if _active_room in ["garage", "facade"] and room in ["garage", "facade"]:
		return true
	if _bound_world != null and _bound_world.has_method("is_room_present") and _bound_world.is_room_present(room, _active_room):
		return true
	return _active_room == "living" and room == "facade"


func request_reflection_refresh() -> void:
	reflection_refresh_requested.emit()
	if _reflection_timer == null:
		return
	if not _local_reflections_enabled or not _living_visible or not is_inside_tree():
		_reflection_timer.stop()
		return
	# One refresh after the last edit/curtain animation, never every frame.
	_reflection_timer.start(1.2)


func _refresh_reflection() -> void:
	if not _local_reflections_enabled or not _living_visible or DisplayServer.get_name() == "headless":
		return
	_probe_offset = not _probe_offset
	reflection.position.x = 8.10 + (0.001 if _probe_offset else 0.0)
