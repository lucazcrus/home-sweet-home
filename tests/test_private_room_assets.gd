extends SceneTree
## Production imports, stable furniture identities, private-room lighting and door.

const World = preload("res://scripts/world/world_builder.gd")
const Lighting = preload("res://scripts/world/home_lighting.gd")
const MANIFEST := "res://data/private_room_assets.json"
var _checks := 0
var _failures := 0
var _world: HomeWorld


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func():
		printerr("Private-room validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	_world = World.new()
	root.add_child(_world)
	_check(_world.build_world(), "The existing production world integrates all private rooms")
	await process_frame
	await physics_frame
	await physics_frame
	_check(manifest.objects.size() == 13, "All thirteen existing private-room identities are preserved")
	var reviewed := 0
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/home_source.json"))
	var originals: Dictionary = {}
	for item: Dictionary in source.model.objects:
		if item.has("id"):
			originals[str(item.id)] = item
	var totals := {"master": {"triangles": 0, "surfaces": 0}, "guest": {"triangles": 0, "surfaces": 0}, "office": {"triangles": 0, "surfaces": 0}}
	for id: String in manifest.objects:
		var entry: Dictionary = manifest.objects[id]
		var object: HomeObject = _world.get_objects()[id]
		var original: Dictionary = originals[id]
		_check(object.visual.scene_file_path == str(entry.asset), "The runtime uses the prepared source for " + id)
		var expected_position := Vector3(float(original.x), float(original.z) - float(original.sz) * 0.5 + 0.055, float(original.y))
		_check(object.position.is_equal_approx(expected_position) and is_equal_approx(object.rotation.y, -deg_to_rad(float(original.rotation))), "The saved position and yaw stay unchanged for " + id)
		_check(object.size.is_equal_approx(Vector3(float(original.sx), float(original.sz), float(original.sy))), "The nominal envelope stays compatible with existing layouts: " + id)
		var expected := _bounds(entry.local_bounds)
		_check(object.local_bounds.position.distance_to(expected.position) < 0.003 and object.local_bounds.end.distance_to(expected.end) < 0.003, "Imported geometry keeps the reviewed pivot and envelope: " + id)
		_check(object.local_bounds.position.y >= -0.001, "No furniture is sunk below its established floor pivot: " + id)
		var measured := _geometry(object.visual)
		_check(measured.triangles == int(entry.triangles) and measured.surfaces == int(entry.surface_count), "The resource budget measures real imported meshes: " + id)
		totals[entry.room].triangles += measured.triangles
		totals[entry.room].surfaces += measured.surfaces
		_check(object.collision_shapes.size() == entry.collision_parts.size(), "Compound collision remains explicit and bounded: " + id)
		if entry.reviewed:
			reviewed += 1
			var maps_preserved := true
			var local_materials := true
			var all_mipmapped := true
			for mesh: MeshInstance3D in object.visual.find_children("*", "MeshInstance3D", true, false):
				for surface in mesh.mesh.get_surface_count():
					var authored := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
					var active := mesh.get_active_material(surface) as StandardMaterial3D
					local_materials = local_materials and active != authored
					maps_preserved = maps_preserved and active.albedo_texture == authored.albedo_texture and active.normal_texture == authored.normal_texture and active.roughness_texture == authored.roughness_texture
					for texture: Texture2D in [active.albedo_texture, active.normal_texture, active.roughness_texture]:
						if texture != null:
							all_mipmapped = all_mipmapped and texture.get_image().has_mipmaps()
			_check(local_materials and maps_preserved, "Runtime edits own materials while keeping original PBR maps: " + id)
			_check(all_mipmapped, "Authored detail has distance-filtering mipmaps before runtime: " + id)
	_check(reviewed == 11, "Eleven movable identities use reviewed models; two retain explicit original geometry")
	_test_tints(manifest)
	_test_collisions()
	_test_static_assets(manifest, totals)
	await _test_door(manifest)
	await _test_lights()
	for room: String in totals:
		var budget: Dictionary = manifest.budgets[room]
		_check(totals[room].triangles == int(budget.triangles) and totals[room].surfaces == int(budget.surface_count), "Actual room resources match the declared total: " + room)
		_check(totals[room].triangles <= int(budget.max_triangles) and totals[room].surfaces <= int(budget.max_surfaces), "The prepared room stays inside its measured resource ceiling: " + room)
	_world.queue_free()
	await process_frame
	print("Private room assets: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_tints(manifest: Dictionary) -> void:
	for id: String in manifest.objects:
		var entry: Dictionary = manifest.objects[id]
		var object: HomeObject = _world.get_objects()[id]
		var before := _colors(object)
		var selected := Color("677e71")
		object.set_tint(selected)
		var after := _colors(object)
		var valid := true
		for name: String in before:
			valid = valid and after[name] == (selected if name.to_lower() in entry.tint_materials else before[name])
		_check(valid, "Color editing reaches only the intended finish and preserves accents: " + id)
		object.clear_tint()
		_check(_colors(object) == before, "Reset restores original authored colors: " + id)
	var first: HomeObject = _world.get_objects()["suite-night-a"]
	var second: HomeObject = _world.get_objects()["suite-night-b"]
	var untouched := _colors(second)
	first.set_tint(Color("624b34"))
	_check(_colors(second) == untouched, "Paired nightstands share geometry without sharing editable material state")
	first.clear_tint()
	var a := first.visual.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var b := second.visual.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	_check(a.mesh == b.mesh, "Paired nightstands reuse the same immutable imported mesh")


func _test_collisions() -> void:
	var desk: HomeObject = _world.get_objects()["office-desk"]
	_check(not _body_at(desk, Vector3(-0.20, 0.40, 0.30)), "The L-shaped desk keeps its empty inner seating space traversable")
	_check(not _body_at(desk, Vector3(0.30, 0.35, 0.30)), "The desk keeps empty space under its return")
	_check(_body_at(desk, Vector3(0.44, 0.725, 0.35)), "The desk return stays a real physical tabletop")
	_check(_body_at(desk, Vector3(-0.47, 0.35, -0.72)), "The desk cabinet remains a physical obstruction")
	var night: HomeObject = _world.get_objects()["suite-night-a"]
	_check(not _body_at(night, Vector3(0.0, 0.065, 0.0)), "Nightstand foot gaps do not become a single blocking volume")
	_check(_body_at(night, Vector3(0.0, 0.30, 0.0)), "The closed nightstand cabinet remains solid")
	_check(_body_at(night, Vector3(0.18, 0.04, 0.15)), "Nightstand collision follows the reviewed splayed foot")
	_check(not _body_at(night, Vector3(0.149, 0.06, 0.129)), "The earlier nightstand foot leaves no ghost collision beside the reviewed leg")
	var bed: HomeObject = _world.get_objects()["suite-bed"]
	_check(_body_at(bed, Vector3(0.630, 0.06, 0.790)), "Primary-bed feet are measured from the actual reviewed wood solids")
	_check(not _body_at(bed, Vector3(0.5994, 0.02, 0.6902)), "The old inset bed foot no longer blocks empty floor")
	_check(_body_at(bed, Vector3(-0.38, 0.82, 0.73)), "Raised reviewed pillows retain a matching interaction envelope")
	_check(not _body_at(bed, Vector3(0.882, 1.0, 0.975)), "The old wider bed headboard leaves no invisible collision strip")
	var guest: HomeObject = _world.get_objects()["guest-bed"]
	_check(_body_at(guest, Vector3(0.653, 0.06, 0.796)), "Guest-bed feet follow the reviewed oak component positions")
	_check(not _body_at(guest, Vector3(0.620, 0.05, 0.7425)), "The earlier guest-bed foot is removed from empty space")
	var rug: HomeObject = _world.get_objects()["office-rug"]
	_check(rug.collision_layer == 8 and not rug.placement_blocker, "The corrected rug remains pickable without blocking walking")
	_check(rug.local_bounds.position.y >= 0 and rug.local_bounds.end.y < 0.02, "The reviewed office rug is corrected within the template and remains thin")


func _test_static_assets(manifest: Dictionary, totals: Dictionary) -> void:
	for replacement: Dictionary in manifest.replaced_static:
		var count := 0
		var asset: Node3D
		var effective_path := _world.resolve_static_asset_path(str(replacement.replacement))
		for item: Dictionary in _world._static_assets:
			_check(str(item.path) != str(replacement.source), "No obsolete private-room batch remains alongside its replacement")
			if str(item.path) == effective_path:
				count += 1
				asset = item.node
		_check(count == 1, "Each original private-room batch is replaced exactly once: " + replacement.source)
		if asset == null:
			continue
		var measured := _geometry(asset)
		var room := "master" if str(replacement.source).contains("master") else "office"
		if effective_path != str(replacement.replacement):
			# The next authored pass moved only the original closet doorway to
			# its own room. Account for both retained pieces, not a second batch.
			var closet_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/closet_assets.json"))
			var door: Node3D = _world.get_node("closet-door-context")
			var door_geometry := _geometry(door)
			_check(measured.triangles + door_geometry.triangles == int(replacement.geometry.triangles), "Closet doorway and bedroom residual conserve the original static partition")
			_check(measured.triangles == int(closet_manifest.source_partition.retained_triangles) and door_geometry.triangles == int(closet_manifest.source_partition.reclassified_triangles), "Both new room assignments match their measured source portions")
			# This suite's baseline is the prior private-room resource set; the
			# closet suite measures its additional authored joinery separately.
			totals[room].triangles += int(replacement.geometry.triangles)
			totals[room].surfaces += int(replacement.geometry.surface_count)
		else:
			totals[room].triangles += measured.triangles
			totals[room].surfaces += measured.surfaces
			_check(measured.triangles == int(replacement.geometry.triangles), "Static partition matches its exact source accounting: " + room)
		if room == "office":
			var box_count := 0
			for shape: CollisionShape3D in asset.find_children("*", "CollisionShape3D", true, false):
				if shape.shape is BoxShape3D:
					box_count += 1
			_check(box_count == replacement.collision_parts.size(), "Office fittings use bounded compound boxes instead of book/leaf triangle collision")
			_world.set_room("office")
			_world.set_walls_mode("full")
			_check(asset.is_visible_in_tree(), "Office fittings appear with their wall")
			_world.set_walls_mode("hidden")
			_check(not asset.is_visible_in_tree(), "Office wall fittings follow the hidden-wall presentation")
			_world.set_walls_mode("full")
	var headboard := _world.find_child("suite-headboard", true, false) as Node3D
	_check(headboard != null, "The reviewed primary headboard has exactly one production mount")
	if headboard != null:
		var measured := _geometry(headboard)
		totals.master.triangles += measured.triangles
		totals.master.surfaces += measured.surfaces
		_check(measured.triangles == 1504, "The original headboard is replaced by its reviewed wood and diffuser geometry")
		_world.set_room("master")
		_check(headboard.is_visible_in_tree(), "The primary bedroom includes the new headboard")
		_world.set_room("guest")
		_check(not headboard.is_visible_in_tree(), "Other isolated rooms hide the primary headboard")
	var door_geometry := _geometry(_world._office_door)
	totals.office.triangles += door_geometry.triangles
	totals.office.surfaces += door_geometry.surfaces
	_check(door_geometry.triangles == int(manifest.office_door.triangles), "Door resource accounting includes the new frame and leaf once")
	_world.set_room("all")


func _test_door(manifest: Dictionary) -> void:
	_check(_world._office_door.scene_file_path == str(manifest.office_door_asset), "The existing hidden-door behavior uses the reviewed door scene")
	var pivot := _world._office_door.find_child("OfficeDoorPivot", true, false) as Node3D
	_check(pivot != null and pivot.position.is_equal_approx(Vector3(6.975, 0.065, 1.99)), "The reviewed door preserves its historical hinge pivot")
	var player: AnimationPlayer = _world._door_animation
	_check(player != null, "The reviewed hidden door retains its imported animation player")
	if player == null or pivot == null:
		return
	var clip := ""
	for candidate in player.get_animation_list():
		if str(candidate).ends_with("Open"):
			clip = candidate
	_check(not clip.is_empty(), "The historical Open clip is present")
	if clip.is_empty():
		return
	player.play(clip)
	player.seek(0, true)
	player.pause()
	var closed := pivot.quaternion
	await physics_frame
	await physics_frame
	var closed_probe := pivot.to_global(Vector3(0.375, 1.1, 0))
	_check(_door_at(closed_probe + Vector3(0, 0, 0.20), closed_probe - Vector3(0, 0, 0.20)), "The reviewed closed leaf has real collision in the opening")
	player.seek(player.get_animation(clip).length, true)
	_check(absf(pivot.quaternion.get_angle() - PI * 0.47) < 0.002, "The reviewed leaf opens to the original 84.6 degree endpoint")
	await physics_frame
	await physics_frame
	_check(not _door_at(closed_probe + Vector3(0, 0, 0.20), closed_probe - Vector3(0, 0, 0.20)), "Opening removes closed-door collision from the passage")
	_check(_door_at(pivot.to_global(Vector3(0.375, 1.1, 0.20)), pivot.to_global(Vector3(0.375, 1.1, -0.20))), "Collision follows the actual rotated reviewed leaf")
	player.seek(0, true)
	_check(pivot.quaternion.is_equal_approx(closed), "Reversing the existing clip restores the exact closed door pose")
	player.stop(true)
	await physics_frame


func _test_lights() -> void:
	var lighting := Lighting.new()
	root.add_child(lighting)
	lighting.bind_world(_world)
	lighting.set_room("all")
	lighting.set_preset("day", true)
	for id in ["suite-lamp-a", "suite-lamp-b", "master-headboard", "office-shelf-1", "office-shelf-2", "office-shelf-3", "office-shelf-4"]:
		_check(lighting.has_light(id), "The reviewed geometry keeps the existing light identity: " + id)
		if not lighting.has_light(id):
			continue
		lighting.set_light_power(id, true, true)
		var fixture: Dictionary = lighting._fixtures[id]
		_check(fixture.light.light_energy > 0 and not fixture.materials.is_empty(), "The actual reviewed light turns on with its independent emissive surface: " + id)
		lighting.set_light_power(id, false, true)
		_check(is_zero_approx(fixture.light.light_energy) and is_zero_approx(fixture.materials[0].emission_energy_multiplier), "Switching off removes both illumination and glow: " + id)
	lighting.queue_free()
	await process_frame


func _geometry(node: Node3D) -> Dictionary:
	var result := {"triangles": 0, "surfaces": 0}
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.name == "SelectionOutline":
			continue
		result.triangles += mesh.mesh.get_faces().size() / 3
		result.surfaces += mesh.mesh.get_surface_count()
	return result


func _colors(object: HomeObject) -> Dictionary:
	var colors: Dictionary = {}
	for mesh: MeshInstance3D in object.visual.find_children("*", "MeshInstance3D", true, false):
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as StandardMaterial3D
			colors[material.resource_name] = material.albedo_color
	return colors


func _body_at(object: HomeObject, local: Vector3) -> bool:
	var probe := SphereShape3D.new()
	probe.radius = 0.001
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.transform.origin = object.to_global(local)
	query.collision_mask = 2 | 8
	for hit: Dictionary in _world.get_world_3d().direct_space_state.intersect_shape(query, 64):
		if hit.collider == object:
			return true
	return false


func _door_at(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := _world.get_world_3d().direct_space_state.intersect_ray(query)
	return not hit.is_empty() and _world._office_door.is_ancestor_of(hit.collider)


func _bounds(value: Dictionary) -> AABB:
	var low := Vector3(value.min[0], value.min[1], value.min[2])
	var high := Vector3(value.max[0], value.max[1], value.max[2])
	return AABB(low, high - low)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
