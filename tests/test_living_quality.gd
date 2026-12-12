extends SceneTree
## Load the production world and check the reviewed asset/material contract.
## This suite does not read or write user saves or depend on a rendered frame.

const WorldScript = preload("res://scripts/world/world_builder.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	create_timer(40.0).timeout.connect(func():
		printerr("FAIL: reviewed living asset validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	var world := WorldScript.new()
	root.add_child(world)
	_check(world.build_world(), "The production world builds with reviewed assets")
	await process_frame
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/living_assets.json"))
	var objects: Dictionary = world.get_objects()
	var actual_triangles := 0
	var actual_surfaces := 0
	var checked_textures: Dictionary = {}
	for id: String in manifest.objects:
		var object: HomeObject = objects[id]
		var entry: Dictionary = manifest.objects[id]
		_check(object.source_data.get("material_profile") == "living_reviewed", "Authored PBR is selected for " + id)
		_check(object.source_data.get("tint_materials") == entry.tint_materials, "All intended tint surfaces are wired for " + id)
		var bounds_min: Array = entry.local_bounds.min
		var bounds_max: Array = entry.local_bounds.max
		var expected := AABB(Vector3(bounds_min[0], bounds_min[1], bounds_min[2]),
			Vector3(bounds_max[0] - bounds_min[0], bounds_max[1] - bounds_min[1], bounds_max[2] - bounds_min[2]))
		_check(object.local_bounds.position.distance_to(expected.position) < 0.003 and object.local_bounds.size.distance_to(expected.size) < 0.004,
			"The imported pivot and envelope agree with decoded source geometry: " + id)
		var triangles := 0
		for mesh: MeshInstance3D in object.visual.find_children("*", "MeshInstance3D", true, false):
			triangles += mesh.mesh.get_faces().size() / 3
			actual_surfaces += mesh.mesh.get_surface_count()
			for index in mesh.mesh.get_surface_count():
				var authored: StandardMaterial3D = mesh.mesh.surface_get_material(index)
				var active: StandardMaterial3D = mesh.get_active_material(index)
				_check(active != authored, "Editing has a local material instance: " + id + "/" + active.resource_name)
				_check(active.albedo_texture == authored.albedo_texture and active.normal_texture == authored.normal_texture and active.roughness_texture == authored.roughness_texture,
					"The authored color, normal and roughness maps survive runtime setup: " + id + "/" + active.resource_name)
				_check(active.uv1_scale == authored.uv1_scale and active.roughness_texture_channel == authored.roughness_texture_channel,
					"Directional UVs and packed roughness channels are preserved: " + id + "/" + active.resource_name)
				for texture: Texture2D in [active.albedo_texture, active.normal_texture, active.roughness_texture]:
					if texture != null and not checked_textures.has(texture.get_instance_id()):
						checked_textures[texture.get_instance_id()] = true
						var pixels: Image = texture.get_image()
						_check(pixels != null and pixels.has_mipmaps(),
							"Embedded detail has imported mipmaps for stable distance filtering: " + id + "/" + active.resource_name)
		_check(triangles == int(entry.triangles), "Triangle accounting matches the real imported mesh: " + id)
		_check(triangles < 120000, "The close-up template remains bounded: " + id)
		actual_triangles += triangles
	_check(actual_triangles == int(manifest.instanced_triangles) and actual_triangles < 260000, "The complete living set has a measured, bounded geometry count")
	_check(actual_surfaces <= 40, "Joining by material keeps the living set under forty surfaces")
	var chair: HomeObject = objects["living-chair"]
	var second_chair: HomeObject = objects["living-chair-b"]
	var original := _colors(chair)
	var second_original := _colors(second_chair)
	var selected_color := Color("68816c")
	chair.set_tint(selected_color)
	var changed := _colors(chair)
	_check(changed.terracotta == selected_color and changed.terracotta_soft == selected_color,
		"Changing leather color reaches both the firm and softened leather surfaces")
	_check(changed.base_metal == original.base_metal and changed.leather_stitch == original.leather_stitch and changed.rubber == original.rubber,
		"Leather recoloring preserves metal, thread and rubber accents")
	_check(_colors(second_chair) == second_original, "A shared chair GLB does not share mutable tint state")
	chair.clear_tint()
	_check(_colors(chair) == original, "Reset restores each authored leather tone exactly")
	var coffee: HomeObject = objects["living-coffee"]
	var coffee_original := _colors(coffee)
	coffee.set_tint(Color("78604a"))
	var coffee_changed := _colors(coffee)
	_check(coffee_changed.oak == Color("78604a") and coffee_changed.oak_vertical == Color("78604a"), "Table recoloring follows both grain orientations")
	_check(coffee_changed.ceramic == coffee_original.ceramic and coffee_changed.book_cover == coffee_original.book_cover,
		"Changing wood color preserves the book and pottery")
	coffee.clear_tint()
	var sofa: HomeObject = objects["living-sofa"]
	_check(sofa.local_bounds.end.z < 0.537, "The richer back cushion stays within the existing console clearance")
	world.queue_free()
	await process_frame
	print("Reviewed living assets: %d checks, %d failures." % [_checks, _failures])
	quit(1 if _failures else 0)


func _colors(object: HomeObject) -> Dictionary:
	var result := {}
	for mesh: MeshInstance3D in object.visual.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var material: StandardMaterial3D = mesh.get_active_material(index)
			result[material.resource_name] = material.albedo_color
	return result


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
