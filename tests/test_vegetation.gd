extends SceneTree
## Production asset/material binding, unchanged geometry/physics and bounded
## scheduling. Notifier callbacks are explicit in headless; image deformation
## requires separate graphical captures and does not establish Mac performance.

const WorldScript = preload("res://scripts/world/world_builder.gd")
const VegetationScript = preload("res://scripts/world/home_vegetation.gd")
var _checks := 0
var _failures := 0
var _world: HomeWorld
var _wind: HomeVegetation
var _before: Array[Dictionary] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(50.0).timeout.connect(func():
		printerr("FAIL: vegetation validation timed out")
		quit(1))
	_world = WorldScript.new()
	root.add_child(_world)
	_check(_world.build_world(), "The production world builds before adding breeze")
	await process_frame
	await physics_frame
	for mesh: MeshInstance3D in _world.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for index in mesh.mesh.get_surface_count():
			_before.append({"mesh": mesh, "surface": index, "resource": mesh.mesh, "material": mesh.get_active_material(index),
				"shadow": mesh.cast_shadow, "layers": mesh.layers, "margin": mesh.extra_cull_margin})
	var colliders := _world.find_children("*", "CollisionShape3D", true, false).size()
	var object_states := {}
	for id: String in _world.get_objects():
		object_states[id] = _world.get_objects()[id].get_state().duplicate(true)
	_wind = VegetationScript.new()
	root.add_child(_wind)
	_wind.configure(_world)
	_check(_wind.get_state().bound_surfaces == 16 and _wind._groups.size() == 4, "Exactly sixteen outdoor surfaces in four reviewed collections bind")
	_check(_world.find_children("HomeBreezeVisibility", "VisibleOnScreenNotifier3D", true, false).size() == 4, "Visibility adds four bounded notifiers, never per-leaf scene nodes")
	_check(not _wind.is_processing() and _wind.get_dynamic_bounds().is_empty(), "Without a visible camera collection, breeze has no process loop or dynamic bounds")
	_check(_world.find_children("*", "CollisionShape3D", true, false).size() == colliders, "Breeze adds no physics shapes")
	var same_objects := true
	for id: String in object_states:
		same_objects = same_objects and _world.get_objects()[id].get_state() == object_states[id]
	_check(same_objects, "Every furniture identity and saved transform/tint remains unchanged")
	_test_material_binding()
	_test_unsupported_materials()
	_test_visibility_and_budget()
	_wind.configure(_world)
	_check(_wind.get_state().bound_surfaces == 16 and _world.find_children("HomeBreezeVisibility", "VisibleOnScreenNotifier3D", true, false).size() == 4, "Configuring the same world twice does not duplicate bindings or notifiers")
	_wind.queue_free()
	await process_frame
	await process_frame
	var restored := true
	for entry: Dictionary in _before:
		restored = restored and entry.mesh.mesh == entry.resource and entry.mesh.get_active_material(entry.surface) == entry.material and is_equal_approx(entry.mesh.extra_cull_margin, entry.margin)
	_check(restored, "Removing the controller restores every original material, mesh and culling margin")
	_check(_world.find_children("HomeBreezeVisibility", "VisibleOnScreenNotifier3D", true, false).is_empty(), "Removing the controller cleans up its visibility nodes")
	_world.queue_free()
	await process_frame
	print("Vegetation: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_material_binding() -> void:
	var ids := {}
	var changed := 0
	var mapped := 0
	for group: Dictionary in _wind._groups:
		for binding: Dictionary in group.bindings:
			var original: StandardMaterial3D = binding.original
			var material: ShaderMaterial = binding.material
			ids[material.get_instance_id()] = true
			if original.albedo_texture != null:
				mapped += 1
			_check(material.get_shader_parameter("base_color") == original.albedo_color and is_equal_approx(material.get_shader_parameter("surface_roughness"), original.roughness), "The authored base colour and roughness survive: " + original.resource_name)
			_check(material.get_shader_parameter("base_map") == original.albedo_texture and material.get_shader_parameter("normal_map") == original.normal_texture and is_equal_approx(material.get_shader_parameter("normal_strength"), original.normal_scale), "Original PBR image resources and normal strength stay shared: " + original.resource_name)
			_check(material.get_shader_parameter("use_vertex_color") == original.vertex_color_use_as_albedo and material.get_shader_parameter("vertex_color_srgb") == original.vertex_color_is_srgb, "Linear vertex colours retain the exact imported interpretation: " + original.resource_name)
			_check(material.shader.code.contains("repeat_enable") == original.texture_repeat and material.shader.code.contains("filter_linear_mipmap_anisotropic") == (original.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC), "Map wrapping and anisotropy match the original material: " + original.resource_name)
			_check(material.shader.code.contains("depth_draw_opaque, cull_disabled") and not material.shader.code.contains("TIME"), "Double-sided opaque rendering uses controlled phase rather than a global time clock")
	_check(ids.size() == 16 and mapped == 10, "Every bound surface owns a material; ten retain actual image maps")
	var all_meshes_unchanged := true
	var nonplants_unchanged := true
	for entry: Dictionary in _before:
		var active: Material = entry.mesh.get_active_material(entry.surface)
		all_meshes_unchanged = all_meshes_unchanged and entry.mesh.mesh == entry.resource and entry.mesh.cast_shadow == entry.shadow and entry.mesh.layers == entry.layers
		if active != entry.material:
			changed += 1
			nonplants_unchanged = nonplants_unchanged and active is ShaderMaterial and ids.has(active.get_instance_id())
	_check(changed == 16 and nonplants_unchanged, "Stone, gravel, soil, pavement, lights and all indoor plants keep their original materials")
	_check(all_meshes_unchanged, "No source mesh, shadow mode or rendering layer changes")
	var first: ShaderMaterial = _wind._groups[0].bindings[0].material
	var original: StandardMaterial3D = _wind._groups[0].bindings[0].original
	var next: ShaderMaterial = _wind._groups[0].bindings[1].material
	var color: Color = next.get_shader_parameter("base_color")
	first.set_shader_parameter("base_color", Color("76422f"))
	_check(next.get_shader_parameter("base_color") == color and original.albedo_color != Color("76422f"), "A runtime material change cannot recolour its neighbor or the imported source")
	first.set_shader_parameter("base_color", original.albedo_color)
	var patio: Dictionary = _find_group("patio")
	_check(patio.bindings.size() == 2 and (patio.bindings[0].material as ShaderMaterial).get_shader_parameter("wind_direction") == Vector2(1, 0), "Patio leaves and stems share pure X motion, preserving their bathroom-wall Z clipping")
	var front: Dictionary = _find_group("front")
	_check(front.bindings.size() == 1 and str(front.bindings[0].mesh.name) == "Surface_4" and (front.bindings[0].material as ShaderMaterial).get_shader_parameter("front_palms"), "Only the front foliage batch receives crown-anchored palm bending")


func _test_unsupported_materials() -> void:
	var source: StandardMaterial3D = _wind._groups[0].bindings[0].original
	_check(VegetationScript._supports_material(source), "The original reviewed leaf finish matches the narrow shader contract")
	var future: StandardMaterial3D = source.duplicate()
	future.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_check(not VegetationScript._supports_material(future), "A future alpha material stays intact instead of silently becoming opaque")
	future = source.duplicate()
	future.clearcoat_enabled = true
	_check(not VegetationScript._supports_material(future), "An unsupported clearcoat finish is kept intact instead of losing its layer")
	future = source.duplicate()
	future.roughness_texture = source.albedo_texture
	_check(not VegetationScript._supports_material(future), "An unsupported roughness map is kept instead of being replaced by a scalar")
	future = source.duplicate()
	future.emission_enabled = true
	_check(not VegetationScript._supports_material(future), "An emissive fixture cannot accidentally enter the vegetation shader")


func _test_visibility_and_budget() -> void:
	# Headless has no culling cameras. Exercise exactly the signal endpoints
	# produced by actual VisibleOnScreenNotifier3D nodes in the graphical app.
	for definition: Dictionary in VegetationScript.COLLECTIONS:
		_wind._set_group_on_screen(str(definition.id), true)
	_wind.set_process(false)
	_check(_wind.get_dynamic_bounds().size() == 4, "Four on-screen outdoor collections supply four global mirror-refresh bounds")
	var initial: int = _wind._phase_updates
	for frame in range(240):
		_wind._process(1.0 / 120.0)
	_check(_wind._phase_updates - initial == 60, "A 120 Hz scene requests exactly thirty breeze phase updates per second")
	var clear_strength: float = _wind._strength
	_wind.set_weather("rain")
	_wind.set_process(false)
	for frame in range(240):
		_wind._process(1.0 / 120.0)
	_check(clear_strength == 0.45 and is_equal_approx(_wind._strength, 1.0), "Rain smoothly increases the bounded breeze from its subtle clear-weather level")
	_wind.set_weather("invalid")
	_check(_wind.get_state().weather == "rain", "Unknown weather cannot introduce an unbounded wind strength")
	_world.set_room("office")
	_wind.set_room("office")
	_wind.set_process(false)
	_check(_wind.get_state().active_collections == ["winter-planting", "winter-tree"], "The office retains only the planting seen through its winter-garden window")
	_check(_wind.get_dynamic_bounds().size() == 2, "Dynamic bounds follow the world's actual window context")
	_world.set_room("living")
	_wind.set_room("living")
	_wind.set_process(false)
	_check(_wind.get_state().active_collections == ["front"], "Living isolation retains the existing front garden as moving context")
	_world.set_room("guestBath")
	_wind.set_room("guestBath")
	initial = _wind._phase_updates
	var phase: float = _wind._phase
	_wind._process(10.0)
	_check(not _wind.is_processing() and _wind._phase_updates == initial and _wind._phase == phase and _wind.get_dynamic_bounds().is_empty(), "An isolated room with no visible plants has no phase work or dynamic bounds")
	_world.set_room("all")
	_wind.set_room("all")
	_wind.set_quality("quiet")
	var all_still := true
	for group: Dictionary in _wind._groups:
		for binding: Dictionary in group.bindings:
			all_still = all_still and (binding.material as ShaderMaterial).get_shader_parameter("wind_strength") == 0.0
	_wind._process(1.0)
	_check(all_still and not _wind.is_processing() and _wind._phase_updates == initial and _wind.get_dynamic_bounds().is_empty(), "Quiet restores the static authored pose and stops all breeze updates")
	_wind.set_quality("balanced")
	_wind.set_process(false)
	_check(_wind.get_state().active_collections.size() == 4, "Balanced reuses the same explicit collections")
	_wind.set_app_active(false)
	phase = _wind._phase
	_wind._process(4.0)
	_check(not _wind.is_processing() and _wind._phase == phase and _wind.get_dynamic_bounds().is_empty(), "Background windows freeze the current pose without advancing time or refreshing mirrors")
	_wind.set_app_active(true)
	_wind.set_process(false)
	_wind._process(1.0 / 30.0)
	_check(_wind._phase_updates == initial + 1 and absf(_wind._phase - phase) < 0.03, "Foreground return advances one small bounded step, not the hidden elapsed time")
	for definition: Dictionary in VegetationScript.COLLECTIONS:
		_wind._set_group_on_screen(str(definition.id), false)
	_check(not _wind.is_processing() and _wind.get_dynamic_bounds().is_empty(), "Camera culling alone stops phase work when all four collections leave the view")


func _find_group(id: String) -> Dictionary:
	for group: Dictionary in _wind._groups:
		if str(group.id) == id:
			return group
	return {}


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
