extends SceneTree
## Actual curtain animation and HUD gesture lifecycle, without personal saves.

const CurtainsScript = preload("res://scripts/living/living_curtains.gd")
const HUDScript = preload("res://scripts/ui/home_hud.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(15.0).timeout.connect(func():
		printerr("Curtain test watchdog expired.")
		quit(1))
	root.size = Vector2i(1000, 680)
	var curtains = CurtainsScript.new()
	root.add_child(curtains)
	await process_frame
	_check(curtains.get_child_count() == 3, "Two fabric panels and one instanced track are constructed")
	_check(curtains.get_triangle_count() == 15972, "Fabric and complete hardware stay within their 15,972 triangle budget")
	_check(curtains.position.is_equal_approx(Vector3(8.145, 4.4, 19.72)), "Curtains sit in the existing pocket behind the upper closure")
	_check(curtains.find_children("*", "CollisionObject3D", true, false).is_empty(), "Soft curtains do not create rigid walking obstacles")
	_check(is_equal_approx(curtains.get_open_amount(), 0.72), "Initial opening is reproducible")
	curtains.build()
	_check(curtains.get_child_count() == 3, "Repeated build is idempotent")
	_test_geometry(curtains)
	var events: Array[float] = []
	curtains.opening_changed.connect(func(value: float): events.append(value))
	curtains.set_open_amount(1.0)
	_check(is_equal_approx(curtains.get_open_amount(), 1.0), "Persistence reads the target during animation")
	_check(curtains._motion.is_running(), "Opening creates an automatically running Tween")
	# Step the real production Tween at known times. A slow CI frame can finish
	# the motion before a SceneTreeTimer resumes, so wall-clock sleeps cannot
	# reliably sample an intermediate animation pose.
	curtains._motion.pause()
	curtains._motion.custom_step(0.12)
	var midpoint: float = curtains.get_display_open_amount()
	_check(midpoint > 0.72 and midpoint < 1.0, "Opening passes through an intermediate pose")
	curtains.set_open_amount(0.0)
	_check(is_equal_approx(curtains.get_display_open_amount(), midpoint), "Reversing retains the current pose")
	_check(curtains._motion.is_running(), "Reversing creates an automatically running Tween")
	curtains._motion.pause()
	curtains._motion.custom_step(0.10)
	_check(curtains.get_display_open_amount() < midpoint, "Reversed motion moves continuously toward closed")
	curtains._motion.custom_step(1.15)
	_check(is_equal_approx(curtains.get_display_open_amount(), 0.0), "Closing reaches its exact endpoint")
	_check(events.size() == 2, "Animation emits target changes, not a signal for every frame")
	curtains.set_open_amount(0.35, true)
	_check(is_equal_approx(curtains.get_display_open_amount(), 0.35), "Scrubbing applies a partial opening immediately")
	for material in curtains._fabrics:
		_check(is_equal_approx(material.get_shader_parameter("opening"), 0.35), "Both panel uniforms share the displayed opening")
	curtains.set_open_amount(NAN)
	_check(is_equal_approx(curtains.get_open_amount(), 0.35), "Non-finite input cannot corrupt the animation")
	curtains.set_open_amount(4.0, true)
	_check(is_equal_approx(curtains.get_open_amount(), 1.0), "Out-of-range input is clamped")
	var independent = CurtainsScript.new()
	root.add_child(independent)
	_check(is_equal_approx(independent._fabrics[0].get_shader_parameter("opening"), 0.72), "Separate curtain instances do not share mutable uniforms")
	var hud = HUDScript.new()
	root.add_child(hud)
	await process_frame
	await process_frame
	var counts := {"begin": 0, "preview": 0, "commit": 0, "last": -1.0}
	hud.curtain_edit_started.connect(func(): counts.begin += 1)
	hud.curtain_opening_preview.connect(func(value: float):
		counts.preview += 1
		counts.last = value)
	hud.curtain_opening_requested.connect(func(value: float):
		counts.commit += 1
		counts.last = value)
	hud._curtain_slider.drag_started.emit()
	for value in [0.4, 0.3, 0.2]:
		hud._curtain_slider.value = value
	_check(counts.begin == 1 and counts.preview == 3, "A slider gesture begins one edit with live preview")
	await create_timer(0.25).timeout
	_check(counts.commit == 0, "An active drag never creates timer-driven history entries")
	hud._curtain_slider.drag_ended.emit(true)
	_check(counts.commit == 1 and is_equal_approx(counts.last, 0.2), "Release commits the final value once")
	hud.set_curtain_opening(0.6)
	_check(counts.preview == 3 and counts.commit == 1, "Programmatic synchronization does not emit edits")
	hud._curtain_slider.drag_started.emit()
	hud._curtain_slider.value = 0.1
	hud.cancel_curtain_edit()
	hud.set_curtain_opening(0.6)
	hud._curtain_slider.value = 0.9
	hud._curtain_slider.drag_ended.emit(true)
	_check(counts.commit == 1, "Cancelling a held gesture does not commit its preview")
	_check(is_equal_approx(hud._curtain_slider.value, 0.6), "Cancelled thumb movement restores the prior target")
	hud._curtain_slider.value = 0.65
	await create_timer(0.25).timeout
	_check(counts.commit == 2, "Keyboard changes commit after their short debounce")
	hud._request_curtain_opening(1.0)
	_check(counts.commit == 3 and is_equal_approx(counts.last, 1.0), "Endpoint buttons request one discrete edit")
	hud.set_curtains_available(false)
	_check(not hud._curtain_slider.editable and hud._curtain_open.disabled and hud._curtain_closed.disabled, "Curtain controls can be disabled outside the living room")
	var controls = hud._root.find_child("SceneControls", true, false)
	_check(controls.get_global_rect().end.x <= hud._inspector.get_global_rect().position.x, "Scene controls fit beside the inspector at 1000 px")
	_check(hud._curtain_slider.size.x >= 120.0, "The curtain slider retains a usable width")
	curtains.queue_free()
	independent.queue_free()
	hud.queue_free()
	await process_frame
	print("Curtains: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_geometry(curtains: Node3D) -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/home_source.json"))
	var floor := _source_bounds(source, "Sala frontal 3,40 x 7,15 m")
	var glass := _source_bounds(source, "Vidro alto frontal")
	var closure := _source_bounds(source, "Sala alta - fechamento superior do vidro")
	var ceiling := _source_bounds(source, "Forro de gesso - Cobertura da sala alta")
	var clearance: float = curtains.position.y - curtains.DROP - floor.end.y
	_check(clearance >= 0.015 and clearance <= 0.025, "The weighted hem clears the existing floor by about 20 mm")
	_check(is_equal_approx(curtains.position.x, glass.get_center().x), "Both panels stay centered on the existing glass")
	_check(not curtains.is_processing() and not curtains.is_physics_processing(), "The curtain has no idle cloth or frame-processing loop")
	var fabric_triangles := 0
	for panel: MeshInstance3D in curtains._panels:
		_check(panel.mesh.surface_get_array_len(0) == 4025, "Each panel uses 4,025 shared vertices")
		_check(panel.mesh.surface_get_array_index_len(0) == 23040, "Each fold has enough indexed segments for a rounded silhouette")
		fabric_triangles += panel.mesh.surface_get_array_index_len(0) / 3
		_check(_faces_match_normals(panel.mesh), "Mirrored panels retain coherent room-facing winding and normals")
		var arrays: Array = panel.mesh.surface_get_arrays(0)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var stride: int = curtains.HORIZONTAL_SEGMENTS + 1
		_check(uvs[stride].y < 0.02 and uvs[(curtains.VERTICAL_SEGMENTS - 1) * stride].y > 0.98,
			"Additional vertex rows resolve the header and doubled hem")
		_check(panel.custom_aabb.encloses(panel.mesh.get_aabb()), "The culling volume encloses the undeformed fabric")
		var envelope: AABB = panel.custom_aabb
		envelope.position += curtains.position
		_check(envelope.position.z > closure.end.z and envelope.end.z < glass.position.z,
			"Every curtain pose fits behind the closure and in front of the glass")
		_check(envelope.position.y > floor.end.y, "The full deformation envelope cannot cut through the floor")
		for obstacle in ["Pórtico alto - ombreira direita", "Pedra natural - cabeçalho", "Pedra natural - embasamento", "Entrada - fundo escuro do ripado"]:
			_check(not envelope.intersects(_source_bounds(source, obstacle)), "Fabric envelope clears the existing " + obstacle)
	var track: MultiMeshInstance3D = curtains._track
	_check(track.multimesh.instance_count == 51 and track.multimesh.mesh.size.is_equal_approx(Vector3.ONE),
		"Rails, caps, mounts and twenty carriers use one 51-instance hardware draw")
	_check(curtains._carriers.size() == 20, "Each panel is suspended by ten carriers")
	var hardware_triangles: int = track.multimesh.mesh.get_mesh_arrays()[Mesh.ARRAY_INDEX].size() / 3 * track.multimesh.instance_count
	_check(fabric_triangles + hardware_triangles == curtains.get_triangle_count(), "Reported triangle cost matches the actual meshes and instance count")
	var previous_positions: Array[Vector3] = []
	for opening in [0.0, 0.5, 1.0]:
		curtains.set_open_amount(opening, true)
		var hardware_bounds := AABB()
		var submitted := true
		for index in track.multimesh.instance_count:
			var pose: Transform3D = curtains._track_transforms[index]
			var bounds: AABB = pose * track.multimesh.mesh.get_aabb()
			hardware_bounds = bounds if index == 0 else hardware_bounds.merge(bounds)
			if DisplayServer.get_name() != "headless":
				submitted = submitted and pose.is_equal_approx(track.multimesh.get_instance_transform(index))
		if DisplayServer.get_name() != "headless":
			_check(submitted, "The real graphics buffer receives every hardware transform at opening " + str(opening))
		_check(track.custom_aabb.grow(0.00001).encloses(hardware_bounds), "Track culling bounds contain the hardware at opening " + str(opening))
		_check(is_equal_approx(hardware_bounds.end.y + curtains.position.y, ceiling.position.y),
			"The three ceiling mounts meet the source ceiling at opening " + str(opening))
		var carried_positions: Array[Vector3] = []
		var moves_outward := true
		var attached := true
		for carrier: Dictionary in curtains._carriers:
			var glider: Transform3D = curtains._track_transforms[carrier.index]
			var hook: Transform3D = curtains._track_transforms[carrier.index + 1]
			attached = attached and is_equal_approx(glider.origin.x, hook.origin.x) and is_zero_approx(hook.origin.z)
			if not previous_positions.is_empty():
				moves_outward = moves_outward and absf(glider.origin.x) > absf(previous_positions[carried_positions.size()].x)
			carried_positions.append(glider.origin)
		_check(attached, "Gliders and hooks remain attached to the heading plane at opening " + str(opening))
		if not previous_positions.is_empty():
			_check(moves_outward, "Every carrier gathers toward its own fixed end as the curtain opens")
		previous_positions = carried_positions
	curtains.set_open_amount(curtains.DEFAULT_OPENING, true)


func _faces_match_normals(mesh: ArrayMesh) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for index in range(0, indices.size(), 3):
		var a := indices[index]
		var cross_product := (vertices[indices[index + 1]] - vertices[a]).cross(vertices[indices[index + 2]] - vertices[a])
		# Godot front faces are clockwise; their mathematical cross is opposite
		# the assigned surface normal, including after mirroring a panel's x-axis.
		if cross_product.dot(normals[a]) >= 0.0 or normals[a].z > -0.99:
			return false
	return true


func _source_bounds(source: Dictionary, source_name: String) -> AABB:
	for entry: Dictionary in source.model.objects:
		if entry.get("name") == source_name:
			var size := Vector3(float(entry.sx), float(entry.sz), float(entry.sy))
			var center := Vector3(float(entry.x), float(entry.z), float(entry.y))
			return AABB(center - size * 0.5, size)
	return AABB()


func _check(passed: bool, message: String) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL: " + message)
