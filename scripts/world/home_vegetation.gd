class_name HomeVegetation
extends Node
## Bounded wind for four explicit outdoor collections. Materials and source
## meshes remain independently owned. The GPU bends vertices; no leaf nodes,
## vertex-array updates, new collision, physics, or shader globals are added.

const WindShader = preload("res://scripts/world/vegetation_wind.gdshader")
const MAX_HZ := 30.0
const MAX_AMPLITUDE := 0.018
const WEATHER_STRENGTH := {"clear": 0.45, "overcast": 0.70, "rain": 1.0}
const COLLECTIONS := [
	{"id": "winter-planting", "asset": "res://assets/garden/winter-planting.glb", "meshes": [], "anchor": 0.26, "height": 0.75, "amplitude": 0.011, "direction": Vector2(0.94, 0.34), "seed": 0.3},
	{"id": "winter-tree", "asset": "res://assets/garden/winter-tree.glb", "meshes": [], "anchor": 0.26, "height": 1.70, "amplitude": 0.018, "direction": Vector2(0.94, 0.34), "seed": 0.3},
	# No Z motion: the foliage clipped at the bathroom wall must stay behind it.
	{"id": "patio", "asset": "res://assets/bathrooms/patio-context.glb", "meshes": ["VisualOnly_Foliage_1", "Surface_2"], "anchor": 0.055, "height": 1.20, "amplitude": 0.014, "direction": Vector2(1, 0), "seed": 1.4},
	{"id": "front", "asset": "res://assets/legacy/facade-site.glb", "meshes": ["Surface_4"], "anchor": 0.015, "height": 0.70, "amplitude": 0.018, "direction": Vector2(0.94, 0.34), "seed": 2.1},
]
const COPIED_PROPERTIES := [
	"cull_mode", "albedo_color", "albedo_texture", "normal_enabled", "normal_texture", "normal_scale",
	"roughness", "metallic", "metallic_specular", "vertex_color_use_as_albedo", "vertex_color_is_srgb",
	"texture_filter", "texture_repeat", "uv1_scale", "uv1_offset", "render_priority",
]

var _world: HomeWorld
var _groups: Array[Dictionary] = []
var _shader_cache: Dictionary = {}
var _weather := "clear"
var _quality := "detailed"
var _focused := true
var _phase := 0.0
var _strength := 0.45
var _clock := 0.0
var _phase_updates := 0
var _active_ids: Array[String] = []


func _ready() -> void:
	set_process(false)


func configure(world: HomeWorld) -> void:
	if world == _world and not _groups.is_empty():
		return
	_release_bindings()
	_world = world
	if _world == null:
		return
	var assets := {}
	for node: Node in world.find_children("*", "Node3D", true, false):
		if not node.scene_file_path.is_empty():
			assets[node.scene_file_path] = node
	for definition: Dictionary in COLLECTIONS:
		var asset: Node3D = assets.get(str(definition.asset))
		if asset == null:
			continue
		var bindings: Array[Dictionary] = []
		var bounds := AABB()
		var first := true
		for mesh: MeshInstance3D in asset.find_children("*", "MeshInstance3D", true, false):
			if not definition.meshes.is_empty() and str(mesh.name) not in definition.meshes:
				continue
			if mesh.mesh == null or not mesh.global_basis.is_equal_approx(mesh.global_basis.orthonormalized()):
				continue
			var bound_mesh := false
			for index in mesh.mesh.get_surface_count():
				var original := mesh.get_active_material(index) as StandardMaterial3D
				if original == null or not _supports_material(original):
					continue
				var material := _make_material(original, definition)
				bindings.append({"mesh": mesh, "surface": index, "material": material,
					"original": original, "override": mesh.get_surface_override_material(index), "margin": mesh.extra_cull_margin})
				mesh.set_surface_override_material(index, material)
				bound_mesh = true
			if bound_mesh:
				mesh.extra_cull_margin = maxf(mesh.extra_cull_margin, MAX_AMPLITUDE + 0.004)
				var local_bounds: AABB = (asset.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
				bounds = local_bounds if first else bounds.merge(local_bounds)
				first = false
		if bindings.is_empty():
			continue
		var notifier := VisibleOnScreenNotifier3D.new()
		notifier.name = "HomeBreezeVisibility"
		notifier.aabb = bounds.grow(MAX_AMPLITUDE + 0.004)
		asset.add_child(notifier)
		var group := {"id": str(definition.id), "asset": asset, "bindings": bindings, "notifier": notifier, "on_screen": false}
		_groups.append(group)
		notifier.screen_entered.connect(_set_group_on_screen.bind(str(definition.id), true))
		notifier.screen_exited.connect(_set_group_on_screen.bind(str(definition.id), false))
		asset.visibility_changed.connect(_refresh_activity)
	_refresh_activity()


static func _supports_material(material: StandardMaterial3D) -> bool:
	# Fail closed instead of silently dropping alpha, emission, clearcoat,
	# roughness textures, UV2, or any other unimplemented authored feature.
	if material.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or material.cull_mode != BaseMaterial3D.CULL_DISABLED or material.albedo_color.a != 1.0:
		return false
	if material.texture_filter not in [BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC]:
		return false
	var defaults := StandardMaterial3D.new()
	for property: Dictionary in material.get_property_list():
		var key := str(property.name)
		if not (int(property.usage) & PROPERTY_USAGE_STORAGE) or key.begins_with("resource_") or key.begins_with("metadata/") or key in COPIED_PROPERTIES:
			continue
		if material.get(key) != defaults.get(key):
			return false
	return true


func _make_material(original: StandardMaterial3D, definition: Dictionary) -> ShaderMaterial:
	var key := "%d:%s" % [original.texture_filter, original.texture_repeat]
	if not _shader_cache.has(key):
		var code := WindShader.code
		if original.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
			code = code.replace("filter_linear_mipmap_anisotropic", "filter_linear_mipmap")
		if original.texture_repeat:
			code = code.replace("repeat_disable", "repeat_enable")
		var shader := Shader.new()
		shader.code = code
		_shader_cache[key] = shader
	var material := ShaderMaterial.new()
	material.shader = _shader_cache[key]
	material.resource_name = original.resource_name
	material.render_priority = original.render_priority
	material.set_shader_parameter("base_color", original.albedo_color)
	material.set_shader_parameter("base_map", original.albedo_texture)
	material.set_shader_parameter("normal_map", original.normal_texture)
	material.set_shader_parameter("has_base_map", original.albedo_texture != null)
	material.set_shader_parameter("has_normal_map", original.normal_enabled and original.normal_texture != null)
	material.set_shader_parameter("use_vertex_color", original.vertex_color_use_as_albedo)
	material.set_shader_parameter("vertex_color_srgb", original.vertex_color_is_srgb)
	material.set_shader_parameter("surface_roughness", original.roughness)
	material.set_shader_parameter("surface_metallic", original.metallic)
	material.set_shader_parameter("surface_specular", original.metallic_specular)
	material.set_shader_parameter("normal_strength", original.normal_scale)
	material.set_shader_parameter("uv_scale", Vector2(original.uv1_scale.x, original.uv1_scale.y))
	material.set_shader_parameter("uv_offset", Vector2(original.uv1_offset.x, original.uv1_offset.y))
	material.set_shader_parameter("wind_amplitude", float(definition.amplitude))
	material.set_shader_parameter("wind_seed", float(definition.seed))
	material.set_shader_parameter("anchor_height", float(definition.anchor))
	material.set_shader_parameter("bend_height", float(definition.height))
	material.set_shader_parameter("wind_direction", definition.direction)
	material.set_shader_parameter("front_palms", str(definition.id) == "front")
	material.set_shader_parameter("wind_phase", _phase)
	material.set_shader_parameter("wind_strength", 0.0 if _quality == "quiet" else _strength)
	return material


func set_weather(mode: String) -> void:
	if not WEATHER_STRENGTH.has(mode) or mode == _weather:
		return
	_weather = mode
	_refresh_activity()


func set_quality(profile: String) -> void:
	if profile not in ["detailed", "balanced", "quiet"] or profile == _quality:
		return
	_quality = profile
	for group: Dictionary in _groups:
		for binding: Dictionary in group.bindings:
			(binding.material as ShaderMaterial).set_shader_parameter("wind_strength", 0.0 if profile == "quiet" else _strength)
	_refresh_activity()


func set_app_active(active: bool) -> void:
	_focused = active
	_refresh_activity()


func set_room(_id: String) -> void:
	# The world's actual visibility includes courtyard/window context. Duplicating
	# its room map here would incorrectly freeze plants seen through those windows.
	_refresh_activity()


func _set_group_on_screen(id: String, visible: bool) -> void:
	for group: Dictionary in _groups:
		if str(group.id) == id:
			group.on_screen = visible
			break
	_refresh_activity()


func _refresh_activity() -> void:
	_active_ids.clear()
	if _focused and _quality != "quiet":
		for group: Dictionary in _groups:
			if bool(group.on_screen) and is_instance_valid(group.asset) and (group.asset as Node3D).is_visible_in_tree():
				_active_ids.append(str(group.id))
	_clock = 0.0
	set_process(not _active_ids.is_empty())


func _process(delta: float) -> void:
	if _active_ids.is_empty() or not _focused or _quality == "quiet":
		return
	_clock += delta
	if _clock + 0.000001 < 1.0 / MAX_HZ:
		return
	var elapsed := _clock
	_clock = 0.0
	_phase = fmod(_phase + minf(elapsed, 0.1) * 0.65, TAU)
	_strength = move_toward(_strength, float(WEATHER_STRENGTH[_weather]), minf(elapsed, 0.1) * 0.6)
	for group: Dictionary in _groups:
		if str(group.id) not in _active_ids:
			continue
		for binding: Dictionary in group.bindings:
			var material: ShaderMaterial = binding.material
			material.set_shader_parameter("wind_phase", _phase)
			material.set_shader_parameter("wind_strength", _strength)
	_phase_updates += 1


func get_state() -> Dictionary:
	var surface_count := 0
	for group: Dictionary in _groups:
		surface_count += group.bindings.size()
	return {"weather": _weather, "quality": _quality, "bound_surfaces": surface_count,
		"active_collections": _active_ids.duplicate(), "phase_updates": _phase_updates,
		"phase": _phase, "strength": _strength, "max_hz": MAX_HZ, "max_amplitude_m": MAX_AMPLITUDE}


func get_dynamic_bounds() -> Array[AABB]:
	var result: Array[AABB] = []
	if not _focused or _quality == "quiet":
		return result
	for group: Dictionary in _groups:
		if str(group.id) in _active_ids and is_instance_valid(group.asset) and (group.asset as Node3D).is_visible_in_tree():
			result.append((group.asset as Node3D).global_transform * (group.notifier as VisibleOnScreenNotifier3D).aabb)
	return result


func _release_bindings() -> void:
	set_process(false)
	for group: Dictionary in _groups:
		for binding: Dictionary in group.bindings:
			if is_instance_valid(binding.mesh):
				(binding.mesh as MeshInstance3D).set_surface_override_material(int(binding.surface), binding.override)
				(binding.mesh as MeshInstance3D).extra_cull_margin = float(binding.margin)
		if is_instance_valid(group.asset) and (group.asset as Node3D).visibility_changed.is_connected(_refresh_activity):
			(group.asset as Node3D).visibility_changed.disconnect(_refresh_activity)
		if is_instance_valid(group.notifier):
			(group.notifier as Node).queue_free()
	_groups.clear()
	_active_ids.clear()
	_shader_cache.clear()
	_world = null


func _exit_tree() -> void:
	_release_bindings()
