extends SceneTree
## The room's real exterior must survive isolation without changing physics.

var _app: Node3D
var _checks := 0
var _failures := 0


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--no-save") or not OS.get_cmdline_user_args().has("--no-restore"):
		quit(2)
		return
	create_timer(40.0).timeout.connect(func():
		printerr("Living context validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	_check(_app._world_ready, "The real application builds with the architectural finishes")
	var world: Node3D = _app.world
	var original_bounds: AABB = world.get_home_bounds()
	var glass := _architecture("Vidro alto frontal")
	var garden := _architecture("Jardim e acesso frontal — extensão estimada por foto")
	_check(not glass.is_empty() and not garden.is_empty(), "The existing glass and garden retain their source identities")
	if glass.is_empty() or garden.is_empty():
		_finish()
		return
	var glass_surface: MeshInstance3D = glass.visual
	_check(glass_surface.mesh is QuadMesh, "The tall pane has one optical surface rather than a stacked transparent box")
	_check(glass_surface.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "The clear pane does not cast an opaque wall shadow")
	_check(glass_surface.material_override.albedo_color.a < 0.12, "Clear glazing leaves the original exterior legible")
	var glass_shape: CollisionShape3D
	for child: Node in glass.body.get_children():
		if child is CollisionShape3D:
			glass_shape = child
	_check(glass_shape != null and glass_shape.shape is BoxShape3D and glass_shape.shape.size.is_equal_approx(glass.size), "Glazing retains the source's full physical thickness and dimensions")
	world.set_room("living")
	world.set_walls_mode("full")
	world.set_roof_visible(true)
	_check(garden.visual.is_visible_in_tree(), "Living isolation retains the actual front garden")
	_check(garden.visual.mesh.size.is_equal_approx(garden.size) and garden.visual.position.is_zero_approx(), "The garden keeps its original finite footprint without being clipped to the room")
	var site := _static("res://assets/legacy/facade-site.glb")
	var plants := _static("res://assets/legacy/fixed-facade.glb")
	var details := _static("res://assets/legacy/facade-details.glb")
	_check(site.is_visible_in_tree() and plants.is_visible_in_tree(), "The original path and planting are visible through the living window")
	_test_source_colors(world)
	_check(details.find_child("Surface_4", true, false).is_visible_in_tree(), "The original stone sill remains visible once, from the source asset")
	_check(not details.find_child("Surface_0", true, false).is_visible_in_tree(), "Isolating the living room does not expose unrelated entry and garage woodwork")
	_check(not _static("res://assets/legacy/fixed-office.glb").is_visible_in_tree(), "Exterior context does not accidentally enable furniture from another room")
	_check(world._living_architecture.get_node("CeilingFinishes").is_visible_in_tree(), "Full walls and roof show their matching ceiling joints")
	world.set_roof_visible(false)
	_check(not world._living_architecture.get_node("CeilingFinishes").is_visible_in_tree(), "Removing the roof removes its finish without leaving floating joints")
	world.set_walls_mode("hidden")
	_check(not world._curtains.is_visible_in_tree(), "Hiding walls removes the curtain and its rail")
	_check(not world._living_architecture.get_node("WindowFinishes").is_visible_in_tree(), "Window framing follows the wall presentation")
	_check(world._living_architecture.get_node("FloorFinishes").is_visible_in_tree(), "The floor finish remains available in a cutaway")
	await physics_frame
	var center: Vector3 = glass.center
	var ray := PhysicsRayQueryParameters3D.create(center + Vector3(0, 0, -0.20), center + Vector3(0, 0, 0.20), 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
	_check(not hit.is_empty() and hit.collider == glass.body, "The physical pane still blocks passage after a visual cutaway")
	world.set_room("office")
	_check(not garden.visual.is_visible_in_tree() and not site.is_visible_in_tree() and not plants.is_visible_in_tree(), "Changing rooms releases living-specific exterior visibility")
	_check(not world._living_architecture.get_node("FloorFinishes").is_visible_in_tree(), "Living finishes do not leak into another isolated room")
	world.set_room("facade")
	world.set_walls_mode("full")
	_check(details.find_child("Surface_0", true, false).is_visible_in_tree(), "Returning to the facade restores all original facade details")
	_check(world._living_architecture.get_node("WindowFinishes").is_visible_in_tree(), "The same window frame can be seen from outside")
	world.set_room("all")
	_check(garden.visual.mesh.size.is_equal_approx(garden.size), "Returning to the house preserves the garden dimensions")
	_check(world.get_home_bounds() == original_bounds, "Visual context does not change camera framing or world limits")
	_check(_app._lighting.environment.background_mode == Environment.BG_SKY, "The existing procedural sky supplies the window's horizon")
	_check(world._front_light_materials.size() == 1, "Only the existing front-path strip receives an emissive finish")
	_app.set_lighting_preset("night", false, true)
	_check(world._front_light_materials[0].emission_energy_multiplier > 0.0, "Night enables the original path strip")
	_app.set_lighting_preset("day", false, true)
	_check(is_zero_approx(world._front_light_materials[0].emission_energy_multiplier), "Day switches off the strip through the real app lighting control")
	_finish()


func _test_source_colors(world: Node3D) -> void:
	var found := 0
	var restored := true
	var independent := true
	for asset: Dictionary in world._static_assets:
		for mesh: MeshInstance3D in asset.node.find_children("*", "MeshInstance3D", true, false):
			# Authored source geometry is ArrayMesh; fixture bulbs may be procedural.
			if not mesh.mesh is ArrayMesh:
				continue
			for index in mesh.mesh.get_surface_count():
				if not (mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_COLOR):
					continue
				found += 1
				var active := mesh.get_active_material(index)
				var linear_vertex_albedo := false
				if active is StandardMaterial3D:
					linear_vertex_albedo = active.vertex_color_use_as_albedo and not active.vertex_color_is_srgb
				elif active is ShaderMaterial:
					# Only the actual owned HomeVegetation binding may replace a
					# standard material, with its exact shader and linear colors.
					for group: Dictionary in _app._vegetation._groups:
						for binding: Dictionary in group.bindings:
							if binding.mesh != mesh or binding.surface != index or binding.material != active:
								continue
							var original: StandardMaterial3D = binding.original
							var expected_code := HomeVegetation.WindShader.code
							if original.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS:
								expected_code = expected_code.replace("filter_linear_mipmap_anisotropic", "filter_linear_mipmap")
							if original.texture_repeat:
								expected_code = expected_code.replace("repeat_disable", "repeat_enable")
							linear_vertex_albedo = active.shader != null and active.shader.code == expected_code \
								and active.get_shader_parameter("use_vertex_color") == true \
								and active.get_shader_parameter("vertex_color_srgb") == false
							independent = independent and active != original and active == mesh.get_surface_override_material(index)
				restored = restored and linear_vertex_albedo
				independent = independent and active != mesh.mesh.surface_get_material(index)
	_check(found > 0 and restored, "Static source colors render as linear vertex albedo instead of white foliage and joinery")
	_check(independent, "Restoring static colors does not mutate the shared imported materials")
	for path in ["res://assets/legacy/fixed-living.glb", "res://assets/living/living-wall-details.glb", "res://assets/legacy/fixed-facade.glb"]:
		var foliage: MeshInstance3D = _static(path).find_child("VisualOnly_Foliage_*", true, false)
		var colors: PackedColorArray = foliage.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
		var average := Color(0, 0, 0, 0)
		for color in colors:
			average += color
		average /= float(colors.size())
		_check(average.g > average.r and average.g > average.b and average.g < 0.65,
			"The restored leaves retain the original green palette in " + path)


func _architecture(source_name: String) -> Dictionary:
	for item: Dictionary in _app.world._architecture:
		if str(item.source.name) == source_name:
			return item
	return {}


func _static(path: String) -> Node3D:
	path = _app.world.resolve_static_asset_path(path)
	for item: Dictionary in _app.world._static_assets:
		if item.path == path:
			return item.node
	return null


func _finish() -> void:
	_app.queue_free()
	await process_frame
	print("Home living context: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
