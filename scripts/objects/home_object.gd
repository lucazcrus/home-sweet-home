class_name HomeObject
extends StaticBody3D
## Stable app identity and behaviour live outside imported geometry.
## Layer 1: architecture; 2: solid furniture; 4: walker; 8: pick-only decor.

const LivingMaterials = preload("res://scripts/living/living_materials.gd")
const RoomMaterials = preload("res://scripts/world/room_materials.gd")

var object_id := ""
var display_name := ""
var source_data: Dictionary = {}
var size := Vector3.ONE
var visual: Node3D
var material_key := ""
var tint_override := ""
var collision: CollisionShape3D
var collision_shapes: Array[CollisionShape3D] = []
var local_bounds := AABB()
var original_state: Dictionary = {}
var placement_blocker := true
var _selection: MeshInstance3D
var _selection_material: StandardMaterial3D
var _tint_materials: Array[StandardMaterial3D] = []
var _original_colors: Array[Color] = []


func configure(data: Dictionary, visual_node: Node3D) -> void:
	source_data = data.duplicate(true)
	object_id = str(data.get("id", ""))
	display_name = str(data.get("label", data.get("name", "Furniture")))
	name = object_id.validate_node_name()
	material_key = str(data.get("material", "wood"))
	size = Vector3(float(data.get("sx", 1)), float(data.get("sz", 1)), float(data.get("sy", 1)))
	# Legacy geometry has a floor-level pivot, not a centre pivot.
	position = Vector3(float(data.get("x", 0)), float(data.get("z", size.y / 2.0)) - size.y / 2.0 + 0.055, float(data.get("y", 0)))
	rotation.y = -deg_to_rad(float(data.get("rotation", 0)))
	visual = visual_node
	visual.name = "Visual"
	add_child(visual)
	local_bounds = _measure_visual(visual)
	if local_bounds.size.length_squared() < 0.000001:
		local_bounds = AABB(Vector3(-size.x / 2.0, 0, -size.z / 2.0), size)
	var original_name := str(data.get("name", "")).to_lower()
	placement_blocker = not (original_name.contains("tapete") or original_name.contains("abajur"))
	collision_layer = 2 if placement_blocker else 8
	collision_mask = 0
	_build_collisions(data.get("collision_parts", []))
	_prepare_materials(visual)
	_build_selection()
	original_state = get_state()
	add_to_group("editable_furniture")


func _build_collisions(parts: Array) -> void:
	# Keep empty space under tables and inside an L-shaped desk traversable.
	# Metadata comes from the original, unbatched geometry, before GLB merging.
	for part: Dictionary in parts:
		var center: Array = part.get("center", [])
		var extent: Array = part.get("size", [])
		var orientation: Array = part.get("rotation", [])
		if center.size() != 3 or extent.size() != 3 or orientation.size() != 4:
			continue
		var part_size := Vector3(float(extent[0]), float(extent[1]), float(extent[2]))
		if minf(part_size.x, minf(part_size.y, part_size.z)) < 0.003:
			continue
		var part_shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part_size.max(Vector3.ONE * 0.006)
		part_shape.shape = box
		part_shape.position = Vector3(float(center[0]), float(center[1]), float(center[2]))
		part_shape.quaternion = Quaternion(float(orientation[0]), float(orientation[1]), float(orientation[2]), float(orientation[3])).normalized()
		part_shape.name = "PartCollision_%03d" % collision_shapes.size()
		add_child(part_shape)
		collision_shapes.append(part_shape)
	if collision_shapes.is_empty():
		var fallback := CollisionShape3D.new()
		fallback.name = "InteractionShape"
		var box := BoxShape3D.new()
		box.size = local_bounds.size.max(Vector3.ONE * 0.025)
		fallback.shape = box
		fallback.position = local_bounds.get_center()
		add_child(fallback)
		collision_shapes.append(fallback)
	collision = collision_shapes[0]


func _measure_visual(root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and node.mesh != null:
			var relative: Transform3D = global_transform.affine_inverse() * node.global_transform
			var bounds: AABB = relative * node.get_aabb()
			result = bounds if first else result.merge(bounds)
			first = false
		for child in node.get_children():
			stack.append(child)
	return result


func _prepare_materials(root: Node) -> void:
	var all_materials: Array[StandardMaterial3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MeshInstance3D and node.mesh != null:
			for surface in node.mesh.get_surface_count():
				var existing: Material = node.get_active_material(surface)
				if existing is StandardMaterial3D:
					var material: StandardMaterial3D = existing.duplicate()
					if source_data.get("material_profile", "") == "living":
						LivingMaterials.apply(material, "rug" if object_id == "living-rug" else "")
					elif source_data.get("material_profile", "") == "living_reviewed":
						LivingMaterials.apply(material, "", false, true)
					elif source_data.get("material_profile", "") == "authored":
						RoomMaterials.apply_authored(material)
					if node.mesh is ArrayMesh and node.mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_COLOR:
						material.vertex_color_use_as_albedo = true
						material.vertex_color_is_srgb = false
					node.set_surface_override_material(surface, material)
					all_materials.append(material)
					var tint_keys: Array = source_data.get("tint_materials", [material_key.to_lower()])
					if material.resource_name.to_lower() in tint_keys:
						_tint_materials.append(material)
		for child in node.get_children():
			stack.append(child)
	# Unknown imported materials remain editable, without mutating shared resources.
	if _tint_materials.is_empty() and not all_materials.is_empty():
		_tint_materials.append(all_materials[0])
	for material in _tint_materials:
		_original_colors.append(material.albedo_color)


func _build_selection() -> void:
	_selection = MeshInstance3D.new()
	_selection.name = "SelectionOutline"
	_selection.layers = 1 << 19
	_selection_material = StandardMaterial3D.new()
	_selection_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_selection_material.albedo_color = Color("337ceb")
	_selection_material.no_depth_test = true
	_selection_material.render_priority = 1
	var lines := ImmediateMesh.new()
	lines.surface_begin(Mesh.PRIMITIVE_LINES, _selection_material)
	var b := local_bounds.grow(0.012)
	var vertices: Array[Vector3] = []
	for i in 8:
		vertices.append(b.get_endpoint(i))
	for edge in [[0, 1], [0, 2], [0, 4], [1, 3], [1, 5], [2, 3], [2, 6], [3, 7], [4, 5], [4, 6], [5, 7], [6, 7]]:
		lines.surface_add_vertex(vertices[edge[0]])
		lines.surface_add_vertex(vertices[edge[1]])
	lines.surface_end()
	_selection.mesh = lines
	_selection.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_selection.visible = false
	add_child(_selection)


func set_selected(selected: bool) -> void:
	if is_instance_valid(_selection):
		_selection.visible = selected
	set_placement_valid(true)


func set_placement_valid(valid: bool) -> void:
	if _selection_material != null:
		_selection_material.albedo_color = Color("337ceb") if valid else Color("da5b51")


func set_tint(color: Color) -> void:
	tint_override = "#" + color.to_html(false)
	for material in _tint_materials:
		material.albedo_color = Color(color, material.albedo_color.a)


func clear_tint() -> void:
	tint_override = ""
	for i in _tint_materials.size():
		_tint_materials[i].albedo_color = _original_colors[i]


func get_state() -> Dictionary:
	return {"id": object_id, "position": [position.x, position.y, position.z], "rotation_y": rotation.y, "tint": tint_override}


func apply_state(state: Dictionary) -> void:
	var p: Array = state.get("position", [position.x, position.y, position.z])
	position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	rotation.y = float(state.get("rotation_y", rotation.y))
	var color := str(state.get("tint", ""))
	if color.is_empty():
		clear_tint()
	else:
		set_tint(Color.from_string(color, Color.WHITE))


func get_world_bounds() -> AABB:
	return global_transform * local_bounds
