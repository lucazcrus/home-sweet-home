extends SceneTree
## Import/geometry budgets and real primary-bath physics, through HomeWorld.

const World = preload("res://scripts/world/world_builder.gd")
const Lighting = preload("res://scripts/world/home_lighting.gd")
const MANIFEST := "res://data/primary_bath_assets.json"
var _world: HomeWorld
var _checks := 0
var _failures := 0


func _initialize() -> void:
	create_timer(60).timeout.connect(func():
		printerr("Primary bathroom validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	_world = World.new()
	root.add_child(_world)
	_check(_world.build_world(), "Production HomeWorld imports the primary bathroom")
	await process_frame
	await physics_frame
	await physics_frame
	var totals := {"triangles": 0, "surfaces": 0}
	for entry: Dictionary in manifest.assets:
		var fixture := _world.find_child(str(entry.id), true, false) as Node3D
		_check(fixture != null, "Prepared fixture is mounted once: " + str(entry.id))
		if fixture == null:
			continue
		var geometry := _geometry(fixture)
		_check(geometry.triangles == int(entry.triangles), "Imported triangle count matches authoring: " + str(entry.id))
		_check(geometry.surfaces == int(entry.surface_count), "Parts are batched into measured surfaces: " + str(entry.id))
		totals.triangles += geometry.triangles
		totals.surfaces += geometry.surfaces
		var collision := fixture.get_node_or_null("FixedCollision") as StaticBody3D
		_check(collision != null and collision.get_child_count() == entry.collision_parts.size(), "Explicit component boxes replace a solid fixture envelope: " + str(entry.id))
		var valid_maps := true
		var valid_normals := true
		for mesh: MeshInstance3D in fixture.find_children("*", "MeshInstance3D", true, false):
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.get_active_material(surface) as StandardMaterial3D
				_check(material != null, "The imported PBR material remains inspectable: " + str(entry.id))
				if material == null:
					continue
				for texture: Texture2D in [material.albedo_texture, material.normal_texture, material.roughness_texture]:
					if texture != null:
						valid_maps = valid_maps and texture.get_image().has_mipmaps()
				var arrays := mesh.mesh.surface_get_arrays(surface)
				for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
					valid_normals = valid_normals and normal.is_finite() and normal.length() > 0.9
		_check(valid_maps, "Authored maps have real imported distance mipmaps: " + str(entry.id))
		_check(valid_normals, "Authored normals remain finite and unit length after import: " + str(entry.id))
	_check(totals.triangles <= 80000 and totals.surfaces < 30, "Entire primary bathroom respects the 80k/30-surface ceiling")
	var no_placeholders := true
	for item: Dictionary in _world._architecture:
		no_placeholders = no_placeholders and item.source.name not in ["Bancada banho suíte", "Box banho suíte"]
	_check(no_placeholders, "Both original solid bathroom placeholders are absent")
	_test_physics()
	_test_mirror_face(manifest)
	await _test_light()
	_world.set_walls_mode("full")
	_world.set_room("bath")
	for entry: Dictionary in manifest.assets:
		var fixture := _world.find_child(str(entry.id), true, false) as Node3D
		_check(fixture != null and fixture.is_visible_in_tree(), "Bathroom selection retains the authored fixture: " + str(entry.id))
	_world.set_room("kitchen")
	for entry: Dictionary in manifest.assets:
		var fixture := _world.find_child(str(entry.id), true, false) as Node3D
		_check(fixture != null and not fixture.is_visible_in_tree(), "Unrelated room selection hides the authored fixture: " + str(entry.id))
	_world.queue_free()
	await process_frame
	print("Primary bathroom assets: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_physics() -> void:
	var hit := _ray(Vector3(1.7, 1.3, 3.125), Vector3(1.7, 0.70, 3.125))
	_check(_belongs(hit, "primary-vanity") and hit.position.y >= 0.77 and hit.position.y <= 0.80, "A real physics ray enters the basin and reaches its recessed bottom, not a top plug")
	hit = _ray(Vector3(1.73, 0.8, 2.03), Vector3(1.73, 0.20, 2.03))
	_check(_belongs(hit, "primary-toilet") and hit.position.y >= 0.30 and hit.position.y <= 0.325, "WC seat and bowl have a physical aperture through their rim")
	hit = _ray(Vector3(0.83, 1.0, 2.75), Vector3(0.83, 1.0, 1.95))
	_check(hit.is_empty(), "The shower opening is physically open, without the original glass-box obstacle")
	hit = _ray(Vector3(0.95, 1.2, 2.30), Vector3(1.30, 1.2, 2.30))
	_check(_belongs(hit, "primary-shower"), "The thin fixed glass remains an actual collision boundary")
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.22
	capsule.height = 1.65
	for z in [2.70, 2.50, 2.30, 2.10]:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = capsule
		query.transform.origin = Vector3(0.83, 0.98, z)
		query.collision_mask = 1
		_check(_world.get_world_3d().direct_space_state.intersect_shape(query).is_empty(), "A standing 44cm-wide capsule clears the open shower entrance at z=" + str(z))


func _test_mirror_face(manifest: Dictionary) -> void:
	var mirror: Dictionary = manifest.mirrors[0]
	var resource := load(str(mirror.asset)) as PackedScene
	var instance := resource.instantiate() as Node3D
	var matches := 0
	var plane_ok := true
	for mesh: MeshInstance3D in instance.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(index) as StandardMaterial3D
			if material == null or material.resource_name != str(mirror.material):
				continue
			matches += 1
			var arrays := mesh.mesh.surface_get_arrays(index)
			for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				plane_ok = plane_ok and absf(vertex.z - float(mirror.center[2])) < 0.0001
			for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
				plane_ok = plane_ok and normal.dot(Vector3.FORWARD) > 0.99
	_check(matches == 1 and plane_ok, "Mirror reflection is a dedicated flat forward-facing surface; frame and back stay separate")
	instance.free()


func _test_light() -> void:
	var lighting := Lighting.new()
	root.add_child(lighting)
	lighting.bind_world(_world)
	lighting.set_room("all")
	lighting.set_preset("day", true)
	_check(lighting.has_light("primary-bath-mirror"), "The mirror bar has its own persistent interaction identity")
	if lighting.has_light("primary-bath-mirror"):
		lighting.set_light_power("primary-bath-mirror", true, true)
		var fixture: Dictionary = lighting._fixtures["primary-bath-mirror"]
		_check(fixture.light.light_energy > 0 and not fixture.materials.is_empty(), "Mirror lamp powers its actual illumination and emissive strip")
		lighting.set_light_power("primary-bath-mirror", false, true)
		_check(is_zero_approx(fixture.light.light_energy) and is_zero_approx(fixture.materials[0].emission_energy_multiplier), "Switching off removes both mirror light and visible glow")
	lighting.queue_free()
	await process_frame


func _geometry(node: Node3D) -> Dictionary:
	var result := {"triangles": 0, "surfaces": 0}
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		result.triangles += mesh.mesh.get_faces().size() / 3
		result.surfaces += mesh.mesh.get_surface_count()
	return result


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _belongs(hit: Dictionary, id: String) -> bool:
	if hit.is_empty():
		return false
	var fixture := _world.find_child(id, true, false)
	return fixture != null and fixture.is_ancestor_of(hit.collider)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
