extends SceneTree
## Actual reviewed garden/car imports, collision clearances and fixture ownership.

const WorldScript = preload("res://scripts/world/world_builder.gd")
const LightingScript = preload("res://scripts/world/home_lighting.gd")
const MANIFEST := "res://data/outdoor_assets.json"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	create_timer(50.0).timeout.connect(func():
		printerr("Outdoor asset checks timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	_check(manifest.schema_version == 1 and manifest.assets.size() == 7, "Five garden components and two complete cars share one runtime manifest")
	var room_totals := {"winter": {"triangles": 0, "surfaces": 0}, "garage": {"triangles": 0, "surfaces": 0}}
	for entry: Dictionary in manifest.assets:
		var visual: Node3D = load(entry.asset).instantiate()
		root.add_child(visual)
		var bounds := AABB()
		var first := true
		var triangles := 0
		var surfaces := 0
		var finite := true
		var mipmapped := true
		var maps := 0
		for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
			var transformed: AABB = visual.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
			bounds = transformed if first else bounds.merge(transformed)
			first = false
			triangles += mesh.mesh.get_faces().size() / 3
			surfaces += mesh.mesh.get_surface_count()
			finite = finite and transformed.position.is_finite() and transformed.size.is_finite()
			for index in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(index) as StandardMaterial3D
				finite = finite and material != null
				if material == null:
					continue
				for texture: Texture2D in [material.albedo_texture, material.normal_texture, material.roughness_texture]:
					if texture != null:
						maps += 1
						mipmapped = mipmapped and texture.get_image().has_mipmaps()
		var expected := AABB(_vector(entry.local_bounds.min), _vector(entry.local_bounds.max) - _vector(entry.local_bounds.min))
		_check(finite and bounds.position.distance_to(expected.position) < 0.002 and bounds.end.distance_to(expected.end) < 0.002,
			"Imported authored bounds and materials are finite and preserve meter scale: " + entry.id)
		_check(triangles == int(entry.triangles) and surfaces == int(entry.surface_count), "The measured imported geometry matches its review budget: " + entry.id)
		_check(mipmapped and (maps > 0 if entry.room == "winter" else maps == 0), "Garden maps retain mipmaps; the cars keep their authored PBR factors: " + entry.id)
		_check(visual.find_children("*", "CollisionObject3D", true, false).is_empty(), "Imported decorative triangles cannot silently become physics: " + entry.id)
		room_totals[entry.room].triangles += triangles
		room_totals[entry.room].surfaces += surfaces
		visual.free()
	for room_name: String in room_totals:
		var totals: Dictionary = room_totals[room_name]
		var budget: Dictionary = manifest.budgets[room_name]
		_check(totals.triangles == int(budget.triangles) and totals.triangles <= budget.max_triangles,
			"Full-detail outdoor triangles stay within the authored room budget: " + room_name)
		_check(totals.surfaces == int(budget.surfaces) and totals.surfaces <= budget.max_surfaces,
			"Outdoor surfaces remain batched within their fixed budget: " + room_name)
	_test_context(manifest.replaced_static[0])
	await _test_world(manifest)
	print("Reviewed outdoor rooms: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_context(entry: Dictionary) -> void:
	var visual: Node3D = load(entry.replacement).instantiate()
	var frame := visual.find_child("Surface_1", true, false) as MeshInstance3D
	_check(frame != null and frame.mesh.get_faces().size() / 3 == 300, "The original sliding frame and handle retain exactly 300 source triangles")
	_check(frame != null and (frame.mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_COLOR) != 0, "Original frame linear vertex colors survive exact partition")
	var total := 0
	var restored := 0
	var source_glow_off := true
	for mesh: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		total += mesh.mesh.get_faces().size() / 3
		if str(mesh.name).contains("spot"):
			restored += mesh.mesh.get_faces().size() / 3
			var material := mesh.get_active_material(0) as StandardMaterial3D
			if str(mesh.name).ends_with("lens"):
				source_glow_off = source_glow_off and material.resource_name == "light" and (not material.emission_enabled or material.emission.is_equal_approx(Color.BLACK))
	_check(total == 580 and restored == 280 and int(entry.preserved_triangles) + int(entry.replaced_landscape_triangles) == int(entry.source_triangles),
		"Every original garden triangle is accounted for; restored fixture geometry is counted separately")
	_check(source_glow_off, "The restored lens geometry cannot stay permanently emissive after Off")
	_check(visual.find_child("VisualOnly_Foliage_2", true, false) == null and visual.find_child("Surface_0", true, false) == null,
		"The residual cannot double the old tree, ground, stones or vegetation")
	visual.free()


func _test_world(manifest: Dictionary) -> void:
	var world := WorldScript.new()
	root.add_child(world)
	_check(world.build_world(), "The production house builds with its reviewed outdoor replacements")
	await physics_frame
	await physics_frame
	var old_cars := false
	var garden_context := 0
	for entry: Dictionary in world._static_assets:
		old_cars = old_cars or entry.get("path", "") == "res://assets/legacy/fixed-garage.glb"
		garden_context += 1 if entry.get("path", "") == "res://assets/garden/garden-context.glb" else 0
	_check(not old_cars and garden_context == 1, "Original cars are removed and one garden context replaces the original batch")
	var collider_count := 0
	for entry: Dictionary in manifest.assets:
		var mount := world.get_node_or_null(NodePath(entry.id)) as Node3D
		_check(mount != null, "Exactly one reviewed outdoor mount exists: " + entry.id)
		if mount == null:
			continue
		_check(mount.global_position.distance_to(_vector(entry.position)) < 0.001 and mount.scale.is_equal_approx(Vector3.ONE),
			"The original world anchor and unscaled review are retained: " + entry.id)
		var shapes: Array[Node] = mount.find_children("*", "CollisionShape3D", true, false)
		var simple := true
		for shape: CollisionShape3D in shapes:
			simple = simple and shape.shape is BoxShape3D
			collider_count += 1
		_check(simple and shapes.size() == entry.collision_parts.size(), "Outdoor physics uses only its authored simple parts: " + entry.id)
		if entry.id in ["winter-planting", "winter-gravel"]:
			_check(shapes.is_empty(), "Leaf blades and small pebbles never get collision shapes: " + entry.id)
		if entry.id == "winter-gravel":
			var shadows_off := true
			for mesh: MeshInstance3D in mount.find_children("*", "MeshInstance3D", true, false):
				shadows_off = shadows_off and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_check(shadows_off, "Tiny gravel receives shading without expensive individual cast shadows")
	_check(collider_count == 28, "The entire reviewed garden and two cars need only 28 box colliders")
	world.set_room("garage")
	var tiggo: Node3D = world.get_node("garage-tiggo")
	var volvo: Node3D = world.get_node("garage-volvo")
	var planting: Node3D = world.get_node("winter-planting")
	_check(tiggo.is_visible_in_tree() and volvo.is_visible_in_tree() and not planting.is_visible_in_tree(), "Garage isolation shows both cars and hides the remote garden")
	world.set_room("facade")
	_check(tiggo.is_visible_in_tree() and volvo.is_visible_in_tree(), "Both original cars remain visible in the facade context")
	world.set_room("winter")
	world.set_walls_mode("full")
	var wall: Node3D = world.get_node("winter-wall")
	_check(planting.is_visible_in_tree() and wall.is_visible_in_tree() and not tiggo.is_visible_in_tree(), "Winter isolation includes the complete planting and stone background")
	world.set_walls_mode("hidden")
	_check(not wall.is_visible_in_tree() and planting.is_visible_in_tree(), "Hiding the wall does not hide the garden floor or plants")
	world.set_room("all")
	world.set_walls_mode("full")
	await physics_frame
	var query := PhysicsRayQueryParameters3D.create(Vector3(1.75, .8, 20.0), Vector3(1.75, .8, 19.0), 1)
	var hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(query)
	_check(not hit.is_empty() and tiggo.is_ancestor_of(hit.get("collider")), "A real physics ray is blocked by the new Tiggo chassis")
	query = PhysicsRayQueryParameters3D.create(Vector3(3.05, 1.0, 16.0), Vector3(3.05, 1.0, 19.4), 1)
	hit = world.get_world_3d().direct_space_state.intersect_ray(query)
	_check(hit.is_empty(), "The original aisle between the parked cars remains open")
	var lighting := LightingScript.new()
	root.add_child(lighting)
	lighting.bind_world(world)
	lighting.set_preset("day", true)
	for id in ["winter-floor-spot", "winter-wall-spot"]:
		_check(lighting.has_light(id), "The actual restored garden fixture binds its existing stable identity: " + id)
		if not lighting.has_light(id):
			continue
		var fixture: Dictionary = lighting._fixtures[id]
		_check(fixture.anchor.get_parent() is MeshInstance3D and lighting.set_light_power(id, true, true) and fixture.light.light_energy > 0,
			"The real fixture owns a working independent bulb: " + id)
		lighting.set_light_power(id, false, true)
		_check(fixture.light.light_energy == 0 and not fixture.light.visible, "An explicit Off extinguishes its restored garden light: " + id)
	_check(lighting.get_light_overrides() == {"winter-floor-spot": false, "winter-wall-spot": false}, "Restored garden choices use existing sparse layout persistence")
	lighting.queue_free()
	world.queue_free()
	await process_frame


func _vector(values: Array) -> Vector3:
	return Vector3(float(values[0]), float(values[1]), float(values[2]))


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: " + message)
