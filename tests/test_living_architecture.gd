extends SceneTree
## Validate the actual finish meshes against the unchanged source room.

const Finish = preload("res://scripts/living/living_architecture.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/home_source.json"))
	var before := source.duplicate(true)
	var finish := Finish.new()
	root.add_child(finish)
	_check(finish.configure(source), "Finishes derive successfully from the existing source room")
	_check(source == before, "Authoring finishes do not change the house or furniture source data")
	var stats := finish.get_geometry_stats()
	_check(stats.triangles <= 350 and stats.draw_surfaces <= 8, "Static finish work stays within its bounded geometry and draw budget")
	_check(finish.find_children("*", "CollisionObject3D", true, false).is_empty(), "New finishes cannot obstruct walking or furniture placement")
	var initial_children := finish.get_child_count()
	finish.configure(source)
	_check(finish.get_child_count() == initial_children, "Repeated setup does not duplicate the finishes")
	var floor: MeshInstance3D = finish.get_node("FloorFinishes/PorcelainFinish")
	var floor_bounds := floor.transform * floor.mesh.get_aabb()
	var source_floor: AABB = stats.source_floor
	_check(is_equal_approx(floor_bounds.position.x, source_floor.position.x) and is_equal_approx(floor_bounds.end.x, source_floor.end.x)
		and is_equal_approx(floor_bounds.position.z, source_floor.position.z) and is_equal_approx(floor_bounds.end.z, source_floor.end.z), "Porcelain finish preserves the original floor footprint")
	_check(absf(floor.position.y - source_floor.end.y) < 0.001, "Finish overlay does not raise the walking floor")
	_check(floor.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "The finish plane does not create a second floor shadow")
	_check(floor.material_override is ShaderMaterial and floor.material_override.shader != null, "Porcelain uses the filtered module finish")
	var glazing: AABB = stats.source_glazing
	var center := glazing.get_center()
	var triangle_total := 2
	for group: Node3D in finish.get_children():
		for visual: MeshInstance3D in group.get_children():
			if group.name == "FloorFinishes":
				continue
			var triangles := visual.mesh.get_faces()
			triangle_total += triangles.size() / 3
			if group.name == "WindowFinishes":
				var preserves_opening := true
				for point in triangles:
					if absf(point.x - center.x) < glazing.size.x * 0.45 and absf(point.y - center.y) < glazing.size.y * 0.45:
						preserves_opening = false
				_check(preserves_opening, "Window profiles stay at the perimeter and leave the center clear")
	_check(triangle_total == stats.triangles, "Budget matches the mesh triangles that are actually rendered")
	var skirting: Node3D = finish.get_node("SkirtingFinishes")
	for visual: MeshInstance3D in skirting.get_children():
		var vertices := visual.mesh.get_faces()
		var preserves_passage := true
		for point in vertices:
			if point.z < 13.0 and point.x < 7.19:
				preserves_passage = false
		_check(preserves_passage, "No baseboard crosses the open kitchen and hallway connection")
	for room in ["all", "living", "facade", "garage", "kitchen", "office", "pool"]:
		for walls in ["full", "low", "hidden"]:
			for roof in [false, true]:
				finish.set_presentation(room, walls, roof)
				var interior: bool = room in ["all", "living"]
				_check(floor.is_visible_in_tree() == interior, "Floor finish follows room isolation")
				_check(skirting.is_visible_in_tree() == (interior and walls != "hidden"), "Baseboards follow their walls through cutaway and isolation")
				_check(finish.get_node("CeilingFinishes").visible == (interior and roof and walls == "full"), "Ceiling joints never float when the roof or walls are hidden")
				_check(finish.get_node("WindowFinishes").visible == (room in ["all", "living", "facade"] and walls != "hidden"), "Window frame stays attached to its visible architectural presentation")
	finish.queue_free()
	await process_frame
	print("Living architecture: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
