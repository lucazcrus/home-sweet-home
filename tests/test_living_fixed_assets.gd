extends SceneTree
## Reviewed fixed furniture replaces its exact legacy footprint without doubles.

const WorldScript = preload("res://scripts/world/world_builder.gd")
const MANIFEST := "res://data/living_fixed_assets.json"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	_check(manifest.schema_version == 1 and manifest.assets.size() == 3, "One fixed manifest describes the three reviewed replacements")
	var triangles := 0
	var surfaces := 0
	var boxes := 0
	for entry: Dictionary in manifest.assets:
		var visual: Node3D = load(entry.asset).instantiate()
		root.add_child(visual)
		var bounds := AABB()
		var first := true
		var asset_triangles := 0
		var asset_surfaces := 0
		var maps: Dictionary = {}
		for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			var transformed: AABB = visual.global_transform.affine_inverse() * mesh.global_transform * mesh.mesh.get_aabb()
			bounds = transformed if first else bounds.merge(transformed)
			first = false
			asset_triangles += mesh.mesh.get_faces().size() / 3
			asset_surfaces += mesh.mesh.get_surface_count()
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(surface) as StandardMaterial3D
				_check(material != null, "Reviewed fixed geometry retains its PBR material: " + entry.id)
				if material == null:
					continue
				if material.albedo_texture != null:
					maps[hash(material.albedo_texture.get_image().get_data())] = true
					_check(material.albedo_texture.get_image().has_mipmaps(), "Fixed albedo is filtered before runtime: " + entry.id)
				if material.normal_texture != null:
					maps[hash(material.normal_texture.get_image().get_data())] = true
					_check(material.normal_texture.get_image().has_mipmaps(), "Fixed normal maps retain mip levels: " + entry.id)
		var expected := AABB(_vector(entry.local_bounds.min), _vector(entry.local_bounds.max) - _vector(entry.local_bounds.min))
		_check(bounds.position.distance_to(expected.position) < 0.002 and bounds.end.distance_to(expected.end) < 0.002,
			"Imported fixed geometry preserves its reviewed local envelope: " + entry.id)
		_check(asset_triangles == int(entry.triangles) and asset_surfaces == int(entry.surface_count), "The fixed budget describes real imported geometry: " + entry.id)
		_check(maps.size() == int(entry.texture_count), "Reviewed finishes preserve their original map count, including untextured woven reeds: " + entry.id)
		_check(visual.find_children("*", "CollisionObject3D", true, false).is_empty(), "Authored GLBs cannot introduce hidden duplicate physics: " + entry.id)
		triangles += asset_triangles
		surfaces += asset_surfaces
		boxes += entry.collision_parts.size()
		visual.free()
	_check(triangles == int(manifest.budget.triangles) and triangles < 110000, "Fixed furniture stays within its independent 110k-triangle budget")
	_check(surfaces == int(manifest.budget.surfaces) and surfaces <= 14, "Three fixed assets use at most fourteen material surfaces")
	_check(boxes == 22 and boxes == int(manifest.budget.box_colliders), "Cabinet collision stays bounded to twenty-two simple boxes")
	_test_filtered_asset(manifest)
	_test_wall_asset(manifest)
	await _test_world(manifest)
	print("Reviewed fixed living: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_filtered_asset(manifest: Dictionary) -> void:
	var visual: Node3D = load(manifest.filtered_legacy.asset).instantiate()
	var triangles := 0
	var matches := true
	var media_remaining := {"living-tv": false, "soundbar": false}
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		var points := mesh.mesh.get_faces()
		triangles += points.size() / 3
		for media_id: String in media_remaining:
			var selection: Dictionary = manifest.filtered_legacy.removed_media_components[media_id].selection_bounds
			var region := AABB(_vector(selection.min), _vector(selection.max) - _vector(selection.min))
			for i in range(0, points.size(), 3):
				if region.has_point(points[i]) and region.has_point(points[i + 1]) and region.has_point(points[i + 2]):
					media_remaining[media_id] = true
		if mesh.name != "Surface_0":
			continue
		for i in range(0, points.size(), 3):
			for region in [AABB(Vector3(7.208, 0.078, 12.838), Vector3(2.364, 0.824, 0.406)), AABB(Vector3(7.605, 2.244, 14.155), Vector3(0.890, 2.286, 0.890))]:
				if region.has_point(points[i]) and region.has_point(points[i + 1]) and region.has_point(points[i + 2]):
					matches = false
	_check(triangles == int(manifest.filtered_legacy.retained_triangles) and triangles == 2460, "The residual contains exactly its original freestanding decor and TV backlight")
	_check(matches, "No original buffet or pendant wood remains under the new models")
	for media_id: String in media_remaining:
		_check(not media_remaining[media_id], "No old baked device remains under its interactive actor: " + media_id)
	var backlight := visual.find_child("Surface_5", true, false) as MeshInstance3D
	_check(backlight != null and backlight.mesh.get_faces().size() / 3 == 300, "Removing duplicate media preserves all original TV backlight triangles")
	var glow_bounds: AABB = backlight.mesh.get_aabb() if backlight != null else AABB()
	_check(glow_bounds.position.distance_to(Vector3(6.5775, 1.0, 16.525)) < 0.001 and glow_bounds.end.distance_to(Vector3(6.6025, 2.1, 18.275)) < 0.001,
		"The preserved TV backlight retains its exact original envelope")
	_check(visual.find_child("Surface_1", true, false) == null, "The old untextured artwork faces no longer duplicate the restored SVG")
	for node_name in ["Surface_0", "Surface_2", "VisualOnly_Foliage_3", "Surface_4", "Surface_5"]:
		_check(visual.find_child(node_name, true, false) != null, "Unrelated wood, decoration, foliage and TV light survive the partition: " + node_name)
	visual.free()


func _test_wall_asset(manifest: Dictionary) -> void:
	var entry: Dictionary = manifest.wall_details
	var visual: Node3D = load(entry.asset).instantiate()
	var triangles := 0
	var surfaces := 0
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		var actual := mesh.mesh.get_faces().size() / 3
		triangles += actual
		surfaces += mesh.mesh.get_surface_count()
		_check(actual == int(entry.source_surface_triangles[mesh.name]), "The wall partition retains each original source surface exactly: " + str(mesh.name))
		_check((mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0, "Original wall decoration retains authored vertex colors: " + str(mesh.name))
	_check(triangles == 15992 and triangles == int(entry.triangles), "Original frames, shelves, books and plants retain all their triangles")
	_check(surfaces == 3 and surfaces == int(entry.surface_count), "The wall partition uses three material batches")
	_check(triangles + int(manifest.filtered_legacy.retained_triangles) + 12844 + 600 + 4 == 31900 and int(manifest.filtered_legacy.removed_triangles.media) == 600, "All original static triangles are accounted for without duplication")
	visual.free()


func _test_world(manifest: Dictionary) -> void:
	var world := WorldScript.new()
	root.add_child(world)
	_check(world.build_world(), "The production world integrates the fixed replacements")
	await physics_frame
	await physics_frame
	var originals := 0
	var tv_panel := 0
	for item: Dictionary in world._architecture:
		if item.source.name == "Painel de TV em madeira":
			tv_panel += 1
		for replaced: Dictionary in manifest.replaced_architecture:
			if item.source.name == replaced.name and is_equal_approx(float(item.source.x), float(replaced.x)) and is_equal_approx(float(item.source.y), float(replaced.y)) and is_equal_approx(float(item.source.z), float(replaced.z)):
				originals += 1
	_check(originals == 0, "The six obsolete rack architecture bodies are absent")
	_check(tv_panel == 1, "The original TV backing panel is preserved exactly once")
	for entry: Dictionary in manifest.assets:
		var mount := world.find_child(entry.id, true, false) as Node3D
		_check(mount != null, "The production world has the fixed fixture: " + entry.id)
		if mount == null:
			continue
		_check(mount.global_position.distance_to(_vector(entry.position)) < 0.001, "The fixed fixture keeps its original anchor: " + entry.id)
		var collision_count := 0
		for shape: CollisionShape3D in mount.find_children("*", "CollisionShape3D", true, false):
			if shape.get_parent() is StaticBody3D:
				collision_count += 1
				_check(shape.shape is BoxShape3D, "Fixed furniture uses simple authored collision, not weave triangles: " + entry.id)
		_check(collision_count == entry.collision_parts.size(), "No obsolete fixed collision remains beside the reviewed fixture: " + entry.id)
		world.set_room("living")
		world.set_walls_mode("full")
		world.set_roof_visible(true)
		_check(mount.is_visible_in_tree(), "A full living view includes the fixed fixture: " + entry.id)
		world.set_room("office")
		_check(not mount.is_visible_in_tree(), "Another isolated room hides the living fixture: " + entry.id)
	var details := world.find_child(manifest.wall_details.id, true, false) as Node3D
	_check(details != null, "The original frames and shelves have their own production mount")
	if details != null:
		world.set_room("living")
		world.set_walls_mode("full")
		_check(details.is_visible_in_tree(), "A normal living view preserves original wall decoration")
		_check(world._living_art.is_visible_in_tree(), "Original SVG prints remain inside the visible frames")
		world.set_walls_mode("hidden")
		_check(not details.is_visible_in_tree(), "Frames and upper joinery disappear with their wall cutaway")
		_check(not world._living_art.is_visible_in_tree(), "The original prints follow their hidden frames without floating paper")
		world.set_walls_mode("full")
		world.set_room("office")
		_check(not details.is_visible_in_tree(), "Isolating another room hides living wall decoration")
		var rigid_shapes := 0
		for shape: CollisionShape3D in details.find_children("*", "CollisionShape3D", true, false):
			if shape.get_parent() is StaticBody3D:
				rigid_shapes += 1
		_check(rigid_shapes == 2, "Original rigid shelving retains collision without adding collision to foliage")
	world.queue_free()
	await process_frame


func _vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
