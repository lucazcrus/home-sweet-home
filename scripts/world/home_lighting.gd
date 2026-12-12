class_name HomeLighting
extends Node3D
## Art-directed, bounded lighting for the interactive home. No baked furniture
## shadows: direct lighting follows edits, and reflections refresh after edits.

const PROFILES := {
	"day": {"sun": 0.30, "sun_color": Color("fff5e6"), "rotation": Vector3(-46, -24, 0), "ambient": 0.30, "ambient_color": Color("d7dfe5"), "background": Color("e1e5e7"), "exposure": 0.88, "window": 0.32, "lamps": 0.0, "sky_top": Color("91aec5"), "sky_horizon": Color("e1e3dc")},
	"evening": {"sun": 0.26, "sun_color": Color("ffd4a0"), "rotation": Vector3(-18, -42, 0), "ambient": 0.23, "ambient_color": Color("cbd2de"), "background": Color("c4bbb3"), "exposure": 0.90, "window": 0.22, "lamps": 0.32, "sky_top": Color("8c98b4"), "sky_horizon": Color("e8bf96")},
	"night": {"sun": 0.035, "sun_color": Color("b5c9e8"), "rotation": Vector3(-38, -24, 0), "ambient": 0.12, "ambient_color": Color("a4b5cc"), "background": Color("242c38"), "exposure": 0.95, "window": 0.035, "lamps": 0.60, "sky_top": Color("26364f"), "sky_horizon": Color("626e87")}
}

var environment: Environment
var sun: DirectionalLight3D
var warm_lights: Array[OmniLight3D] = []
var window_lights: Array[SpotLight3D] = []
var reflection: ReflectionProbe
var _sky_material: ProceduralSkyMaterial
var _transition: Tween
var _reflection_timer: Timer
var _preset := "day"
var _curtain_opening := 0.72
var _window_level := 0.32
var _living_visible := true
var _probe_offset := false


func _ready() -> void:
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
	for point in [Vector3(8.05, 2.40, 14.60), Vector3(4.3, 2.4, 11.6), Vector3(8.3, 2.45, 3.2), Vector3(5.1, 2.45, 1.8), Vector3(8.4, 2.45, 9.2)]:
		var lamp := OmniLight3D.new()
		lamp.name = "InteriorLight%d" % warm_lights.size()
		lamp.position = point
		lamp.light_color = Color("ffe0b7")
		lamp.omni_range = 4.8
		lamp.omni_attenuation = 1.2
		lamp.light_size = 0.18
		lamp.light_specular = 0.45
		lamp.shadow_enabled = warm_lights.is_empty()
		add_child(lamp)
		warm_lights.append(lamp)


func attach_table_lamp(object: Node3D) -> void:
	if object == null:
		return
	var bulb := OmniLight3D.new()
	bulb.name = "WarmBulb"
	bulb.position.y = 0.20
	bulb.light_color = Color("ffe1b8")
	bulb.light_energy = float(PROFILES[_preset].lamps)
	bulb.omni_range = 2.2
	bulb.omni_attenuation = 1.4
	bulb.light_specular = 0.30
	bulb.shadow_enabled = false
	object.add_child(bulb)
	warm_lights.append(bulb)


func _create_reflection() -> void:
	reflection = ReflectionProbe.new()
	reflection.name = "LivingReflection"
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
	var profile: Dictionary = PROFILES[value]
	if _transition != null:
		_transition.kill()
	_sky_material.sky_top_color = profile.sky_top
	_sky_material.sky_horizon_color = profile.sky_horizon
	for light in window_lights:
		light.light_color = profile.sun_color
	if immediate:
		sun.light_energy = profile.sun
		sun.light_color = profile.sun_color
		sun.rotation_degrees = profile.rotation
		environment.ambient_light_energy = profile.ambient
		environment.ambient_light_color = profile.ambient_color
		environment.background_color = profile.background
		environment.tonemap_exposure = profile.exposure
		_set_window_level(profile.window)
		for light in warm_lights:
			light.light_energy = profile.lamps
		request_reflection_refresh()
		return
	_transition = create_tween().set_parallel(true)
	_transition.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_transition.tween_property(sun, "light_energy", profile.sun, 0.8)
	_transition.tween_property(sun, "light_color", profile.sun_color, 0.8)
	_transition.tween_property(sun, "rotation_degrees", profile.rotation, 0.8)
	_transition.tween_property(environment, "ambient_light_energy", profile.ambient, 0.8)
	_transition.tween_property(environment, "ambient_light_color", profile.ambient_color, 0.8)
	_transition.tween_property(environment, "background_color", profile.background, 0.8)
	_transition.tween_property(environment, "tonemap_exposure", profile.exposure, 0.8)
	_transition.tween_method(_set_window_level, _window_level, float(profile.window), 0.8)
	for light in warm_lights:
		_transition.tween_property(light, "light_energy", profile.lamps, 0.8)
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


func set_room(id: String) -> void:
	_living_visible = id in ["all", "living"]
	reflection.visible = _living_visible
	for light in window_lights:
		light.visible = _living_visible
	request_reflection_refresh()


func request_reflection_refresh() -> void:
	if _reflection_timer != null and is_inside_tree() and _living_visible:
		# One refresh after the last edit/curtain animation, never every frame.
		_reflection_timer.start(1.2)


func _refresh_reflection() -> void:
	if not _living_visible or DisplayServer.get_name() == "headless":
		return
	_probe_offset = not _probe_offset
	reflection.position.x = 8.10 + (0.001 if _probe_offset else 0.0)
