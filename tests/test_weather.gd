extends SceneTree
## Real authored house, exterior bounds, instancing budgets and phase lifecycle.
## Headless verifies resources/state, not GPU pixels or native Mac frame rates.

const WorldScript = preload("res://scripts/world/world_builder.gd")
const WeatherScript = preload("res://scripts/world/home_weather.gd")
var _checks := 0
var _failures := 0
var _world: HomeWorld
var _weather: Node3D


func _initialize() -> void:
	create_timer(40.0).timeout.connect(func():
		printerr("Weather validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_world = WorldScript.new()
	root.add_child(_world)
	_check(_world.build_world(), "The authored house builds before weather is attached")
	_weather = WeatherScript.new()
	root.add_child(_weather)
	_check(_weather.configure(_world), "All three rain regions fit their real source rooms")
	_check(_weather.get_state().visible_drops == 0 and not _weather.is_processing(), "Clear starts with no rendered drops or animation process")
	_check(_weather.get_dynamic_bounds().is_empty(), "Clear adds no moving region to mirror scheduling")
	_test_resources()
	_test_authored_bounds()
	_test_quality_and_contexts()
	_test_lifecycle()
	_check(_weather.configure(_world) and _weather.get_child_count() == 3, "Reconfiguration replaces the same three batches instead of duplicating rain")
	_weather.free()
	_world.free()
	print("Home weather: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_resources() -> void:
	_check(_weather.get_child_count() == 3, "Weather owns three nodes rather than a node per drop")
	var shared: Mesh
	var total := 0
	for region: Dictionary in _weather._regions:
		var instance: MultiMeshInstance3D = region.node
		var batch: MultiMesh = region.batch
		if shared == null:
			shared = batch.mesh
		_check(batch.mesh == shared and batch.mesh.get_surface_count() == 1 and batch.mesh.get_faces().size() / 3 == 4,
			"One four-triangle streak mesh is shared by the whole region: " + str(region.id))
		_check(instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and instance.gi_mode == GeometryInstance3D.GI_MODE_DISABLED,
			"Rain adds no shadow-map or GI geometry: " + str(region.id))
		_check(batch.transform_format == MultiMesh.TRANSFORM_3D and batch.use_custom_data,
			"The renderer receives stable transforms and packed phase seeds: " + str(region.id))
		var safe := true
		var occupied_quadrants := {}
		# Dummy rendering has no MultiMesh GPU readback. Inspect the exact
		# deterministic buffer builder used by configure, without pretending
		# those headless getters contain rendered instance transforms.
		var seeds: PackedFloat32Array = WeatherScript._make_seed_buffer(batch.instance_count, batch.custom_aabb.size)
		_check(seeds.size() == batch.instance_count * 16, "One bounded transform/custom-data buffer is built for upload: " + str(region.id))
		for index in batch.instance_count:
			var offset := index * 16
			var origin := Vector3(seeds[offset + 3], seeds[offset + 7], seeds[offset + 11])
			var data := Color(seeds[offset + 12], seeds[offset + 13], seeds[offset + 14], seeds[offset + 15])
			var padded := batch.custom_aabb.grow(-0.05)
			safe = safe and origin.is_finite() and padded.has_point(origin)
			safe = safe and seeds[offset] == 1.0 and seeds[offset + 5] == 1.0 and seeds[offset + 10] == 1.0
			safe = safe and data.r >= 0 and data.r <= 1 and data.g >= 0 and data.g < 1 and data.b >= 0 and data.b <= 1 and data.a >= 0 and data.a <= 1
			if index < int(region.counts[2]):
				occupied_quadrants[Vector2i(1 if origin.x >= 0 else -1, 1 if origin.z >= 0 else -1)] = true
		_check(safe, "Every seed stays within a conservative drift/streak envelope and uses finite attributes: " + str(region.id))
		_check(occupied_quadrants.size() == 4, "Quiet still distributes rain across every quadrant: " + str(region.id))
		total += batch.instance_count
	_check(total == 600, "The resident allocation is bounded at 600 instances")
	_check(_weather.find_children("*", "Light3D", true, false).is_empty() and _weather.find_children("*", "CollisionObject3D", true, false).is_empty()
		and _weather.find_children("*", "GPUParticles3D", true, false).is_empty() and _weather.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(),
		"Rain creates no lights, physics bodies, particle simulations or audio nodes")
	var source := FileAccess.get_file_as_string("res://scripts/world/rainfall.gdshader")
	var comments := RegEx.new()
	comments.compile("(?m)//.*$")
	source = comments.sub(source, "", true)
	var time_token := RegEx.new()
	time_token.compile("\\bTIME\\b")
	_check(time_token.search(source) == null and source.contains("phase_seconds"), "Shader motion is driven only by the controller-owned phase, so pause can freeze it")
	_check(not source.contains("EMISSION") and not source.contains("depth_test_disabled"), "Rain keeps scene depth occlusion and does not turn into a light-emitting overlay")


func _test_authored_bounds() -> void:
	var roof_overlap := false
	var interior_overlap := false
	var garage_overlap := false
	for region: Dictionary in _weather._regions:
		var bounds: AABB = (region.node as Node3D).global_transform * (region.batch as MultiMesh).custom_aabb
		var footprint := Rect2(Vector2(bounds.position.x, bounds.position.z), Vector2(bounds.size.x, bounds.size.z))
		for room: Dictionary in _world.get_rooms():
			var source: Dictionary = room.bounds
			var room_rect := Rect2(Vector2(source.x1, source.z1), Vector2(float(source.x2) - float(source.x1), float(source.z2) - float(source.z1)))
			if bool(room.get("interior", false)):
				interior_overlap = interior_overlap or footprint.intersects(room_rect)
			if str(room.id) == "garage":
				garage_overlap = garage_overlap or footprint.intersects(room_rect)
		for item: Dictionary in _world._architecture:
			if str(item.category) != "roof":
				continue
			var center: Vector3 = item.center
			var size: Vector3 = item.size
			roof_overlap = roof_overlap or footprint.intersects(Rect2(Vector2(center.x-size.x*.5, center.z-size.z*.5), Vector2(size.x, size.z)))
		for asset: Dictionary in _world._static_assets:
			if str(asset.category) != "roof":
				continue
			for mesh: MeshInstance3D in (asset.node as Node3D).find_children("*", "MeshInstance3D", true, false):
				var vertices := mesh.mesh.get_faces()
				for index in range(0, vertices.size(), 3):
					var a := mesh.global_transform * vertices[index]
					var b := mesh.global_transform * vertices[index+1]
					var c := mesh.global_transform * vertices[index+2]
					if absf((b-a).cross(c-a).y) < 0.000001:
						continue
					var triangle := PackedVector2Array([Vector2(a.x,a.z), Vector2(b.x,b.z), Vector2(c.x,c.z)])
					roof_overlap = roof_overlap or not Geometry2D.intersect_polygons(triangle, _rectangle(footprint)).is_empty()
	_check(not interior_overlap, "No rain footprint overlaps any authored interior room")
	_check(not garage_overlap, "The covered garage remains outside every rain footprint")
	_check(not roof_overlap, "Rain avoids actual architectural roofs and projected imported roof triangles, including the courtyard fascias")
	_world.set_roof_visible(false)
	_world.set_walls_mode("hidden")
	_weather.set_weather("rain", true)
	_weather.set_room("all")
	var without_roof: Array[AABB] = _weather.get_dynamic_bounds()
	_world.set_roof_visible(true)
	_world.set_walls_mode("full")
	_check(_weather.get_dynamic_bounds() == without_roof, "A roof cutaway never expands rain into covered rooms")


func _test_quality_and_contexts() -> void:
	var mesh_ids: Array[RID] = []
	for region: Dictionary in _weather._regions:
		mesh_ids.append((region.batch as MultiMesh).get_rid())
	_weather._process(0.03)
	var phase: float = _weather.get_state().phase
	for profile: String in {"detailed": 600, "balanced": 400, "quiet": 160}:
		_weather.set_quality(profile)
		var limit: int = {"detailed": 600, "balanced": 400, "quiet": 160}[profile]
		_check(_weather.get_state().visible_drops == limit and _weather.get_state().batches == 3, "The actual visible-instance budget is enforced: " + profile)
		_check(is_equal_approx(_weather.get_state().phase, phase), "Changing quality does not restart or jump rain phase: " + profile)
	var retained := true
	for index in _weather._regions.size():
		retained = retained and (_weather._regions[index].batch as MultiMesh).get_rid() == mesh_ids[index]
	_check(retained, "Quality changes reuse existing MultiMesh buffers")
	_check(not _weather.set_quality("ultra") and _weather.get_state().quality == "quiet", "Unknown graphics profiles cannot request unbounded rain")
	_weather.set_quality("detailed")
	var contexts := {"all": ["courtyard", "winter", "front"], "living": ["front"], "kitchen": ["courtyard"], "master": ["courtyard"], "bath": ["courtyard"],
		"office": ["winter"], "guest": ["winter"], "corridor": ["winter"], "winter": ["winter"], "pool": ["courtyard"], "garage": ["front"], "facade": ["front"], "officeBath": [], "guestBath": []}
	for room: String in contexts:
		_world.set_room(room)
		_weather.set_room(room)
		var found: Array[String] = []
		for region: Dictionary in _weather._regions:
			if (region.node as Node3D).is_visible_in_tree():
				found.append(str(region.id))
		found.sort()
		var expected: Array = contexts[room].duplicate()
		expected.sort()
		_check(found == expected, "Only rain in the real exterior/window context remains visible: " + room)
		_check(_weather.is_processing() == not expected.is_empty() and _weather.get_dynamic_bounds().size() == expected.size(),
			"Hidden contexts stop animation and stop requesting mirror refreshes: " + room)
	_world.set_room("all")
	_weather.set_room("all")


func _test_lifecycle() -> void:
	_weather._process(0.02)
	var before: Dictionary = _weather.get_state()
	_weather.set_app_active(false)
	_weather._process(5.0)
	_check(not _weather.is_processing() and is_equal_approx(_weather.get_state().phase, before.phase), "Backgrounding freezes phase and stops node processing")
	_check(_weather.get_dynamic_bounds().is_empty(), "Frozen background rain does not keep mirror captures running")
	_weather.set_app_active(true)
	_check(is_equal_approx(_weather.get_state().phase, before.phase), "Returning to the app never catches up elapsed background time")
	_weather._process(0.02)
	_check(_weather.get_state().phase > float(before.phase), "Visible rain resumes from the paused phase")
	before = _weather.get_state()
	_check(not _weather.set_weather("storm") and _weather.get_state().weather == before.weather, "Unknown weather modes leave the current bounded state intact")
	for mode in ["clear", "overcast"]:
		_weather.set_weather(mode)
		var phase: float = _weather.get_state().phase
		_weather._process(0.1)
		_check(_weather.get_state().visible_drops == 0 and _weather.get_dynamic_bounds().is_empty() and not _weather.is_processing()
			and is_equal_approx(_weather.get_state().phase, phase), "Turning rain off removes all draws and phase work: " + mode)
	_weather.set_weather("rain")
	_check(is_zero_approx(_weather.get_state().strength), "Rain can fade in without restarting the phase")
	for step in 6:
		_weather._process(0.1)
	_check(is_equal_approx(_weather.get_state().strength, 1.0), "The short entry fade reaches full configured rain strength")
	_weather._phase = 255.99
	_weather._process(0.02)
	_check(absf(float(_weather.get_state().phase) - 0.01) < 0.00001, "The controlled phase wraps at the common 256-second period")
	for index in _weather._regions.size():
		var region: Dictionary = _weather._regions[index]
		_check(is_equal_approx(float((region.material as ShaderMaterial).get_shader_parameter("phase_seconds")), float(_weather.get_state().phase)),
			"Only the shared shader phase changes while drops fall: " + str(region.id))
	_check(_weather.get_state().visible_drops == 600 and _weather.get_child_count() == 3, "Repeated animation steps do not accumulate drop instances or nodes")
	before = _weather.get_state()
	_weather._process(NAN)
	_weather._process(INF)
	_weather._process(-1.0)
	_check(_weather.get_state() == before, "Invalid frame deltas cannot poison the shader phase")


func _rectangle(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])


func _check(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + description)
