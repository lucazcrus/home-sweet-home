class_name HomeLightFixtureFactory
extends RefCounted
## Connects authored fixture identities to the geometry actually in the world.
## Imported batches keep their shared material; a tiny, independent lens supplies
## per-fixture emission. There are no searches or geometry work after binding.

const Catalog = preload("res://scripts/world/light_catalog.gd")

var _world: Node3D
var _assets: Dictionary = {}
var _geometry: Dictionary = {}
var definitions: Array[Dictionary] = []


func setup(world: Node3D) -> void:
	_world = world
	_assets.clear()
	_geometry.clear()
	definitions.clear()
	definitions = world.get_light_definitions(Catalog.definitions())
	for node: Node in world.find_children("*", "Node3D", true, false):
		if not node.scene_file_path.is_empty():
			_assets[node.scene_file_path] = node
	var covered_assets: Dictionary = {}
	for entry in definitions:
		if entry.has("asset"):
			covered_assets[str(entry.asset)] = true
	for path: String in covered_assets:
		var asset: Node3D = _assets.get(path)
		if asset == null:
			continue
		for candidate: Node in asset.find_children("*", "MeshInstance3D", true, false):
			var mesh := candidate as MeshInstance3D
			if mesh.mesh == null:
				continue
			for index in mesh.mesh.get_surface_count():
				var original := mesh.get_active_material(index) as StandardMaterial3D
				if original == null or original.resource_name.to_lower() != "light":
					continue
				# Batches arrived with permanent emissiveStrength=.5. Leaving that
				# shared glow active defeats the Off state of every individual lens.
				# Duplicate also detaches the old collective facade-preset material.
				var neutral: StandardMaterial3D = original.duplicate()
				neutral.emission_enabled = false
				neutral.emission_energy_multiplier = 0.0
				mesh.set_surface_override_material(index, neutral)


func release_source_data() -> void:
	# Vertex arrays and scene lookup tables are only needed while binding. Active
	# fixtures keep their own real anchors and materials; idle lighting needs no
	# second CPU copy of all the imported source geometry.
	_geometry.clear()
	_assets.clear()
	_world = null


func create_static(entry: Dictionary, light_parent: Node3D) -> Dictionary:
	var asset: Node3D = _assets.get(str(entry.get("asset", "")))
	if asset == null:
		return {}
	var bounds := Catalog.bounds(entry)
	var owner := _find_geometry(asset, bounds)
	if owner == null:
		# In particular, skip old viewer-only downlights absent from the export.
		return {}
	var anchor := Node3D.new()
	anchor.name = "LightFixture_" + str(entry.id).validate_node_name()
	owner.add_child(anchor)
	anchor.global_transform = _world.global_transform * Transform3D(Basis.IDENTITY, bounds.get_center())
	var light := _make_light(entry)
	light_parent.add_child(light)
	light.global_position = _world.to_global(Catalog.vector(entry.light_position))
	var materials: Array[StandardMaterial3D] = []
	var shape := str(entry.get("emitter_shape", "none"))
	if shape != "none":
		materials.append(_create_lens(entry, anchor, bounds.get_center()))
	var target_bounds := bounds
	if entry.has("emitter_center") and entry.has("emitter_size"):
		var emitter_size := Catalog.vector(entry.emitter_size)
		target_bounds = target_bounds.merge(AABB(Catalog.vector(entry.emitter_center) - emitter_size * 0.5, emitter_size))
	return {"id": str(entry.id), "label": str(entry.label), "room": str(entry.room),
		"anchor": anchor, "bounds": AABB(target_bounds.position - bounds.get_center(), target_bounds.size).grow(0.012),
		"light": light, "on_energy": float(entry.on_energy), "materials": materials,
		"automatic_min_level": clampf(float(entry.get("automatic_min_level", 0.0)), 0.0, 1.0),
		"level": 0.0, "movable": false, "asset": str(entry.asset)}


func create_movable(entry: Dictionary, object: Node3D) -> Dictionary:
	if object == null:
		return {}
	var light := _make_light(entry)
	light.name = "WarmBulb"
	light.position.y = 0.20
	object.add_child(light)
	var materials: Array[StandardMaterial3D] = []
	for candidate: Node in object.find_children("*", "MeshInstance3D", true, false):
		var mesh := candidate as MeshInstance3D
		if mesh.mesh == null:
			continue
		for index in mesh.mesh.get_surface_count():
			var original := mesh.get_active_material(index) as StandardMaterial3D
			if original == null or original.resource_name.to_lower() not in ["lampshade", "light"]:
				continue
			# HomeObject already owns its materials: retaining that resource also
			# keeps color editing linked to this same shade, never another lamp.
			original.emission_enabled = true
			original.emission = Color("ffe0b7")
			original.emission_energy_multiplier = 0.0
			materials.append(original)
	return {"id": str(entry.id), "label": str(entry.label), "room": str(entry.room),
		"anchor": object, "bounds": object.get("local_bounds"), "light": light,
		"on_energy": float(entry.on_energy), "materials": materials, "level": 0.0,
		"movable": true, "asset": ""}


func _make_light(entry: Dictionary) -> OmniLight3D:
	var light := OmniLight3D.new()
	light.name = "FixtureLight_" + str(entry.id).validate_node_name()
	light.light_color = Color(str(entry.get("color", "ffe0b7")))
	light.light_energy = 0.0
	light.omni_range = float(entry.range)
	light.omni_attenuation = 1.4
	light.light_size = 0.10
	light.light_specular = 0.30
	light.shadow_enabled = bool(entry.get("shadow", false))
	light.shadow_bias = 0.025
	light.shadow_normal_bias = 0.20
	light.visible = false
	return light


func _find_geometry(asset: Node3D, bounds: AABB) -> MeshInstance3D:
	var key := asset.get_instance_id()
	if not _geometry.has(key):
		var surfaces: Array[Dictionary] = []
		for candidate: Node in asset.find_children("*", "MeshInstance3D", true, false):
			var node := candidate as MeshInstance3D
			if node.mesh == null:
				continue
			var relative := _world.global_transform.affine_inverse() * node.global_transform
			for index in node.mesh.get_surface_count():
				var arrays: Array = node.mesh.surface_get_arrays(index)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				surfaces.append({"node": node, "bounds": relative * node.get_aabb(),
					"transform": relative, "vertices": vertices})
		_geometry[key] = surfaces
	# Total batch AABBs are insufficient: they would expose targets in empty air.
	# Three vertices in the measured envelope verify an actual piece at this pose.
	var envelope := bounds.grow(0.008)
	for surface: Dictionary in _geometry[key]:
		if not envelope.intersects(surface.bounds):
			continue
		var hits := 0
		var transform: Transform3D = surface.transform
		for point: Vector3 in surface.vertices:
			if envelope.has_point(transform * point):
				hits += 1
				if hits >= 3:
					return surface.node as MeshInstance3D
	return null


func _create_lens(entry: Dictionary, anchor: Node3D, origin: Vector3) -> StandardMaterial3D:
	var node := MeshInstance3D.new()
	node.name = "IndependentLens"
	var extent := Catalog.vector(entry.get("emitter_size", [0.035, 0.035, 0.035]))
	var shape := str(entry.emitter_shape)
	if shape == "sphere":
		var mesh := SphereMesh.new()
		mesh.radius = extent.x * 0.5
		mesh.height = extent.y
		mesh.radial_segments = 12
		mesh.rings = 6
		node.mesh = mesh
	elif shape == "disc":
		var mesh := CylinderMesh.new()
		mesh.top_radius = extent.x * 0.5
		mesh.bottom_radius = extent.x * 0.5
		mesh.height = maxf(extent.y, 0.002)
		mesh.radial_segments = 16
		mesh.rings = 1
		node.mesh = mesh
	elif shape == "oval":
		node.mesh = _oval_lens()
	else:
		var mesh := BoxMesh.new()
		mesh.size = extent
		node.mesh = mesh
	node.position = Catalog.vector(entry.get("emitter_center", entry.center)) - origin
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.resource_name = str(entry.id) + "_lens"
	material.albedo_color = Color("e8dfcf")
	material.roughness = 0.52
	material.emission_enabled = true
	material.emission = Color(str(entry.get("color", "ffe0b7")))
	material.emission_energy_multiplier = 0.0
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = material
	anchor.add_child(node)
	return material


func _oval_lens() -> ArrayMesh:
	# Thin face on the existing 1.60 m oval LED, not a glowing mirror surface.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for segment in 73:
		var angle := TAU * float(segment) / 72.0
		for radius in [Vector2(0.811, 0.281), Vector2(0.789, 0.259)]:
			vertices.append(Vector3(0, cos(angle) * radius.x, sin(angle) * radius.y))
			normals.append(Vector3.LEFT)
		if segment < 72:
			var i := segment * 2
			indices.append_array(PackedInt32Array([i, i + 2, i + 1, i + 1, i + 2, i + 3]))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
