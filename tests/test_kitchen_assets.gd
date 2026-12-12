extends SceneTree
## Authored kitchen imports, replacement, actual physics and independent light IDs.

const World = preload("res://scripts/world/world_builder.gd")
const Lighting = preload("res://scripts/world/home_lighting.gd")
const MANIFEST := "res://data/kitchen_assets.json"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	_check(manifest.schema_version == 1 and manifest.assets.size() == 1, "The kitchen has one authored assembly")
	_check(manifest.objects.is_empty(), "Existing movable furniture identities are unchanged")
	_check(manifest.replaced_architecture.size() == 15, "All fifteen former built-in boxes have exact replacement signatures")
	_check(manifest.replaced_static.size() == 1 and str(manifest.replaced_static[0].replacement).is_empty(), "The entire old detail batch is replaced rather than overlaid")
	var entry: Dictionary = manifest.assets[0]
	var visual: Node3D = load(entry.asset).instantiate()
	root.add_child(visual)
	var triangles := 0
	var surfaces := 0
	var unique_meshes: Dictionary = {}
	var unique_maps: Dictionary = {}
	var bounds := AABB()
	var first := true
	var mipmapped := true
	var all_uvs := true
	var normal_maps := 0
	var repeated_stool_meshes := 0
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var relative: Transform3D = visual.global_transform.affine_inverse() * mesh.global_transform
		var measured: AABB = relative * mesh.mesh.get_aabb()
		bounds = measured if first else bounds.merge(measured)
		first = false
		triangles += mesh.mesh.get_faces().size() / 3
		surfaces += mesh.mesh.get_surface_count()
		if unique_meshes.has(mesh.mesh.get_instance_id()):
			repeated_stool_meshes += 1
		unique_meshes[mesh.mesh.get_instance_id()] = mesh.mesh
		for index in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(index) as StandardMaterial3D
			_check(material != null, "The source kitchen surface remains a PBR material")
			if material == null:
				continue
			for texture in [material.albedo_texture, material.normal_texture, material.roughness_texture, material.metallic_texture]:
				if texture != null:
					var image: Image = texture.get_image()
					unique_maps[hash(image.get_data())] = true
					mipmapped = mipmapped and image.has_mipmaps()
			if material.normal_enabled and material.normal_texture != null:
				normal_maps += 1
			if material.albedo_texture != null:
				all_uvs = all_uvs and (mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_TEX_UV) != 0
	_check(triangles == 113116 and triangles == int(entry.triangles) and triangles <= int(manifest.budget.max_triangles), "The complete imported kitchen fits its 115k-triangle budget")
	_check(surfaces == 42 and surfaces == int(entry.surface_count), "The kitchen uses forty-two instanced material surfaces")
	_check(unique_meshes.size() == 32 and repeated_stool_meshes == 10, "Three stools share all five original meshes")
	_check(unique_maps.size() == 19 and mipmapped, "All nineteen authored texture maps retain import-time mipmaps")
	_check(normal_maps > 0 and all_uvs, "Directional wood, metal and fabric retain their authored UVs and relief")
	var expected := AABB(_v(entry.local_bounds.min), _v(entry.local_bounds.max) - _v(entry.local_bounds.min))
	_check(bounds.position.distance_to(expected.position) < .002 and bounds.end.distance_to(expected.end) < .002, "The review stays at its exact authored world coordinates")
	_check(visual.find_children("*", "CollisionObject3D", true, false).is_empty(), "The imported model cannot silently introduce duplicate physics")
	visual.free()
	await _test_world(manifest)
	print("Reviewed kitchen: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_world(manifest: Dictionary) -> void:
	var world := World.new()
	root.add_child(world)
	_check(world.build_world(), "The production house integrates the reviewed kitchen")
	var fixture: Node3D = world.get_node_or_null("kitchen-fittings")
	_check(fixture != null, "Only the reviewed kitchen wrapper is present")
	var old_batches := 0
	var new_batches := 0
	for node: Node in world.find_children("*", "Node3D", true, false):
		old_batches += 1 if node.scene_file_path == "res://assets/legacy/fixed-kitchen.glb" else 0
		new_batches += 1 if node.scene_file_path == "res://assets/kitchen/kitchen-fittings.glb" else 0
	_check(old_batches == 0 and new_batches == 1, "Old fittings and stools cannot remain underneath the new assembly")
	var original_boxes := 0
	for item: Dictionary in world._architecture:
		if item.source.get("group", "") == "Cozinha planejada":
			original_boxes += 1
	_check(original_boxes == 0, "Original built-in geometry is fully replaced")
	if fixture != null:
		var collision: Node = fixture.get_node_or_null("FixedCollision")
		_check(collision != null and collision.get_child_count() == int(manifest.budget.box_colliders), "Sixty-five simple solid parts replace the kitchen triangle soup")
		var simple := true
		if collision != null:
			for child: CollisionShape3D in collision.get_children():
				simple = simple and child.shape is BoxShape3D
		_check(simple, "No detailed stove, brass pins or woven stool uses per-triangle physics")
	await physics_frame
	await physics_frame
	var basin := _ray(Vector3(2.25, 1.20, 12.29), Vector3(2.25, .75, 12.29))
	_check(not basin.is_empty() and float(basin.position.y) > .78 and float(basin.position.y) < .81, "The real sink cutout reaches its bowl below the countertop")
	var counter := _ray(Vector3(2.50, 1.20, 12.29), Vector3(2.50, .75, 12.29))
	_check(not counter.is_empty() and absf(float(counter.position.y) - .98) < .012, "The stone strip beside the sink remains a solid countertop")
	_check(_ray(Vector3(4.70, .45, 11.44), Vector3(5.65, .45, 11.44)).is_empty(), "The island's open knee recess and gap between stools remain empty")
	_check(not _ray(Vector3(4.70, .45, 11.44), Vector3(4.40, .45, 11.44)).is_empty(), "The shallow island cabinetry remains solid behind the recess")
	_check(_ray(Vector3(5.19, .12, 10.98), Vector3(5.19, .12, 11.10)).is_empty(), "Space between a stool's legs is not filled by an invisible box")
	world.set_room("kitchen")
	_check(fixture != null and fixture.is_visible_in_tree(), "The whole assembly follows Kitchen isolation")
	world.set_room("office")
	_check(fixture != null and not fixture.is_visible_in_tree(), "The kitchen hides when another room is isolated")
	world.set_room("kitchen")
	var lighting := Lighting.new()
	root.add_child(lighting)
	lighting.bind_world(world)
	lighting.set_presentation("kitchen", "full", false)
	lighting.set_preset("day", true)
	for patch: Dictionary in manifest.light_fixtures:
		var id := str(patch.id)
		_check(lighting.has_light(id), "An actual reviewed diffuser owns its preserved light ID: " + id)
		if not lighting.has_light(id):
			continue
		var device: Dictionary = lighting._fixtures[id]
		_check(device.asset == "res://assets/kitchen/kitchen-fittings.glb", "The fixture binds the reviewed assembly: " + id)
		_check(device.anchor.global_position.distance_to(_v(patch.center)) < .002, "Fixture geometry and interaction anchor agree after the replacement: " + id)
		lighting.set_light_power(id, true, true)
		_check(device.light.visible and device.light.light_energy > 0, "The reviewed kitchen light can be turned on: " + id)
		lighting.set_light_power(id, false, true)
		_check(not device.light.visible and device.light.light_energy == 0, "The reviewed kitchen light can be turned off: " + id)
	var neutralized := true
	var diffuser_surfaces := 0
	if fixture != null:
		for mesh: MeshInstance3D in fixture.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(surface) as StandardMaterial3D
				if material != null and material.resource_name == "light":
					diffuser_surfaces += 1
					neutralized = neutralized and not material.emission_enabled
	_check(diffuser_surfaces == 2 and neutralized, "The authored shared diffusers have no permanent glow when all lights are off")
	lighting.free()
	world.free()
	await process_frame


func _ray(start: Vector3, finish: Vector3) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(start, finish, 1)
	return root.world_3d.direct_space_state.intersect_ray(query)


func _v(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: " + label)
