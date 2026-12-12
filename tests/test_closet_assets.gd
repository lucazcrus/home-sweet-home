extends SceneTree
## Production closet, original doorway attribute accounting, physical clearance.

const World = preload("res://scripts/world/world_builder.gd")
const Lighting = preload("res://scripts/world/home_lighting.gd")
const Interactions = preload("res://scripts/interaction/scene_interactions.gd")
const MANIFEST := "res://data/closet_assets.json"
const CONTEXT := "res://assets/bedrooms/master-context.glb"
const ORIGINAL := "res://assets/imported/primary-bedroom/fixed-master-source.glb"
var _checks := 0
var _failures := 0
var _world: HomeWorld


func _initialize() -> void:
	create_timer(90.0).timeout.connect(func():
		printerr("Closet validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	_test_source_partition(manifest)
	_test_joinery_partition(manifest)
	_check(manifest.objects.is_empty() and manifest.replaced_architecture.is_empty(), "Closet authoring does not rename furniture or replace house walls")
	_check(not manifest.design.original_wardrobe_exists, "The wardrobe is explicitly recorded as a new design, absent from the historical source")
	_world = World.new()
	root.add_child(_world)
	_check(_world.build_world(), "The production world integrates the closet manifest")
	await process_frame
	await physics_frame
	await physics_frame
	var total_triangles := 0
	var total_surfaces := 0
	for entry: Dictionary in manifest.assets:
		var node := _asset_node(str(entry.asset))
		_check(node != null, "Production uses exactly one closet asset: " + str(entry.id))
		if node == null:
			continue
		var geometry := _geometry(node)
		total_triangles += geometry.triangles
		total_surfaces += geometry.surfaces
		_check(geometry.triangles == int(entry.triangles) and geometry.surfaces == int(entry.surface_count), "Actual imported meshes match the closet resource budget: " + str(entry.id))
		var expected := _bounds(entry.local_bounds)
		var actual := _imported_bounds(node)
		_check(actual.position.distance_to(expected.position) < .002 and actual.end.distance_to(expected.end) < .002, "Import retains the exact world-space geometry envelope: " + str(entry.id))
		_check(FileAccess.get_sha256(str(entry.asset)) == str(entry.sha256), "The measured geometry hash matches the manifest: " + str(entry.id))
		var shapes := node.find_children("*", "CollisionShape3D", true, false)
		var boxes_only := true
		for shape: CollisionShape3D in shapes:
			boxes_only = boxes_only and shape.shape is BoxShape3D
		_check(boxes_only and shapes.size() == entry.collision_parts.size(), "Clothing detail never becomes triangle collision: " + str(entry.id))
		_world.set_room("bath")
		_world.set_walls_mode("full")
		_check(node.is_visible_in_tree(), "Closet and original doorway belong to the isolated bath room: " + str(entry.id))
		_world.set_room("guest")
		_check(not node.is_visible_in_tree(), "Unrelated isolated rooms hide closet geometry: " + str(entry.id))
		if str(entry.id) == "closet-north-joinery":
			_test_materials(node)
			_test_joinery_physics(node)
		elif str(entry.id) == "closet-door-context":
			_check(_body_at(node, Vector3(3.55, 1.19, 3.04)), "The source sliding leaf retains its original physical pose")
			_check(not _body_at(node, Vector3(3.46, 1.20, 2.35)), "The original central bedroom doorway stays clear")
		else:
			await _test_drawer_geometry(node, entry, manifest)
	_check(total_triangles == int(manifest.budget.triangles) and total_surfaces == int(manifest.budget.surface_count), "The closet budget includes both the new wardrobe and reclassified doorway")
	_check(total_triangles < 80000 and total_surfaces < 30, "The whole closet remains under 80,000 triangles and 30 surfaces")
	_test_residual_and_lights(manifest)
	await _test_wardrobe_light()
	_world.queue_free()
	await process_frame
	print("Closet assets: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_source_partition(manifest: Dictionary) -> void:
	for source: Dictionary in manifest.sources:
		_check(FileAccess.get_sha256("res://" + str(source.asset)) == str(source.sha256), "Authoring inputs remain byte-for-byte unchanged: " + str(source.asset))
	var old := _read_glb(ORIGINAL)
	var input := _read_glb(CONTEXT)
	var replacement: Dictionary = manifest.replaced_static[0]
	var residual := _read_glb(str(replacement.replacement))
	var doorway := _read_glb(str(manifest.assets[1].asset))
	var old_records := _triangle_records(old)
	var input_records := _triangle_records(input)
	var residual_records := _triangle_records(residual)
	var door_records := _triangle_records(doorway)
	_check(old_records.size() == 3932 and input_records.size() == 3620, "The immutable and previously prepared bedroom counts are checked from real GLB indices")
	_check(residual_records.size() == 3296 and door_records.size() == 324, "Only 300 door, 12 rail and 12 handle triangles move to the closet")
	var combined: Array[String] = residual_records.duplicate()
	combined.append_array(door_records)
	combined.sort()
	input_records.sort()
	_check(combined == input_records, "Every source triangle preserves its positions, normals, UVs, vertex colors and material assignment exactly once")
	_check(input.document.materials == residual.document.materials and input.document.materials == doorway.document.materials, "Neither side of the partition changes source material definitions")
	var old_counts := {}
	for record: String in old_records:
		old_counts[record] = int(old_counts.get(record, 0)) + 1
	var preserved := true
	for record: String in input_records:
		if int(old_counts.get(record, 0)) <= 0:
			preserved = false
		else:
			old_counts[record] -= 1
	var excluded := 0
	for count: int in old_counts.values():
		excluded += count
	_check(preserved and excluded == 312, "The closet partition stays a subset of the immutable source after the prior 312-triangle headboard replacement")
	_check(FileAccess.get_sha256(str(replacement.replacement)) == str(replacement.geometry.sha256), "The retained bedroom geometry is the manifested replacement")


func _test_joinery_partition(manifest: Dictionary) -> void:
	# Compare actual GLB attribute bytes, including the original three fronts
	# and their pulls. Semantic material names survive the new per-file remap.
	var records: Array[String] = []
	var added := 0
	for entry: Dictionary in manifest.assets:
		if str(entry.id) == "closet-door-context":
			continue
		var glb := _read_glb(str(entry.asset))
		for mesh: Dictionary in glb.document.meshes:
			for primitive: Dictionary in mesh.primitives:
				var material := str(glb.document.materials[int(primitive.material)].name)
				var index_count := int(glb.document.accessors[int(primitive.indices)].count)
				if material == "closet_drawer_interior":
					added += index_count / 3
					continue
				for offset in range(0, index_count, 3):
					var record := material.to_utf8_buffer()
					record.append(0)
					var indices: Array[int] = []
					for corner in 3:
						indices.append(_accessor_element(glb, int(primitive.indices), offset + corner).decode_u32(0))
					for key: String in ["positions", "normals", "uvs"]:
						record.append_array(key.to_utf8_buffer())
						record.append(0)
						var semantic := str({"positions": "POSITION", "normals": "NORMAL", "uvs": "TEXCOORD_0"}[key])
						for index: int in indices:
							record.append_array(_accessor_element(glb, int(primitive.attributes[semantic]), index))
					var context := HashingContext.new()
					context.start(HashingContext.HASH_SHA256)
					context.update(record)
					records.append(context.finish().hex_encode())
	records.sort()
	var digest := "".join(records).sha256_text()
	_check(records.size() == 60716 and digest == "1e104ce631967cb182ac0337fa6bdfee28750a9e41e0942f06bc125bbd093474", "Every retained fixed board, garment, drawer front and pull preserves its original position, normal, UV and material exactly once")
	_check(added == 3600 and 61616 - records.size() == 900, "Only three solid drawer placeholders are removed; twelve hollow-box panels are added")
	_check(digest == str(manifest.joinery_partition.retained_triangle_multiset_sha256), "The recorded wardrobe partition matches independently measured GLB attributes")


func _test_materials(node: Node3D) -> void:
	var textured := 0
	var proper_maps := true
	var independent := true
	var mipmapped := true
	var roughness := true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var authored := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			var active := mesh.get_active_material(surface) as StandardMaterial3D
			independent = independent and active != authored
			proper_maps = proper_maps and active.albedo_texture == authored.albedo_texture and active.normal_texture == authored.normal_texture and active.roughness_texture == authored.roughness_texture
			if active.albedo_texture != null:
				textured += 1
				roughness = roughness and active.normal_texture != null and active.roughness_texture != null
				for texture: Texture2D in [active.albedo_texture, active.normal_texture, active.roughness_texture]:
					if texture != null:
						mipmapped = mipmapped and texture.get_image().has_mipmaps()
	_check(textured == 5 and roughness, "Oak and all four clothing finishes retain full authored PBR maps")
	_check(independent and proper_maps, "Runtime finishes own material instances without altering the authored maps")
	_check(mipmapped, "Fine cloth and wood detail has imported mipmaps for distance filtering")
	var glb := _read_glb("res://assets/bathrooms/closet-fittings.glb")
	var oak: Dictionary
	for material: Dictionary in glb.document.materials:
		if str(material.name) == "closet_oak":
			oak = material
	_check(not oak.is_empty() and oak.pbrMetallicRoughness.baseColorFactor == [.42, .27, .14, 1.0] and is_equal_approx(float(oak.normalTexture.scale), .14), "The neutral oak texture receives warm wood color and restrained normal strength")


func _test_joinery_physics(node: Node3D) -> void:
	_check(_body_at(node, Vector3(1.08, 1.50, .53)), "The actual 24 mm cabinet divider is solid")
	_check(not _body_at(node, Vector3(1.42, .525, .794)), "The fixed wardrobe no longer duplicates a moving drawer front")
	_check(not _body_at(node, Vector3(1.42, .525, .516)), "The former solid drawer placeholder is removed from fixed collision")
	_check(_body_at(node, Vector3(2.12, 1.16, .53)), "Shelf collision follows the real horizontal board")
	_check(not _body_at(node, Vector3(.675, 1.45, .535)), "Hanging shirts are visual details, without physical cloth shapes")
	_check(not _body_at(node, Vector3(.675, 1.945, .535)), "The small hanging hardware does not add physics complexity")
	_check(not _body_at(node, Vector3(1.42, 1.10, 1.10)), "The north wardrobe aisle is not filled by a bounding-box collider")
	_check(not _body_at(node, Vector3(2.86, 1.10, 2.35)), "The entire east circulation leg stays free of new joinery")
	var measured := _imported_bounds(node)
	_check(measured.position.x >= .299 and measured.end.x <= 3.321 and measured.end.z <= .835, "Drawer pulls and clothing remain inside the documented closet envelope")
	_check(1.59 - measured.end.z >= .755, "The built wardrobe preserves the documented north aisle width")


func _test_drawer_geometry(node: Node3D, entry: Dictionary, manifest: Dictionary) -> void:
	var fixture: Dictionary
	for definition: Dictionary in manifest.fixtures:
		if str(definition.asset_id) == str(entry.id):
			fixture = definition
	_check(not fixture.is_empty() and fixture.id == entry.id and fixture.type == "slide" and not fixture.default_active, "Each existing drawer has its own initially closed slide definition: " + str(entry.id))
	if fixture.is_empty():
		return
	var height := float(entry.local_bounds.min[1]) + .113
	_check(_body_at(node, Vector3(1.42, height, .794)), "The moving drawer owns its original physical front: " + str(entry.id))
	_check(_body_at(node, Vector3(1.42, height - .103, .53)) and _body_at(node, Vector3(1.123, height, .53)) and _body_at(node, Vector3(1.717, height, .53)) and _body_at(node, Vector3(1.42, height, .284)), "A physical bottom, back and two side panels form the real drawer box: " + str(entry.id))
	_check(not _body_at(node, Vector3(1.42, height, .50)) and not _body_at(node, Vector3(1.42, height + .07, .70)), "The visible drawer interior is actually hollow: " + str(entry.id))
	var touching_fixed := false
	var fixed := _world.get_node("closet-north-joinery")
	for shape: CollisionShape3D in node.find_children("*", "CollisionShape3D", true, false):
		var inset := BoxShape3D.new()
		inset.size = (shape.shape as BoxShape3D).size - Vector3.ONE * .002
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = inset
		query.transform = shape.global_transform
		query.collision_mask = 1
		for hit: Dictionary in _world.get_world_3d().direct_space_state.intersect_shape(query, 64):
			touching_fixed = touching_fixed or fixed.is_ancestor_of(hit.collider)
	_check(not touching_fixed, "Closed moving panels have clearance from the retained wardrobe carcass: " + str(entry.id))
	var measured := _imported_bounds(node)
	_check(is_equal_approx(measured.position.x, 1.0995) and is_equal_approx(measured.end.x, 1.7405) and is_equal_approx(measured.end.z, .833), "The source front and handle keep their exact closed silhouette: " + str(entry.id))
	var offset := Vector3(fixture.offset[0], fixture.offset[1], fixture.offset[2])
	_check(offset.is_equal_approx(Vector3(0, 0, .28)) and 1.59 - measured.end.z - offset.z >= .4769, "Full opening retains the documented 0.477 m clearance to the north partition: " + str(entry.id))
	var rest := node.transform
	node.position += offset
	await physics_frame
	await physics_frame
	_check(_body_at(node, Vector3(1.42, height, .794) + offset) and not _body_at(node, Vector3(1.42, height, .794)), "The actual collision follows the translated drawer, leaving the old front clear: " + str(entry.id))
	_check(not _body_at(node, Vector3(1.42, height, .50) + offset), "The open drawer still exposes its unobstructed inner cavity: " + str(entry.id))
	node.transform = rest
	await physics_frame
	await physics_frame


func _test_residual_and_lights(manifest: Dictionary) -> void:
	var replacement: Dictionary = manifest.replaced_static[0]
	var node := _asset_node(str(replacement.replacement))
	_check(node != null, "Chained replacement mounts the retained bedroom exactly once")
	_check(_asset_node(CONTEXT) == null and _asset_node("res://assets/legacy/fixed-master.glb") == null, "No old combined bedroom batch remains overlaid under its replacement")
	_check(_world.resolve_static_asset_path("res://assets/legacy/fixed-master.glb") == str(replacement.replacement), "Historical fixture paths resolve through both existing replacement stages")
	if node != null:
		_world.set_room("bath")
		_check(not node.is_visible_in_tree(), "The bedroom vanity and plants do not leak into isolated closet view")
		_world.set_room("master")
		_check(node.is_visible_in_tree() and _geometry(node).triangles == 3296, "All retained vanity, plant and oval mirror triangles remain in the primary bedroom")
	var definitions: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/light_fixtures.json"))
	var checked := 0
	for fixture: Dictionary in definitions.fixtures:
		if str(fixture.id) in ["master-vanity-shelf-1", "master-vanity-shelf-2", "master-vanity-mirror"]:
			var resolved := _world.resolve_light_fixture(fixture)
			_check(resolved.asset == replacement.replacement and resolved.id == fixture.id and resolved.room == "master", "The existing vanity fixture retains its saved identity and resolves to retained geometry: " + str(fixture.id))
			checked += 1
	_check(checked == 3, "All three historical vanity fixture identities are preserved")


func _test_wardrobe_light() -> void:
	var lighting := Lighting.new()
	root.add_child(lighting)
	lighting.bind_world(_world)
	_world.set_room("bath")
	lighting.set_room("bath")
	lighting.set_preset("day", true)
	_check(lighting.has_light("closet-north-strip"), "The continuous wardrobe diffuser binds to a real fixture")
	if not lighting.has_light("closet-north-strip"):
		lighting.queue_free()
		return
	var fixture: Dictionary = lighting._fixtures["closet-north-strip"]
	_check(is_equal_approx(float(fixture.level), .55) and fixture.light.light_energy > 0, "Windowless closet lighting retains a restrained automatic day level")
	_check(not lighting.get_light_overrides().has("closet-north-strip"), "The automatic task light does not create a persisted user override")
	lighting.set_light_power("closet-north-strip", false, true)
	_check(is_zero_approx(float(fixture.light.light_energy)) and is_zero_approx(float(fixture.materials[0].emission_energy_multiplier)), "Explicit Off suppresses both illumination and glow despite the automatic minimum")
	lighting.set_light_power("closet-north-strip", true, true)
	_check(is_equal_approx(float(fixture.light.light_energy), .40) and fixture.materials[0].emission_energy_multiplier > 0, "Explicit On powers the real local light and independent diffuser")
	var interactions := Interactions.new()
	root.add_child(interactions)
	interactions._world = _world
	for target: Dictionary in lighting.get_light_targets():
		if str(target.id) == "closet-north-strip":
			interactions._register(target, "light")
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(1.81, 1.60, 1.30)
	camera.look_at(Vector3(1.81, 2.116, .806))
	await physics_frame
	await physics_frame
	var action: Dictionary = interactions.pick(camera, camera.unproject_position(Vector3(1.81, 2.116, .806)))
	_check(str(action.get("id", "")) == "closet-north-strip" and str(action.get("kind", "")) == "light", "A real physics ray can click the visible wardrobe strip from its aisle")
	camera.queue_free()
	interactions.queue_free()
	lighting.queue_free()
	await process_frame


func _read_glb(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	assert(bytes.decode_u32(0) == 0x46546c67 and bytes.decode_u32(4) == 2)
	var json_length := int(bytes.decode_u32(12))
	var document: Dictionary = JSON.parse_string(bytes.slice(20, 20 + json_length).get_string_from_utf8())
	return {"document": document, "bytes": bytes, "binary_offset": 28 + json_length}


func _triangle_records(glb: Dictionary) -> Array[String]:
	var result: Array[String] = []
	var document: Dictionary = glb.document
	for node: Dictionary in document.nodes:
		if not node.has("mesh"):
			continue
		assert(not node.has("matrix") and not node.has("translation") and not node.has("rotation") and not node.has("scale"))
		for primitive: Dictionary in document.meshes[int(node.mesh)].primitives:
			var attributes: Array = primitive.attributes.keys()
			attributes.sort()
			var index_accessor: Dictionary = document.accessors[int(primitive.indices)]
			for offset in range(0, int(index_accessor.count), 3):
				var indices := []
				for corner in 3:
					var encoded := _accessor_element(glb, int(primitive.indices), offset + corner)
					indices.append(encoded.decode_u32(0) if int(index_accessor.componentType) == 5125 else encoded.decode_u16(0))
				var record := str(int(primitive.material)) + "|"
				for attribute: String in attributes:
					record += attribute + ":"
					for index: int in indices:
						record += _accessor_element(glb, int(primitive.attributes[attribute]), index).hex_encode()
					record += "|"
				result.append(record)
	return result


func _accessor_element(glb: Dictionary, accessor_index: int, element: int) -> PackedByteArray:
	var accessor: Dictionary = glb.document.accessors[accessor_index]
	var view: Dictionary = glb.document.bufferViews[int(accessor.bufferView)]
	var components := int({"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[str(accessor.type)])
	var width := int({5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4}[int(accessor.componentType)]) * components
	var offset := int(glb.binary_offset) + int(view.get("byteOffset", 0)) + int(accessor.get("byteOffset", 0)) + element * int(view.get("byteStride", width))
	return (glb.bytes as PackedByteArray).slice(offset, offset + width)


func _asset_node(path: String) -> Node3D:
	var result: Node3D
	for item: Dictionary in _world._static_assets:
		if str(item.path) == path:
			if result != null:
				_check(false, "An asset must not be instantiated twice: " + path)
			result = item.node as Node3D
	return result


func _geometry(node: Node3D) -> Dictionary:
	var result := {"triangles": 0, "surfaces": 0}
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		result.triangles += mesh.mesh.get_faces().size() / 3
		result.surfaces += mesh.mesh.get_surface_count()
	return result


func _imported_bounds(node: Node3D) -> AABB:
	var result := AABB()
	var populated := false
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var part := (node.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		result = result.merge(part) if populated else part
		populated = true
	return result


func _body_at(node: Node3D, position: Vector3) -> bool:
	var probe := SphereShape3D.new()
	probe.radius = .001
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.transform.origin = position
	query.collision_mask = 1
	for hit: Dictionary in _world.get_world_3d().direct_space_state.intersect_shape(query, 64):
		if node.is_ancestor_of(hit.collider):
			return true
	return false


func _bounds(value: Dictionary) -> AABB:
	var low := Vector3(value.min[0], value.min[1], value.min[2])
	var high := Vector3(value.max[0], value.max[1], value.max[2])
	return AABB(low, high - low)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
