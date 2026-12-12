extends SceneTree
## Cross-room presentation against real imported assets, physics and camera entry.
## This verifies behavior in Godot, not visual appearance or performance on a Mac.

const World = preload("res://scripts/world/world_builder.gd")
const Lighting = preload("res://scripts/world/home_lighting.gd")
const CameraRig = preload("res://scripts/camera/orbit_camera.gd")
var _checks := 0
var _failures := 0
var _world: Node3D
var _lighting: Node3D
var _source: Dictionary


func _initialize() -> void:
	create_timer(50.0).timeout.connect(func():
		printerr("FAIL: Room presentation exceeded its deadline")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_source = JSON.parse_string(FileAccess.get_file_as_string("res://data/home_source.json"))
	_world = World.new()
	root.add_child(_world)
	_check(_world.build_world(), "The complete production house builds with its reviewed rooms")
	_lighting = Lighting.new()
	root.add_child(_lighting)
	_lighting.bind_world(_world)
	await physics_frame
	await physics_frame
	_test_identity()
	_test_architecture()
	_test_context()
	_test_daylight()
	_test_glass()
	_test_material_filtering()
	await _test_walk_entries()
	_lighting.free()
	_world.free()
	await process_frame
	print("Room presentation: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_identity() -> void:
	var original_ids: Array = _source.furniture_assets.keys()
	var current_ids: Array = _world.get_objects().keys()
	original_ids.sort()
	current_ids.sort()
	_check(current_ids == original_ids, "Existing layouts resolve every original furniture identity and no new duplicate furniture")
	_check(_world.get_rooms().size() == 13, "All thirteen original rooms remain available")
	for original: Dictionary in _source.rooms:
		var present: Dictionary = {}
		for room: Dictionary in _world.get_rooms():
			if room.id == original.id:
				present = room
				break
		_check(not present.is_empty() and present == original, "Room identity, bounds and navigation source remain unchanged: " + str(original.id))


func _test_architecture() -> void:
	_world.set_room("all")
	_world.set_walls_mode("full")
	var glass_count := 0
	var floor_count := 0
	var wood_count := 0
	var tile_count := 0
	for item: Dictionary in _world._architecture:
		var source: Dictionary = item.source
		var visual: MeshInstance3D = item.visual
		var body: StaticBody3D = item.body
		var original_size := Vector3(source.sx, source.sz, source.sy)
		var solid: CollisionShape3D
		for child: Node in body.get_children():
			if child is CollisionShape3D:
				solid = child
				break
		if source.material == "glass":
			glass_count += 1
			_check(visual.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Architectural glazing transmits direct sun: " + str(source.name))
			_check(solid != null and not solid.disabled and solid.shape is BoxShape3D and solid.shape.size.is_equal_approx(original_size) and (body.collision_layer & 1) != 0,
				"Transparent architectural glazing remains a solid physical barrier: " + str(source.name))
			var shadow: MeshInstance3D = item.get("shadow")
			_check(shadow == null or shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "No opaque hidden shadow substitute closes this glass opening: " + str(source.name))
		var is_floor := str(source.group) == "Pisos" or str(source.name) == "Lavabo escritório - piso cerâmico"
		if not is_floor or source.material not in ["woodFloor", "tile", "floor"] or str(source.name) == "Sala frontal 3,40 x 7,15 m":
			continue
		floor_count += 1
		var material := visual.material_override as ShaderMaterial
		_check(material != null and material.shader != null, "The retained floor receives a metric finish: " + str(source.name))
		_check(visual.mesh is BoxMesh and visual.mesh.size.is_equal_approx(original_size) and solid != null and solid.shape.size.is_equal_approx(original_size),
			"Floor geometry and collision dimensions remain unchanged: " + str(source.name))
		_check(body.position.is_equal_approx(Vector3(source.x, source.z, source.y)), "Floor finish does not raise or move the original slab: " + str(source.name))
		if material != null:
			if source.material == "woodFloor":
				wood_count += 1
				_check(material.get_shader_parameter("wood_map") is Texture2D and material.get_shader_parameter("wood_normal") is Texture2D,
					"Wood floors retain shared fine grain and relief: " + str(source.name))
				_check(material.get_shader_parameter("wood_color") == _world._materials[source.material].albedo_color,
					"Wood floor uses its original source color: " + str(source.name))
			else:
				tile_count += 1
				_check(material.get_shader_parameter("tile_color") == _world._materials[source.material].albedo_color,
					"Porcelain floor uses its original source color: " + str(source.name))
	_check(glass_count > 0 and floor_count > 0 and wood_count > 0 and tile_count > 0, "The presentation checks cover real glass, wood and tiled architecture")


func _test_context() -> void:
	for mapping in [["kitchen", "pool", "office"], ["office", "winter", "kitchen"], ["guest", "winter", "master"]]:
		var selected: String = mapping[0]
		var context: String = mapping[1]
		var unrelated: String = mapping[2]
		_world.set_room(selected)
		var context_meshes := 0
		var foreign_meshes := 0
		for item: Dictionary in _world._static_assets:
			if str(item.room) == context and item.node.is_visible_in_tree():
				context_meshes += item.node.find_children("*", "MeshInstance3D", true, false).size()
			if str(item.room) == unrelated and item.node.is_visible_in_tree():
				foreign_meshes += item.node.find_children("*", "MeshInstance3D", true, false).size()
		_check(context_meshes > 0, "An isolated room retains actual exterior meshes through its window: " + selected + " → " + context)
		_check(foreign_meshes == 0, "An unrelated furnished room stays hidden: " + selected + " / " + unrelated)
		if context == "pool":
			_check(_world._water.is_visible_in_tree(), "The kitchen's courtyard context keeps the original pool water visible")
		else:
			_check(not _world._water.is_visible_in_tree(), "The office and guest window context does not reveal the unrelated pool: " + selected)
		var boundary_count := 0
		for item: Dictionary in _world._architecture:
			var matching: bool = item.source.group == "Paredes do pátio" if context == "pool" else item.source.group == "Paredes jardim de inverno"
			if matching and item.visual.is_visible_in_tree():
				boundary_count += 1
		_check(boundary_count > 0, "The original exterior enclosure accompanies the window context: " + selected)
	_world.set_room("all")


func _test_daylight() -> void:
	_lighting.set_room("all")
	_lighting.set_preset("day", true)
	_check(_lighting.room_window_lights.size() == 6, "Six bounded daylight sources serve the other original openings")
	var daytime: Dictionary = {}
	var room_ids: Dictionary = {}
	for light: SpotLight3D in _lighting.room_window_lights:
		var id := str(light.get_meta("room"))
		room_ids[id] = true
		daytime[id] = light.light_energy
		_check(light.spot_range > 0 and light.spot_range <= 5.6 and not light.shadow_enabled,
			"Daylight fill has bounded reach and no extra shadow map: " + id)
		_check(light.visible and light.light_energy > 0 and light.spot_angle >= 45 and light.spot_angle <= 90,
			"The daylight source is broad and active in the complete house: " + id)
	_check(room_ids.size() == 6, "Each original opening has one source rather than duplicate fills")
	_lighting.set_curtain_opening(1.0)
	var living_open: float = _lighting.window_lights[0].light_energy
	_lighting.set_curtain_opening(0.0)
	_check(_lighting.window_lights[0].light_energy < living_open, "Closing the living curtain still dims its own window lighting")
	var independent := true
	for light: SpotLight3D in _lighting.room_window_lights:
		independent = independent and is_equal_approx(light.light_energy, float(daytime[str(light.get_meta("room"))]))
	_check(independent, "Closing the living curtain cannot dim daylight in the other rooms")
	_lighting.set_preset("night", true)
	for light: SpotLight3D in _lighting.room_window_lights:
		_check(light.light_energy >= 0 and light.light_energy < float(daytime[str(light.get_meta("room"))]),
			"The opening's daylight fades appropriately in the night preset: " + str(light.get_meta("room")))
	_lighting.set_room("kitchen")
	var visible := 0
	for light: SpotLight3D in _lighting.room_window_lights:
		if light.visible:
			visible += 1
			_check(str(light.get_meta("room")) == "kitchen", "Room isolation does not leave another room's daylight running visibly")
	_check(visible == 1, "Only the selected kitchen daylight remains visible in its isolated view")
	_lighting.set_room("all")
	_lighting.set_preset("day", true)


func _test_glass() -> void:
	var prepared: Node3D = load("res://assets/kitchen/kitchen-fittings.glb").instantiate()
	var raw: Dictionary = {}
	for mesh: MeshInstance3D in prepared.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(index) as StandardMaterial3D
			if material != null and material.resource_name in ["Vidro temperado · coifa", "Vidro fumê temperado · forno e micro-ondas"]:
				raw[material.resource_name] = material
	var fixed: Node3D = _world.get_node("kitchen-fittings")
	var affected := 0
	for mesh: MeshInstance3D in fixed.find_children("*", "MeshInstance3D", true, false):
		for index in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(index) as StandardMaterial3D
			if material == null or not raw.has(material.resource_name):
				continue
			affected += 1
			var source: StandardMaterial3D = raw[material.resource_name]
			_check(material.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA, "Glass uses the source's intended blended transparency: " + material.resource_name)
			_check(material.albedo_color == source.albedo_color and is_equal_approx(material.roughness, source.roughness),
				"The glass rendering correction preserves authored opacity, color and roughness: " + material.resource_name)
			_check(material != source, "The targeted glass override does not mutate the imported resource: " + material.resource_name)
	_check(affected == 2, "The glass correction stays confined to the two kitchen materials")
	prepared.free()


func _test_material_filtering() -> void:
	# Rendering exposed corrupt anisotropic fallback sampling on scalar-only
	# finishes with constant UVs. Compare real imported materials so the fix
	# cannot silently flatten their colors, remove PBR or replace their maps.
	var inspected := 0
	for entry in [
		{"id": "kitchen-fittings", "asset": "res://assets/kitchen/kitchen-fittings.glb", "materials": ["Vidro temperado · coifa", "Vidro fumê temperado · forno e micro-ondas", "Vitrocerâmica preta · superfície do cooktop"]},
		{"id": "garage-tiggo", "asset": "res://assets/garage/tiggo.glb", "materials": ["Obsidian metallic"]},
		{"id": "garage-volvo", "asset": "res://assets/garage/volvo.glb", "materials": ["Cloud Blue solid"]},
	]:
		var prepared: Node3D = load(entry.asset).instantiate()
		var original := _materials_by_name(prepared)
		var current := _materials_by_name(_world.get_node(str(entry.id)))
		for key: String in entry.materials:
			_check(original.has(key) and current.has(key), "The filtering regression covers the actual reviewed finish: " + key)
			if not original.has(key) or not current.has(key):
				continue
			inspected += 1
			var source: StandardMaterial3D = original[key]
			var material: StandardMaterial3D = current[key]
			_check(source.albedo_texture == null and material.albedo_texture == null and material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,
				"The solid finish avoids anisotropic fallback sampling without a substitute texture: " + key)
			_check(material.albedo_color == source.albedo_color, "The solid finish retains its authored color and opacity: " + key)
			var pbr_unchanged := material.clearcoat_enabled == source.clearcoat_enabled
			for property: String in ["roughness", "metallic", "metallic_specular", "clearcoat", "clearcoat_roughness"]:
				pbr_unchanged = pbr_unchanged and is_equal_approx(float(material.get(property)), float(source.get(property)))
			_check(pbr_unchanged, "The filtering correction retains original scalar PBR instead of hiding reflections: " + key)
			_check(material.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL and not material.emission_enabled and material.cull_mode == source.cull_mode,
				"The finish remains normally lit and uses its original culling: " + key)
		prepared.free()
	_check(inspected == 5, "All three kitchen finishes and both distinct car paints are covered")
	for entry in [
		{"id": "suite-bed", "asset": "res://assets/bedrooms/suite-bed.glb"},
		{"id": "living-rug", "asset": "res://assets/living/living-rug.glb"},
	]:
		var prepared: Node3D = load(entry.asset).instantiate()
		var original := _materials_by_name(prepared)
		var current := _materials_by_name(_world.get_objects()[entry.id].visual)
		var mapped := 0
		var detailed := 0
		var failures: Array[String] = []
		for key: String in original:
			var source: StandardMaterial3D = original[key]
			if source.albedo_texture == null:
				continue
			mapped += 1
			if source.normal_texture != null:
				detailed += 1
			if not current.has(key):
				failures.append(key + " missing")
				continue
			var material: StandardMaterial3D = current[key]
			var intact := material.texture_filter == BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			for property: String in ["albedo_texture", "normal_texture", "roughness_texture", "metallic_texture", "ao_texture"]:
				intact = intact and material.get(property) == source.get(property)
			if not intact:
				failures.append(key + " changed filtering or maps")
		_check(mapped > 0, "A real mapped textile exercises the textured branch: " + str(entry.id))
		_check(detailed > 0, "The textile retains genuine normal-map detail rather than a flat color: " + str(entry.id))
		_check(failures.is_empty(), "Every authored map and anisotropic filter remain intact on " + str(entry.id) + ": " + ", ".join(failures))
		prepared.free()


func _materials_by_name(node: Node) -> Dictionary:
	var result: Dictionary = {}
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		for index in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(index) as StandardMaterial3D
			if material != null:
				result[material.resource_name] = material
	return result


func _test_walk_entries() -> void:
	var camera := CameraRig.new()
	root.add_child(camera)
	await physics_frame
	var entered: Array[String] = []
	for room: Dictionary in _source.rooms:
		camera.set_walkthrough(false)
		_world.set_room(str(room.id))
		camera.set_room_view(room)
		await physics_frame
		camera.set_walkthrough(true)
		await physics_frame
		await physics_frame
		var available: bool = camera.is_walkthrough()
		_check(available, "Walk mode finds a clear, supported start in the actual room: " + str(room.id))
		if not available:
			continue
		entered.append(str(room.id))
		var feet: Vector3 = camera._walker.global_position
		var query := PhysicsRayQueryParameters3D.create(feet + Vector3.UP * .20, feet + Vector3.DOWN * .30, 1 | 2)
		query.exclude = [camera._walker.get_rid()]
		var support: Dictionary = root.world_3d.direct_space_state.intersect_ray(query)
		_check(not support.is_empty() and support.normal.y > .75, "The walking start rests on actual supporting geometry: " + str(room.id))
		var shape_query := PhysicsShapeQueryParameters3D.new()
		shape_query.shape = camera._walker_shape.shape
		shape_query.transform = Transform3D(Basis.IDENTITY, feet + camera._walker_shape.position + Vector3.UP * .015)
		shape_query.collision_mask = 1 | 2
		shape_query.exclude = [camera._walker.get_rid()]
		_check(root.world_3d.direct_space_state.intersect_shape(shape_query, 1).is_empty(), "The restored room has space for the player's actual capsule: " + str(room.id))
	print("Walk entry checked in real room geometry: ", ", ".join(entered))
	camera.set_walkthrough(false)
	camera.free()
	_world.set_room("all")
	await process_frame


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: " + label)
