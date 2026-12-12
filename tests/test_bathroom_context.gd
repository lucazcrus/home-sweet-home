extends SceneTree
## The patio stays visible through the bath window, without leaves in the wall.

const World = preload("res://scripts/world/world_builder.gd")
const MANIFEST := "res://data/bathroom_context.json"
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	var replacement: Dictionary = manifest.replaced_static[0]
	var source := (load(str(replacement.source)) as PackedScene).instantiate() as Node3D
	var result := (load(str(replacement.replacement)) as PackedScene).instantiate() as Node3D
	root.add_child(source)
	root.add_child(result)
	var triangles := 0
	var surfaces := 0
	for mesh: MeshInstance3D in result.find_children("*", "MeshInstance3D", true, false):
		var original := source.find_child(str(mesh.name), true, false) as MeshInstance3D
		_check(original != null, "The original patio surface survives: " + str(mesh.name))
		if original == null:
			continue
		# get_faces() uses a derived, welded triangle cache. Its coordinate
		# snapping amplified a measured 9.54-micrometer import difference into
		# 0.1001 mm. Read the actual imported vertex/index arrays instead.
		var faces := _indexed_faces(mesh.mesh)
		var old_faces := _indexed_faces(original.mesh)
		triangles += faces.size() / 3
		surfaces += mesh.mesh.get_surface_count()
		if str(mesh.name) == "Surface_0":
			_check(faces == old_faces, "Soil, pebbles and the complete non-foliage source surface remain exact")
		else:
			var cleared := true
			for vertex: Vector3 in faces:
				cleared = cleared and vertex.z >= 3.49 - .00001
			_check(cleared, "No rendered leaf or stem reaches the bath side of the wall: " + str(mesh.name))
			var z_error := 0.0
			if str(mesh.name) == "Surface_2" and (original.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0 and (mesh.mesh.surface_get_format(0) & Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES) != 0:
				# Compression quantizes positions within each surface AABB. The
				# clip changes only min Z; imported X/Y must remain byte-exact.
				# Bound Z by one 16-bit position cell plus one float32 ULP.
				var source_box: AABB = original.mesh.get_aabb()
				var result_box: AABB = mesh.mesh.get_aabb()
				z_error = maxf(source_box.size.z, result_box.size.z) / 65535.0 + maxf(absf(source_box.end.z), absf(result_box.end.z)) * pow(2.0, -23.0)
			var preserved: Dictionary = {}
			for i in range(0, faces.size(), 3):
				var corners := _triangle_corners(faces, i)
				var key := _triangle_xy_key(corners)
				var candidates: Array = preserved.get(key, [])
				candidates.append(corners)
				preserved[key] = candidates
			var exact := true
			var largest_z_delta := 0.0
			for i in range(0, old_faces.size(), 3):
				if minf(old_faces[i].z, minf(old_faces[i + 1].z, old_faces[i + 2].z)) < 3.49:
					continue
				var corners := _triangle_corners(old_faces, i)
				var key := _triangle_xy_key(corners)
				var candidates: Array = preserved.get(key, [])
				var matched := false
				for j in candidates.size():
					var delta := _triangle_z_delta(corners, candidates[j])
					if delta <= z_error:
						largest_z_delta = maxf(largest_z_delta, delta)
						candidates.remove_at(j)
						matched = true
						break
				exact = exact and matched
			_check(exact, "Every exterior triangle retains exact X/Y and Z within its measured import cell: " + str(mesh.name))
			if z_error > 0:
				print("Context stem import: maximum Z delta %.12f m; one-cell bound %.12f m; exact X/Y" % [largest_z_delta, z_error])
	_check(triangles == 15976 and triangles == int(manifest.geometry.triangles), "The geometric correction adds only eight triangles")
	_check(surfaces == 3, "The correction retains the original three material surfaces")
	_check(result.find_children("*", "CollisionObject3D", true, false).is_empty(), "The patio import contains no collision")
	source.free()
	result.free()
	var world := World.new()
	root.add_child(world)
	_check(world.build_world(), "The production world loads the corrected patio context")
	var old_count := 0
	var new_count := 0
	var context: Node3D
	for node: Node in world.find_children("*", "Node3D", true, false):
		old_count += 1 if node.scene_file_path == str(replacement.source) else 0
		if node.scene_file_path == str(replacement.replacement):
			new_count += 1
			context = node as Node3D
	_check(old_count == 0 and new_count == 1, "Only the corrected context is instantiated")
	_check(world.resolve_static_asset_path(str(replacement.source)) == str(replacement.replacement), "Existing source fixture references resolve to the corrected asset")
	if context != null:
		_check(context.find_children("*", "CollisionObject3D", true, false).is_empty(), "The landscape still has collision disabled in the production world")
		world.set_room("bath")
		_check(context.is_visible_in_tree(), "Exterior planting remains visible through the bathroom window")
		world.set_room("pool")
		_check(context.is_visible_in_tree(), "The original courtyard presentation retains its planting")
	world.free()
	await process_frame
	print("Bathroom exterior context: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _indexed_faces(mesh: Mesh) -> PackedVector3Array:
	var result := PackedVector3Array()
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty():
			result.append_array(vertices)
		else:
			for index in indices:
				result.append(vertices[index])
	return result


func _triangle_corners(points: PackedVector3Array, index: int) -> Array[Vector3]:
	var corners: Array[Vector3] = [points[index], points[index + 1], points[index + 2]]
	corners.sort_custom(_corner_less)
	return corners


func _corner_less(a: Vector3, b: Vector3) -> bool:
	if a.x != b.x:
		return a.x < b.x
	if a.y != b.y:
		return a.y < b.y
	return a.z < b.z


func _triangle_xy_key(corners: Array[Vector3]) -> String:
	var xy := PackedFloat32Array()
	for corner in corners:
		xy.append(corner.x)
		xy.append(corner.y)
	return xy.to_byte_array().hex_encode()


func _triangle_z_delta(before: Array[Vector3], after: Array[Vector3]) -> float:
	var largest := 0.0
	for i in 3:
		if before[i].x != after[i].x or before[i].y != after[i].y:
			return INF
		largest = maxf(largest, absf(before[i].z - after[i].z))
	return largest


func _check(passed: bool, label: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: " + label)
