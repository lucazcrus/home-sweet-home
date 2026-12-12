extends SceneTree
## Load the production world and check the reviewed asset/material contract.
## This suite does not read or write user saves or depend on a rendered frame.

const WorldScript = preload("res://scripts/world/world_builder.gd")
const LIVING_IDS := ["living-sofa", "living-chair", "living-coffee", "living-side-table", "living-rug", "living-lamp", "living-chair-b"]
const DINING_IDS := ["dining-table", "chair-a-7.5", "chair-b-7.5", "chair-a-8.05", "chair-b-8.05", "chair-a-8.6", "chair-b-8.6"]
const GEOMETRY_LIMITS := {"living": 260000, "dining": 80000}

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
	await physics_frame
	await physics_frame
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/living_assets.json"))
	var objects: Dictionary = world.get_objects()
	var actual_triangles := 0
	var actual_surfaces := 0
	var triangles_by_group := {"living": 0, "dining": 0}
	var surfaces_by_group := {"living": 0, "dining": 0}
	var checked_textures: Dictionary = {}
	_check(manifest.objects.size() == 14, "Seven living and seven dining IDs use the reviewed templates")
	for id: String in manifest.objects:
		_check(id in LIVING_IDS or id in DINING_IDS, "The reviewed set contains an existing furniture identity: " + id)
		var group := "living" if id in LIVING_IDS else "dining"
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
			surfaces_by_group[group] += mesh.mesh.get_surface_count()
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
		triangles_by_group[group] += triangles
	_check(actual_triangles == int(manifest.instanced_triangles), "The manifest reports the complete measured geometry count")
	for group: String in GEOMETRY_LIMITS:
		var budget: Dictionary = manifest.budgets[group]
		var expected_ids: Array = LIVING_IDS if group == "living" else DINING_IDS
		_check(budget.object_ids.size() == expected_ids.size() and expected_ids.all(func(id): return id in budget.object_ids),
			"Each budget accounts for exactly its own furniture identities: " + group)
		_check(int(budget.max_triangles) == GEOMETRY_LIMITS[group] and int(budget.max_surfaces) == 40,
			"The declared budget preserves the explicit geometry and surface ceilings: " + group)
		_check(triangles_by_group[group] == int(budget.instanced_triangles) and triangles_by_group[group] < GEOMETRY_LIMITS[group],
			"The measured geometry fits its independent budget: " + group)
		_check(surfaces_by_group[group] == int(budget.surface_count) and surfaces_by_group[group] <= 40,
			"Material batching fits its independent forty-surface budget: " + group)
	_check(actual_surfaces == surfaces_by_group.living + surfaces_by_group.dining, "Every imported surface is counted once")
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
	_test_dining(objects)
	world.queue_free()
	await process_frame
	print("Reviewed living assets: %d checks, %d failures." % [_checks, _failures])
	quit(1 if _failures else 0)


func _test_dining(objects: Dictionary) -> void:
	var table: HomeObject = objects["dining-table"]
	_check(table.position.is_equal_approx(Vector3(8.05, 0.055, 14.6)) and is_zero_approx(table.rotation.y),
		"The reviewed dining table retains its original saved position and yaw")
	_check(table.size.is_equal_approx(Vector3(1.75, 0.76, 0.88)), "The table keeps its nominal dimensions; the taller vase does not resize it")
	_check(table.local_bounds.position.y >= 0.0 and table.local_bounds.position.y < 0.002,
		"The dining table feet meet the existing floor after quantization correction")
	_check(_body_at_local_point(table, Vector3(0.690, 0.220, 0.237)), "A reviewed splayed table leg is physically solid at its visible location")
	_check(not _body_at_local_point(table, Vector3(0.6125, 0.220, 0.264)), "The obsolete narrow table leg does not leave a ghost collision")
	_check(not _body_at_local_point(table, Vector3(0.0, 0.3, 0.0)), "The reviewed table keeps its central under-table space empty")
	_check(_body_at_local_point(table, Vector3(0.0, 0.742, 0.0)), "The reviewed tabletop remains a physical surface")
	_check(_body_at_local_point(table, Vector3(0.0, 0.85, 0.062)), "The vase has its own small physical envelope above the table")
	var table_colors := _colors(table)
	var tint := Color("78604a")
	table.set_tint(tint)
	var changed := _colors(table)
	_check(changed.oak == tint and changed.oak_vertical == tint and changed.oak_rail == tint,
		"Dining table color follows all three authored wood grain directions")
	_check(changed.ceramic == table_colors.ceramic, "Recoloring the dining table preserves its ceramic vase")
	table.clear_tint()
	_check(_colors(table) == table_colors, "Reset restores every original dining-table finish")
	var first: HomeObject = objects["chair-a-7.5"]
	var first_meshes := first.visual.find_children("*", "MeshInstance3D", true, false)
	var first_mesh := first_meshes[0] as MeshInstance3D
	var untouched: Dictionary = {}
	for id: String in DINING_IDS:
		if id == "dining-table":
			continue
		var chair: HomeObject = objects[id]
		var segments := id.split("-")
		var row_a := segments[1] == "a"
		var expected := Vector3(float(segments[2]), 0.055, 14.06 if row_a else 15.14)
		_check(chair.position.is_equal_approx(expected) and is_equal_approx(chair.rotation.y, -PI if row_a else 0.0),
			"The reviewed chair retains its stable ID, saved position and yaw: " + id)
		_check(chair.size.is_equal_approx(Vector3(0.45, 0.84, 0.47)), "The chair keeps the original nominal dimensions: " + id)
		_check(chair.local_bounds.position.y >= 0.0 and chair.local_bounds.position.y < 0.002,
			"The chair feet meet the existing floor after quantization correction: " + id)
		_check(chair.visual.scene_file_path == "res://assets/living/dining-chair.glb",
			"All six chair identities use one reusable authored template: " + id)
		var meshes := chair.visual.find_children("*", "MeshInstance3D", true, false)
		var shared_mesh := meshes[0] as MeshInstance3D
		_check(shared_mesh.mesh == first_mesh.mesh, "Chair instances share immutable geometry: " + id)
		untouched[id] = _colors(chair)
	_check(_body_at_local_point(first, Vector3(0.180, 0.120, -0.174)), "The chair front leg follows its authored outward slope")
	_check(_body_at_local_point(first, Vector3(0.0, 0.455, -0.014)), "The upholstered dining seat remains solid")
	_check(_body_at_local_point(first, Vector3(0.0, 0.75, 0.204)), "The curved chair back is physically present")
	_check(not _body_at_local_point(first, Vector3(0.0, 0.16, 0.0)), "The space between chair feet stays open")
	_check(not _body_at_local_point(first, Vector3(0.0, 0.59, 0.20)), "The opening below the curved chair back stays open")
	first.set_tint(tint)
	changed = _colors(first)
	_check(changed.oak == tint and changed.oak_vertical == tint and changed.oak_rail == tint,
		"Chair recoloring reaches its legs, rails and curved wood back")
	_check(changed.fabric == untouched[first.object_id].fabric and changed.brass == untouched[first.object_id].brass and changed.upholstery_welt == untouched[first.object_id].upholstery_welt,
		"Recoloring chair wood preserves linen, piping and brass pins")
	for id: String in untouched:
		if id != first.object_id:
			_check(_colors(objects[id]) == untouched[id], "A shared chair template does not share mutable color state: " + id)
	first.clear_tint()
	_check(_colors(first) == untouched[first.object_id], "Reset restores all authored dining-chair finishes")


func _body_at_local_point(object: HomeObject, point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := SphereShape3D.new()
	probe.radius = 0.004
	query.shape = probe
	query.transform = Transform3D(Basis.IDENTITY, object.to_global(point))
	query.collision_mask = 2
	query.margin = 0.0
	for hit: Dictionary in object.get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider == object:
			return true
	return false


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
