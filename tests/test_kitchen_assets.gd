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
	_check(manifest.schema_version == 1 and manifest.assets.size() == 4, "The same kitchen has one fixed assembly and three authored moving drawers")
	_check(manifest.objects.is_empty(), "Existing movable furniture identities are unchanged")
	_check(manifest.replaced_architecture.size() == 15, "All fifteen former built-in boxes have exact replacement signatures")
	_check(manifest.replaced_static.size() == 1 and str(manifest.replaced_static[0].replacement).is_empty(), "The entire old detail batch is replaced rather than overlaid")
	var triangles := 0
	var surfaces := 0
	var unique_meshes: Dictionary = {}
	var unique_maps: Dictionary = {}
	var mipmapped := true
	var all_uvs := true
	var normal_maps := 0
	var repeated_stool_meshes := 0
	for entry: Dictionary in manifest.assets:
		var visual: Node3D = load(entry.asset).instantiate()
		root.add_child(visual)
		var bounds := AABB()
		var first := true
		var asset_triangles := 0
		var asset_surfaces := 0
		for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			var relative: Transform3D = visual.global_transform.affine_inverse() * mesh.global_transform
			var measured: AABB = relative * mesh.mesh.get_aabb()
			bounds = measured if first else bounds.merge(measured)
			first = false
			asset_triangles += mesh.mesh.get_faces().size() / 3
			asset_surfaces += mesh.mesh.get_surface_count()
			if unique_meshes.has(mesh.mesh.get_instance_id()):
				repeated_stool_meshes += 1
			unique_meshes[mesh.mesh.get_instance_id()] = mesh.mesh
			for index in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(index) as StandardMaterial3D
				_check(material != null, "The source kitchen surface remains a PBR material: " + str(entry.id))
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
		triangles += asset_triangles
		surfaces += asset_surfaces
		_check(asset_triangles == int(entry.triangles) and asset_surfaces == int(entry.surface_count), "The actual imported geometry agrees with its authored budget: " + str(entry.id))
		var expected := AABB(_v(entry.local_bounds.min), _v(entry.local_bounds.max) - _v(entry.local_bounds.min))
		_check(bounds.position.distance_to(expected.position) < .002 and bounds.end.distance_to(expected.end) < .002, "The review stays at its exact authored world coordinates: " + str(entry.id))
		_check(visual.find_children("*", "CollisionObject3D", true, false).is_empty(), "An imported model cannot silently introduce duplicate physics: " + str(entry.id))
		if str(entry.id) != "kitchen-fittings":
			_check(int(entry.texture_count) == 3 and int(entry.bytes) < 300000, "A split drawer keeps only its three required maps, not the entire kitchen payload")
		visual.free()
	_check(triangles == 116452 and triangles == int(manifest.budget.triangles) and triangles <= int(manifest.budget.max_triangles), "The complete imported kitchen fits its 117k-triangle budget")
	_check(surfaces == 51 and surfaces == int(manifest.budget.surfaces), "The three moving drawers add only nine material surfaces")
	_check(unique_meshes.size() == 41 and repeated_stool_meshes == 10, "Three stools still share all five original meshes")
	_check(unique_maps.size() == 19 and mipmapped, "All nineteen authored texture maps retain import-time mipmaps")
	_check(normal_maps > 0 and all_uvs, "Directional wood, metal and fabric retain their authored UVs and relief")
	var proof: Dictionary = manifest.source_partition
	_check(int(proof.retained_source_triangles) + int(proof.moved_front_triangles) + int(proof.retired_solid_triangles) == int(proof.source_triangles), "Every source triangle is retained, moved verbatim or accounted for in the retired hidden solid")
	_check(int(proof.retired_solid_triangles) == 12 and int(proof.moved_front_triangles) == 972 and proof.source_attributes_retained_exactly, "Only the twelve-triangle hidden carcass is remodeled; existing front attributes are preserved")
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
		_check(collision != null and collision.get_child_count() == int(manifest.budget.fixed_box_colliders), "Fixed cabinetry uses authored simple solids around its open central cavity")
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
	await _test_drawer_solids(world, manifest)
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


func _test_drawer_solids(world: HomeWorld, manifest: Dictionary) -> void:
	_check(manifest.fixtures.size() == 3, "Only the three existing central island drawers become interactive")
	var entries: Dictionary = {}
	for entry: Dictionary in manifest.assets:
		entries[str(entry.id)] = entry
	for definition: Dictionary in manifest.fixtures:
		var id := str(definition.id)
		var drawer := world.get_node_or_null(id) as Node3D
		_check(drawer != null and definition.type == "slide" and not definition.default_active, "An authored drawer starts in the original closed pose: " + id)
		if drawer == null:
			continue
		var entry: Dictionary = entries[id]
		_check(drawer.get_node("FixedCollision").get_child_count() == 6, "Front, pull and four box panels have tight physical parts: " + id)
		var low := float(definition.interaction_bounds.min[1]) + .003
		var middle := (float(entry.local_bounds.min[1]) + float(entry.local_bounds.max[1])) * .5
		var cavity := _ray(Vector3(4.05, low + .13, 11.76), Vector3(4.05, low + .01, 11.76))
		_check(not cavity.is_empty() and absf(float(cavity.position.y) - (low + .036)) < .002, "A vertical ray crosses the actual hollow drawer and reaches its thin bottom: " + id)
		var front := _ray(Vector3(3.65, middle, 11.76), Vector3(4.0, middle, 11.76))
		_check(not front.is_empty() and float(front.position.x) < 3.82, "The closed front is physically present: " + id)
		drawer.position += _v(definition.offset)
		await physics_frame
		await physics_frame
		var extended_bottom := _ray(Vector3(3.60, 1.1, 11.76), Vector3(3.60, .05, 11.76))
		_check(not extended_bottom.is_empty() and absf(float(extended_bottom.position.y) - (low + .036)) < .002, "The open drawer has a real empty top and its own moving bottom: " + id)
		_check(_ray(Vector3(3.70, middle, 11.76), Vector3(4.0, middle, 11.76)).is_empty(), "No old solid cabinet or ghost front fills the revealed central opening: " + id)
		drawer.position = Vector3.ZERO
		await physics_frame
		await physics_frame
	for z in [10.96, 12.56]:
		_check(not _ray(Vector3(3.65, .55, z), Vector3(4.25, .55, z)).is_empty(), "The unopened island side bay retains its physical enclosure")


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
