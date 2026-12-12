extends SceneTree
## Run: godot --headless --path . --script res://tests/test_foundation.gd
## These tests instantiate the real imported world. No real user save is touched.

const WorldScript = preload("res://scripts/world/world_builder.gd")
const LayoutStore = preload("res://scripts/storage/layout_store.gd")
const TEST_LAYOUT := "user://foundation-integration-fixture.json"

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	create_timer(40.0).timeout.connect(func():
		printerr("FAIL: integration test timeout")
		quit(1)
	)
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)
		printerr("FAIL: " + message)


func _run() -> void:
	var world := WorldScript.new()
	root.add_child(world)
	if not world.build_world():
		printerr("FAIL: migrated world failed to build")
		quit(1)
		return
	await physics_frame
	await physics_frame
	_check(world.data.coordinates.units == "meters", "The source uses meters")
	_check(world._architecture.size() == 167, "Reviewed assets replace the old rack, kitchen and two bathroom placeholders; the bathroom passage, thin floor finish and window frame are counted once")
	_check(world.get_objects().size() == 27, "All 27 existing pieces of furniture are imported")
	_check(world.get_rooms().size() == 13, "All 13 source room definitions are preserved")
	_check(world.data.source_commit == "d37203e6bf5e8b4295339b522619437f94d8b86a", "The migration records the original legacy source revision")
	var sofa: HomeObject = world.get_objects()["living-sofa"]
	var bed: HomeObject = world.get_objects()["suite-bed"]
	_check(sofa.position.is_equal_approx(Vector3(8.92, 0.055, 17.15)), "Legacy axes and furniture floor pivot map exactly once")
	_check(is_equal_approx(sofa.rotation.y, PI * 0.5), "Source yaw -90 degrees becomes Godot +90 degrees")
	_check(sofa.local_bounds.size.x > 2.4 and sofa.local_bounds.size.x < 2.7, "Imported sofa retains its meter-scale width")
	_check(sofa.local_bounds.position.y >= -0.001, "Sofa local geometry starts at its floor pivot")
	_test_compound_colliders(world)
	_test_foliage_collisions(world)

	# Query the live physics scene. These rays would hit a mistakenly filled
	# courtyard/roof, even if the scene looked correct from a cutaway camera.
	var space := world.get_world_3d().direct_space_state
	var pool_hit := _ray(space, Vector3(1.95, 6.0, 5.45), Vector3(1.95, -2.0, 5.45))
	_check(not pool_hit.is_empty(), "The open pool still has a physical basin")
	if not pool_hit.is_empty():
		_check(absf(float(pool_hit.position.y) + 1.2) < 0.002, "A ray through the pool reaches the basin at -1.20m, not a filled floor or roof")
	var courtyard_sky := _ray(space, Vector3(4.5, 1.5, 6.0), Vector3(4.5, 8.0, 6.0))
	_check(courtyard_sky.is_empty(), "Courtyard stays open to the sky")
	var garden_sky := _ray(space, Vector3(8.325, 1.5, 6.165), Vector3(8.325, 8.0, 6.165))
	_check(garden_sky.is_empty(), "Winter garden has no accidental ceiling or roof")
	var floor_hit := _ray(space, Vector3(8.15, 0.8, 18.05), Vector3(8.15, -0.5, 18.05))
	_check(not floor_hit.is_empty(), "Living-room walking surface has a collider")
	if not floor_hit.is_empty():
		_check(absf(float(floor_hit.position.y) - 0.055) < 0.002, "The walking surface and furniture floor pivot agree at 0.055m")
	world.set_walls_mode("low")
	var high_wall_hit := _ray(space, Vector3(5.0, 2.2, 0.6), Vector3(5.0, 2.2, -0.3))
	_check(not high_wall_hit.is_empty(), "Cutaway walls retain full-height physical collisions")

	world.set_room("living")
	_check(sofa.visible and not bed.visible, "Room isolation preserves living furniture and hides other rooms")
	world.set_room("all")
	_check(sofa.visible and bed.visible, "Entire-home mode restores furniture visibility")
	world.set_walls_mode("full")
	world.set_roof_visible(true)
	var roof_visible := false
	for item: Dictionary in world._architecture:
		if item.category == "roof" and item.visual.visible:
			roof_visible = true
	_check(roof_visible, "Roof display controls native architecture")
	world.set_roof_visible(false)
	var roof_hidden := true
	for item: Dictionary in world._architecture:
		if item.category == "roof" and item.visual.visible:
			roof_hidden = false
	_check(roof_hidden, "Hiding the roof removes all native roof surfaces")

	_test_door(world)
	_test_materials(sofa, bed)
	_test_layout(world, sofa)
	await _test_blender_fixture()
	world.queue_free()
	await process_frame
	_clean_test_files()
	if _failures.is_empty():
		print("FOUNDATION PASS: %d checks; real world, physics, materials, layout persistence and imported animations." % _checks)
		quit(0)
	else:
		printerr("FOUNDATION FAIL: %d/%d checks failed." % [_failures.size(), _checks])
		quit(1)


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _test_compound_colliders(world: HomeWorld) -> void:
	for id: String in ["dining-table", "chair-a-8.05", "office-desk"]:
		var object: HomeObject = world.get_objects()[id]
		var parts: Array = object.source_data.get("collision_parts", [])
		_check(parts.size() > 1, id + " preserves multiple original physical parts")
		var valid := true
		for part: Dictionary in parts:
			var dimensions: Array = part.get("size", [])
			var center: Array = part.get("center", [])
			var rotation: Array = part.get("rotation", [])
			if dimensions.size() != 3 or center.size() != 3 or rotation.size() != 4:
				valid = false
				continue
			var orientation := Quaternion(rotation[0], rotation[1], rotation[2], rotation[3])
			if dimensions.any(func(value): return float(value) <= 0.0) or not is_equal_approx(orientation.length(), 1.0):
				valid = false
		_check(valid, id + " collider parts have positive extents and normalized local orientation")
	var table: HomeObject = world.get_objects()["dining-table"]
	var desk: HomeObject = world.get_objects()["office-desk"]
	_check(not _body_at_local_point(table, Vector3(0.0, 0.3, 0.0)), "The air under the dining tabletop is physically empty")
	_check(not _body_at_local_point(desk, Vector3(-0.35, 0.725, 0.4)), "The L-desk cutout is physically empty instead of a whole-object bounding box")
	_check(_body_at_local_point(table, Vector3(0.0, 0.715, 0.0)), "The dining tabletop remains a physical surface")


func _body_at_local_point(object: HomeObject, point: Vector3) -> bool:
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := SphereShape3D.new()
	probe.radius = 0.015
	query.shape = probe
	query.transform = Transform3D(Basis.IDENTITY, object.to_global(point))
	query.collision_mask = 2
	query.margin = 0.0
	for hit: Dictionary in object.get_world_3d().direct_space_state.intersect_shape(query):
		if hit.collider == object:
			return true
	return false


func _test_foliage_collisions(world: HomeWorld) -> void:
	var foliage_count := 0
	var leaves_are_soft := true
	var rigid_surface_count := 0
	for item: Dictionary in world._static_assets:
		if item.room not in ["living", "office"]:
			continue
		for child: Node in item.node.find_children("*", "MeshInstance3D", true, false):
			if String(child.name).begins_with("VisualOnly_Foliage_"):
				foliage_count += 1
				if child.get_node_or_null("StaticCollision") != null:
					leaves_are_soft = false
			elif child.get_node_or_null("StaticCollision") != null:
				rigid_surface_count += 1
	_check(foliage_count >= 2, "Living-room and office leaf meshes retain explicit visual-only identities")
	_check(leaves_are_soft, "Soft decorative leaves cannot trap furniture against invisible rigid surfaces")
	_check(rigid_surface_count > 0, "Rigid pots, shelves and other fixed surfaces retain collisions")


func _test_door(world: HomeWorld) -> void:
	world.set_room("office")
	_check(world._office_door.visible, "Office room includes the existing hidden door")
	var player: AnimationPlayer = world._door_animation
	_check(player != null, "The door GLB imports a real AnimationPlayer")
	if player == null:
		return
	var hinge := world._office_door.find_child("OfficeDoorPivot", true, false) as Node3D
	_check(hinge != null, "The imported door retains its hinge node")
	if hinge == null:
		return
	world.set_office_door_open(true)
	player.advance(0.35)
	var partially_open := hinge.rotation.y
	_check(partially_open > 0.1 and partially_open < PI * 0.47, "Door evaluates a real intermediate animated pose")
	world.set_office_door_open(false)
	_check(absf(hinge.rotation.y - partially_open) < 0.001, "Reversing mid-animation does not snap to an endpoint")
	player.advance(0.1)
	_check(hinge.rotation.y < partially_open and hinge.rotation.y > 0.0, "Reversed door continues smoothly toward closed")
	world.set_office_door_open(true)
	player.advance(1.0)
	_check(absf(hinge.rotation.y - PI * 0.47) < 0.01, "Door reaches the original open angle")
	world.set_office_door_open(false)
	player.advance(1.0)
	_check(absf(hinge.rotation.y) < 0.01, "Reverse playback closes the door")


func _test_materials(sofa: HomeObject, bed: HomeObject) -> void:
	var sofa_materials := _material_map(sofa.visual)
	var bed_materials := _material_map(bed.visual)
	var wood_key := "base_metal" if sofa_materials.has("base_metal") else "oak" if sofa_materials.has("oak") else "wood"
	_check(sofa_materials.has("upholstery") and sofa_materials.has(wood_key), "Furniture imports preserve named upholstery and structural material slots")
	if not sofa_materials.has("upholstery") or not sofa_materials.has(wood_key) or not bed_materials.has("upholstery"):
		return
	var wood_before: Color = sofa_materials[wood_key].albedo_color
	var upholstery_before: Color = sofa_materials.upholstery.albedo_color
	var bed_before: Color = bed_materials.upholstery.albedo_color
	var new_tint := Color("577e74")
	sofa.set_tint(new_tint)
	_check(sofa_materials.upholstery.albedo_color.is_equal_approx(new_tint), "Tint changes the selected upholstery material")
	_check(sofa_materials[wood_key].albedo_color.is_equal_approx(wood_before), "Tint preserves the same sofa's wood finish")
	_check(bed_materials.upholstery.albedo_color.is_equal_approx(bed_before), "Tint never mutates another instance's material")
	sofa.clear_tint()
	_check(sofa_materials.upholstery.albedo_color.is_equal_approx(upholstery_before), "Clearing tint restores the imported material")


func _material_map(node: Node) -> Dictionary:
	var materials: Dictionary = {}
	for child: Node in node.find_children("*", "MeshInstance3D", true, false):
		var visual := child as MeshInstance3D
		for surface in visual.mesh.get_surface_count():
			var material := visual.get_active_material(surface) as StandardMaterial3D
			if material != null:
				materials[material.resource_name] = material
	return materials


func _test_layout(world: HomeWorld, sofa: HomeObject) -> void:
	_clean_test_files()
	var before := sofa.get_state()
	sofa.position += Vector3(-0.3, 0.0, 0.45)
	sofa.rotation.y += PI * 0.25
	sofa.set_tint(Color("557b66"))
	var edited := sofa.get_state()
	var states: Array = []
	for object: HomeObject in world.get_objects().values():
		states.append(object.get_state())
	var payload := {"format": "home-godot-layout", "version": 1, "source_commit": world.data.source_commit, "objects": states}
	_check(LayoutStore.write_layout(payload, TEST_LAYOUT).ok, "A validated layout writes to an isolated test file")
	var result := LayoutStore.read_layout(TEST_LAYOUT)
	_check(result.get("ok", false), "The saved layout can be read and validated")
	if result.get("ok", false):
		sofa.apply_state(before)
		for item: Dictionary in result.layout.objects:
			if item.id == sofa.object_id:
				sofa.apply_state(item)
		_check(sofa.position.is_equal_approx(Vector3(edited.position[0], edited.position[1], edited.position[2])), "Saved object positions survive the JSON round trip")
		_check(is_equal_approx(sofa.rotation.y, float(edited.rotation_y)), "Saved object rotation survives the JSON round trip")
		_check(sofa.tint_override == edited.tint, "Saved material tint survives the JSON round trip")
	_check(LayoutStore.write_layout(payload, TEST_LAYOUT).ok and FileAccess.file_exists(TEST_LAYOUT + ".bak"), "Replacing a layout retains the previous file as a backup")
	var future := payload.duplicate(true)
	future.version = 999
	_check(not LayoutStore.validate(future).ok, "Unknown future layout versions are rejected")
	var duplicate := payload.duplicate(true)
	duplicate.objects.append(duplicate.objects[0].duplicate(true))
	_check(not LayoutStore.validate(duplicate).ok, "Duplicate object IDs are rejected before mutation")
	var invalid_coordinate := payload.duplicate(true)
	invalid_coordinate.objects[0].position[0] = "far away"
	_check(not LayoutStore.validate(invalid_coordinate).ok, "Non-numeric positions are rejected")
	var nonfinite := payload.duplicate(true)
	nonfinite.objects[0].position[0] = NAN
	_check(not LayoutStore.validate(nonfinite).ok, "Non-finite positions are rejected")
	var invalid_color := payload.duplicate(true)
	invalid_color.objects[0].tint = "not-a-color"
	_check(not LayoutStore.validate(invalid_color).ok, "Malformed colors are rejected")
	_check(not LayoutStore.write_layout(future, TEST_LAYOUT).ok and LayoutStore.read_layout(TEST_LAYOUT).ok, "Rejected writes preserve the existing valid save")
	sofa.apply_state(before)


func _test_blender_fixture() -> void:
	var fixture := load("res://scenes/labs/pipeline_fixture.tscn").instantiate() as Node3D
	root.add_child(fixture)
	await process_frame
	_check(fixture.scale.is_equal_approx(Vector3.ONE), "The Blender wrapper retains unit scale")
	var panel := fixture.find_child("Panel_1m", true, false) as MeshInstance3D
	_check(panel != null, "The Blender fixture retains its named one-meter panel")
	if panel != null:
		var bounds: AABB = panel.global_transform * panel.get_aabb()
		_check(absf(bounds.size.x - 1.0) < 0.002 and absf(bounds.size.y - 1.0) < 0.002 and absf(bounds.size.z - 0.04) < 0.002, "Blender meters and Z-up map to a 1m by 1m by 0.04m Y-up panel")
	var animations: PackedStringArray = fixture.get_animation_names()
	var has_open := false
	for animation: String in animations:
		if animation == "Open" or animation.ends_with("/Open"):
			has_open = true
	_check(has_open, "The Blender-exported Open clip survives Godot import")
	var meshes := fixture.find_children("*", "MeshInstance3D", true, false)
	var before: Array[Transform3D] = []
	for mesh: MeshInstance3D in meshes:
		before.append(mesh.global_transform)
	fixture.set_open(true, true)
	_check(is_equal_approx(fixture.get_open_amount(), 1.0), "The reimport-safe controller can seek the open pose")
	var moved := false
	for index in meshes.size():
		if not (meshes[index] as Node3D).global_transform.is_equal_approx(before[index]):
			moved = true
	_check(moved, "Blender animation moves imported geometry rather than only a controller flag")
	fixture.set_open(false, true)
	var restored := true
	for index in meshes.size():
		if not (meshes[index] as Node3D).global_transform.is_equal_approx(before[index]):
			restored = false
	_check(restored, "The imported Blender geometry returns to its closed transform")
	fixture.queue_free()
	await process_frame


func _clean_test_files() -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		var path: String = TEST_LAYOUT + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
