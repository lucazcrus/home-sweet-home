extends SceneTree
## Actual imported geometry, fixture binding and preserved powder-room access.

const World = preload("res://scripts/world/world_builder.gd")
const Lighting = preload("res://scripts/world/home_lighting.gd")
const MANIFEST := "res://data/powder_room_assets.json"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	_check(manifest.schema_version == 1 and manifest.assets.size() == 3, "Two powder-room assemblies and the preserved guest door are authored")
	_check(manifest.objects.is_empty() and manifest.replaced_architecture.is_empty(), "Furniture IDs, room architecture and openings are retained")
	_check(manifest.replaced_static.size() == 2, "Both old fixed fitting batches have explicit replacements")
	for replacement: Dictionary in manifest.replaced_static:
		_check(str(replacement.replacement).is_empty(), "An entire old fixed batch is suppressed: " + str(replacement.source))
	for account: Dictionary in manifest.source_accounting:
		_check(int(account.source_triangles) == int(account.replaced_fixture_triangles) + int(account.preserved_context_triangles), "Every source triangle is accounted for: " + str(account.room))
	for entry: Dictionary in manifest.assets:
		_test_asset(entry, manifest)
	await _test_world(manifest)
	print("Powder rooms: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_asset(entry: Dictionary, manifest: Dictionary) -> void:
	var packed := load(str(entry.asset)) as PackedScene
	_check(packed != null, "An authored GLB imports: " + str(entry.id))
	if packed == null:
		return
	var visual := packed.instantiate() as Node3D
	root.add_child(visual)
	var triangles := 0
	var surfaces := 0
	var first := true
	var bounds := AABB()
	var faces := PackedVector3Array()
	var normal_maps := 0
	var mipmaps := true
	var uv_maps := true
	var maps: Dictionary = {}
	var mirror_faces := 0
	var mirror_normal := true
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var relative: Transform3D = visual.global_transform.affine_inverse() * mesh.global_transform
		var measured: AABB = relative * mesh.mesh.get_aabb()
		bounds = measured if first else bounds.merge(measured)
		first = false
		var local_faces: PackedVector3Array = mesh.mesh.get_faces()
		triangles += local_faces.size() / 3
		for vertex: Vector3 in local_faces:
			faces.append(relative * vertex)
		surfaces += mesh.mesh.get_surface_count()
		for index in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(index) as StandardMaterial3D
			_check(material != null, "A surface retains a PBR material: " + str(entry.id))
			if material == null:
				continue
			for texture in [material.albedo_texture, material.normal_texture, material.roughness_texture]:
				if texture != null:
					var image: Image = texture.get_image()
					maps[hash(image.get_data())] = true
					mipmaps = mipmaps and image.has_mipmaps()
			if material.normal_enabled and material.normal_texture != null:
				normal_maps += 1
			if material.albedo_texture != null:
				uv_maps = uv_maps and (mesh.mesh.surface_get_format(index) & Mesh.ARRAY_FORMAT_TEX_UV) != 0
			if material.resource_name == "powder_mirror":
				mirror_faces += local_faces.size() / 3
				for i in range(0, local_faces.size(), 3):
					var normal := (local_faces[i + 1] - local_faces[i]).cross(local_faces[i + 2] - local_faces[i]).normalized()
					mirror_normal = mirror_normal and absf(normal.z) > .999
	var expected := AABB(_v(entry.local_bounds.min), _v(entry.local_bounds.max) - _v(entry.local_bounds.min))
	_check(bounds.position.distance_to(expected.position) < .002 and bounds.end.distance_to(expected.end) < .002, "Imported bounds stay at the authored world coordinates: " + str(entry.id))
	_check(triangles == int(entry.triangles) and surfaces == int(entry.surface_count), "Measured geometry agrees with the manifest: " + str(entry.id))
	_check(visual.find_children("*", "CollisionObject3D", true, false).is_empty(), "The GLB cannot inject duplicate mesh collision: " + str(entry.id))
	if str(entry.id) == "guest-powder-door-context":
		_check(triangles == 60 and surfaces == 1, "Exactly the original five door/frame/handle boxes remain")
		_check(bool(entry.source.all_vertex_attributes_preserved), "The partition preserves original positions, normals, UVs and vertex paint")
	else:
		_check(triangles <= int(manifest.budget.max_triangles_per_room) and surfaces <= int(manifest.budget.max_surfaces_per_room), "The room stays within its 60k-triangle / 25-surface budget")
		_check(maps.size() == 9 and normal_maps == 3 and mipmaps and uv_maps, "Oak, stone and linen retain their nine UV-mapped, mipmapped PBR maps")
		_check(mirror_faces == 2 and mirror_normal, "Only the dedicated front plane receives the mirror material")
		var guest := str(entry.room) == "guestBath"
		var x := 8.75 if guest else 8.10
		var offset := 10.67 if guest else 0.0
		var basin_hit := _geometry_hit(faces, Vector3(x, 1.08, .45 + offset), Vector3(x, .88, .45 + offset))
		_check(basin_hit.y > .916 and basin_hit.y < .925, "The visible basin has real depth down to its drain: " + str(entry.room))
		var rim_hit := _geometry_hit(faces, Vector3(x + .237, 1.08, .45 + offset), Vector3(x + .237, .88, .45 + offset))
		_check(rim_hit.y > .990 and rim_hit.y <= 1.001, "The ceramic rim remains above the basin interior")
		var bowl_hit := _geometry_hit(faces, Vector3(9.29, .56, .8 + offset), Vector3(9.29, .26, .8 + offset))
		_check(bowl_hit.y > .275 and bowl_hit.y < .35, "The WC seat is open and its visible bowl is recessed: " + str(entry.room))
		var seat_hit := _geometry_hit(faces, Vector3(9.29, .56, .982 + offset), Vector3(9.29, .40, .982 + offset))
		_check(seat_hit.y > .49 and seat_hit.y <= .502, "A separate rounded WC seat surrounds the opening")
	visual.free()


func _test_world(manifest: Dictionary) -> void:
	var world := World.new()
	root.add_child(world)
	_check(world.build_world(), "The production house loads the reviewed powder rooms")
	_check(world.get_rooms().size() == 13, "All thirteen existing room navigation destinations remain")
	var scene_counts: Dictionary = {}
	for node: Node in world.find_children("*", "Node3D", true, false):
		if not node.scene_file_path.is_empty():
			scene_counts[node.scene_file_path] = int(scene_counts.get(node.scene_file_path, 0)) + 1
	for replacement: Dictionary in manifest.replaced_static:
		_check(int(scene_counts.get(str(replacement.source), 0)) == 0, "An old batch is absent from the production world: " + str(replacement.source))
	for entry: Dictionary in manifest.assets:
		_check(int(scene_counts.get(str(entry.asset), 0)) == 1, "A reviewed assembly occurs exactly once: " + str(entry.id))
		var fixture := world.get_node_or_null(str(entry.id)) as Node3D
		_check(fixture != null, "The expected fixed wrapper exists: " + str(entry.id))
		if fixture == null:
			continue
		var body := fixture.get_node_or_null("FixedCollision") as StaticBody3D
		var simple: bool = body != null and body.get_child_count() == entry.collision_parts.size()
		if body != null:
			for collision: CollisionShape3D in body.get_children():
				simple = simple and collision.shape is BoxShape3D
		_check(simple, "Only the declared compound box shapes provide physics: " + str(entry.id))
		world.set_room(str(entry.room))
		_check(fixture.is_visible_in_tree(), "The assembly follows its own room isolation")
		world.set_room("living")
		_check(not fixture.is_visible_in_tree(), "The assembly hides when another room is isolated")
	world.set_room("all")
	await physics_frame
	await physics_frame
	for spec in [{"x": 8.1, "z": 0.0}, {"x": 8.75, "z": 10.67}]:
		var x: float = spec.x
		var z: float = spec.z
		var basin := _ray(Vector3(x, 1.08, .45 + z), Vector3(x, .88, .45 + z))
		_check(not basin.is_empty() and float(basin.position.y) < .93 and float(basin.position.y) > .90, "Physics also reaches the basin floor below its rim")
		var rim := _ray(Vector3(x + .232, 1.08, .45 + z), Vector3(x + .232, .88, .45 + z))
		_check(not rim.is_empty() and absf(float(rim.position.y) - 1.0) < .003, "Basin walls remain solid around the recessed center")
		_check(_ray(Vector3(x, .50, .72 + z), Vector3(x, .50, .30 + z)).is_empty(), "The floor gap under the floating vanity stays open")
		var wc := _ray(Vector3(9.29, .56, .8 + z), Vector3(9.29, .26, .8 + z))
		_check(not wc.is_empty() and float(wc.position.y) < .32, "Compound WC physics preserves the seat opening")
	_check(_ray(Vector3(7.78, 1.0, 10.62), Vector3(7.78, 1.0, 11.18)).is_empty(), "The guest powder-room doorway stays clear")
	_check(not _ray(Vector3(7.25, 1.0, 11.4), Vector3(7.55, 1.0, 11.4)).is_empty(), "The original open guest door leaf remains solid at its exact position")
	var lighting := Lighting.new()
	root.add_child(lighting)
	lighting.bind_world(world)
	for patch: Dictionary in manifest.light_fixtures:
		var id := str(patch.id)
		_check(lighting.has_light(id), "The mirror keeps its original interaction ID: " + id)
		if not lighting.has_light(id):
			continue
		lighting.set_presentation(str(patch.room), "full", false)
		lighting.set_preset("day", true)
		var fixture: Dictionary = lighting._fixtures[id]
		_check(str(fixture.asset) == str(patch.asset), "The light binds the new actual fitting asset: " + id)
		_check(fixture.anchor.global_position.distance_to(_v(patch.center)) < .002, "The clickable mirror remains at its original anchor")
		lighting.set_light_power(id, true, true)
		_check(fixture.light.visible and fixture.light.light_energy > 0, "The powder-room light turns on independently: " + id)
		lighting.set_light_power(id, false, true)
		_check(not fixture.light.visible and fixture.light.light_energy == 0, "The powder-room light turns fully off: " + id)
	lighting.free()
	world.free()
	await process_frame


func _geometry_hit(faces: PackedVector3Array, start: Vector3, finish: Vector3) -> Vector3:
	var closest := Vector3(INF, INF, INF)
	var distance := INF
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(start, finish, faces[i], faces[i + 1], faces[i + 2])
		if hit is Vector3 and start.distance_squared_to(hit) < distance:
			closest = hit
			distance = start.distance_squared_to(hit)
	return closest


func _ray(start: Vector3, finish: Vector3) -> Dictionary:
	return root.world_3d.direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(start, finish, 1))


func _v(values: Array) -> Vector3:
	return Vector3(values[0], values[1], values[2])


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: " + label)
