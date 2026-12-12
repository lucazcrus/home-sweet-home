extends SceneTree
## Real imported geometry, individual power, sparse persistence and transitions.

const Lighting = preload("res://scripts/world/home_lighting.gd")
const World = preload("res://scripts/world/world_builder.gd")

var _checks := 0
var _failures := 0
var _world: Node3D
var _lighting: Node3D


func _initialize() -> void:
	create_timer(40.0).timeout.connect(func():
		printerr("Light fixture validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_world = World.new()
	root.add_child(_world)
	_check(_world.build_world(), "The real authored house builds")
	_lighting = Lighting.new()
	root.add_child(_lighting)
	_lighting.bind_world(_world)
	await process_frame
	_test_geometry()
	_test_power()
	_test_visibility_and_movement()
	_test_reflection_policy()
	await _test_transitions()
	_world.queue_free()
	_lighting.queue_free()
	await process_frame
	print("Home light fixtures: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_geometry() -> void:
	var ids: Array = _lighting.get_light_ids()
	_check(ids.size() == 62, "Exactly 62 fixtures bind to current geometry, including the primary mirror and closet strip (actual: %d)" % ids.size())
	for id in ["living-pendant", "living-lamp", "suite-lamp-a", "suite-lamp-b", "office-shelf-1", "kitchen-hood-1", "kitchen-return", "winter-floor-spot", "winter-wall-spot", "garage-wall-1", "pool-spot-1"]:
		_check(_lighting.has_light(id), "The existing fixture is bound: " + id)
	for id in ["ceiling-8.5-2.8", "ceiling-8.1-17"]:
		_check(not _lighting.has_light(id), "Missing source geometry creates no invisible interaction: " + id)
	var all_owned := true
	var all_bounds_valid := true
	var all_lenses_in_bounds := true
	var shadow_count := 0
	for target: Dictionary in _lighting.get_light_targets():
		var anchor: Node3D = target.anchor
		all_owned = all_owned and (anchor == _world.get_objects().get(target.id) or anchor.get_parent() is MeshInstance3D)
		var bounds: AABB = target.bounds
		all_bounds_valid = all_bounds_valid and bounds.size.x > 0 and bounds.size.y > 0 and bounds.size.z > 0
		var lens := anchor.get_node_or_null("IndependentLens") as MeshInstance3D
		if lens != null:
			var lens_bounds: AABB = lens.transform * lens.get_aabb()
			all_lenses_in_bounds = all_lenses_in_bounds and bounds.encloses(lens_bounds)
	for light: OmniLight3D in _lighting.warm_lights:
		shadow_count += 1 if light.shadow_enabled else 0
	_check(all_owned, "Each target belongs to its real movable object or visible source mesh")
	_check(all_bounds_valid, "Every actual fixture has finite, nonempty authored bounds")
	_check(all_lenses_in_bounds, "Visible lenses, including lamps above mirrors, remain inside their clickable bounds")
	_check(shadow_count == 1, "Only the dining pendant adds an individual shadow map")
	_check(_lighting.warm_lights.size() == ids.size(), "One bounded real source is attached per actual fixture")
	_check(_lighting._factory._geometry.is_empty() and _lighting._factory._assets.is_empty(), "Binding releases its temporary imported vertex and scene caches")
	_lighting.bind_world(_world)
	_lighting.attach_table_lamp(_world.get_objects()["living-lamp"])
	_check(_lighting.warm_lights.size() == ids.size(), "Repeated binding and the legacy attach API never duplicate bulbs")
	var neutral := true
	for mesh: MeshInstance3D in _world.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh == null:
			continue
		var owner: Node = mesh
		while owner != null and owner != _world and owner.scene_file_path.is_empty():
			owner = owner.get_parent()
		if owner == null or owner == _world or not owner.scene_file_path.contains("legacy/fixed-ceilings"):
			continue
		for index in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(index) as StandardMaterial3D
			if material != null and material.resource_name == "light":
				neutral = neutral and not material.emission_enabled
	_check(neutral, "Permanent imported batched glow cannot defeat an individual Off state")


func _test_power() -> void:
	_lighting.set_preset("day", true)
	_check(_matches_day_defaults(), "Day keeps only authored windowless-room task lights softly on; ordinary household lamps remain off")
	_check(_lighting.get_light_overrides().is_empty(), "Ambient presets never populate explicit overrides")
	_check(_lighting.set_light_power("living-lamp", true, true), "A real lamp accepts an explicit On")
	var lamp: Dictionary = _lighting._fixtures["living-lamp"]
	var bedside: Dictionary = _lighting._fixtures["suite-lamp-a"]
	_check(lamp.light.light_energy > 0 and lamp.light.visible, "Manual On in Day supplies a real visible light source")
	_check(bedside.light.light_energy == 0, "Another household lamp stays off")
	_check(not lamp.materials.is_empty() and lamp.materials[0].emission_energy_multiplier > 0, "The real lampshade shows its own warm emission")
	_check(bedside.materials[0].emission_energy_multiplier == 0, "Shared-looking bedroom shades remain independent")
	_lighting.set_light_power("living-pendant", false, true)
	_lighting.set_preset("night", true)
	var pendant: Dictionary = _lighting._fixtures["living-pendant"]
	_check(pendant.light.light_energy == 0 and not pendant.light.visible, "An explicit Off truly disables that fixture in Night")
	_check(pendant.materials[0].emission_energy_multiplier == 0, "Its own light-emitting lens is also off")
	_check(lamp.light.light_energy > 0 and bedside.light.light_energy > 0, "Other lamps retain their manual or preset power")
	_check(_lighting.is_light_on("living-lamp") and not _lighting.is_light_on("living-pendant"), "Reported power reflects explicit intent")
	_check(_lighting.get_light_overrides() == {"living-lamp": true, "living-pendant": false}, "Only explicitly clicked identities are persisted")
	var copy: Dictionary = _lighting.get_light_overrides()
	copy["living-lamp"] = false
	_check(_lighting.is_light_on("living-lamp"), "A saved-state copy cannot mutate active light power")
	var before: Dictionary = _lighting.get_light_overrides()
	_check(not _lighting.apply_light_overrides({"living-lamp": false, "unknown-lamp": true}, true), "Unknown IDs reject the complete payload")
	_check(_lighting.get_light_overrides() == before and _lighting.is_light_on("living-lamp"), "An invalid payload leaves all prior power unchanged")
	_check(not _lighting.apply_light_overrides({"living-lamp": 1}, true), "Numeric truthy values are rejected instead of coerced")
	_check(_lighting.apply_light_overrides({"suite-lamp-b": true}, true), "Valid state replaces rather than merges old overrides")
	_check(_lighting.get_light_overrides() == {"suite-lamp-b": true} and _lighting.is_light_on("living-pendant"), "Removed overrides return to the current ambient preset")
	_lighting.set_preset("day", true)
	_check(_lighting.is_light_on("suite-lamp-b") and not _lighting.is_light_on("suite-lamp-a"), "Explicit bedside power survives mood changes independently")
	_lighting.apply_light_overrides({}, true)
	_check(_matches_day_defaults(), "An old or reset layout with empty overrides restores Day defaults")
	_check(not _lighting.set_light_power("missing", true, true) and not _lighting.is_light_on("missing"), "Unknown IDs cannot create phantom lights")


func _test_visibility_and_movement() -> void:
	_lighting.set_light_power("living-lamp", true, true)
	var object: Node3D = _world.get_objects()["living-lamp"]
	var light: OmniLight3D = _lighting._fixtures["living-lamp"].light
	var original: Transform3D = object.transform
	var before := light.global_position
	object.position += Vector3(0.4, 0.05, -0.3)
	object.rotation.y += 0.7
	_check(light.global_position.is_equal_approx(before + Vector3(0.4, 0.05, -0.3)), "The real bulb follows a dragged and rotated table lamp")
	object.visible = false
	_check(not light.is_visible_in_tree(), "A hidden movable fixture never leaves a floating light")
	object.transform = original
	object.visible = true
	_world.set_room("living")
	_lighting.set_presentation("living", "low", false)
	_check(_lighting._fixtures["living-pendant"].anchor.is_visible_in_tree(), "The actual suspended pendant is present in the living cutaway")
	_check(not _lighting._fixtures["office-shelf-1"].anchor.is_visible_in_tree(), "Another room's shelving never leaves a clickable target behind")
	_check(not _lighting._fixtures["living-square-spot-1"].anchor.is_visible_in_tree(), "Hidden ceiling geometry also hides its interaction anchor")
	_world.set_roof_visible(true)
	_lighting.set_presentation("living", "low", true)
	_check(_lighting._fixtures["living-square-spot-1"].anchor.is_visible_in_tree(), "Showing the actual ceiling restores its existing fixtures")
	_check(not _lighting._fixtures["office-square-spot-1"].anchor.is_visible_in_tree(), "A shared ceiling batch does not expose another room's targets")
	_world.set_room("all")
	_lighting.set_presentation("all", "low", true)


func _test_transitions() -> void:
	_lighting.apply_light_overrides({}, true)
	_lighting.set_preset("day", true)
	_lighting.set_preset("night")
	await create_timer(0.20).timeout
	_lighting.set_light_power("living-lamp", false)
	_lighting.set_light_power("suite-lamp-a", true)
	await create_timer(0.85).timeout
	_check(_lighting._fixtures["living-lamp"].light.light_energy == 0, "A manual Off during a mood transition is never overwritten by its tween")
	_check(is_equal_approx(_lighting._fixtures["suite-lamp-a"].light.light_energy, 0.28), "A manual On finishes at this lamp's own bounded intensity")
	_check(_lighting._fixture_tweens.is_empty(), "Fixture animation stops completely after the short power fade")
	_lighting.set_light_power("living-lamp", true)
	_lighting.set_light_power("living-lamp", false)
	_lighting.set_light_power("living-lamp", true)
	await create_timer(0.25).timeout
	_check(_lighting._fixtures["living-lamp"].light.light_energy > 0 and _lighting._fixture_tweens.is_empty(), "Rapid repeated clicks settle at the latest state with no lingering tween")
	_lighting.apply_light_overrides({}, false)
	_lighting.set_preset("day", true)
	await create_timer(0.25).timeout
	_check(_matches_day_defaults(), "A new preset cancels an obsolete default-state fade")
	_check(_lighting.reflection.update_mode == ReflectionProbe.UPDATE_ONCE, "Reflections retain event-driven caching rather than perpetual rendering")
	_check(not _lighting.reflection.visible and _lighting._reflection_timer.is_stopped(), "Power and preset fades never reactivate disabled local reflections")


func _test_reflection_policy() -> void:
	_check(not _lighting._local_reflections_enabled and not _lighting.reflection.visible, "The conservative default keeps the local probe hidden")
	_lighting.set_room("office")
	_lighting.set_room("living")
	_lighting.set_room("all")
	_lighting.set_preset("night", true)
	_lighting.request_reflection_refresh()
	_check(not _lighting.reflection.visible and _lighting._reflection_timer.is_stopped(), "Room and lighting changes cannot restart a disabled reflection capture")
	_check(_lighting.environment.reflected_light_source == Environment.REFLECTION_SOURCE_SKY, "Sky reflections remain available with local capture disabled")
	var key: String = Lighting.LOCAL_REFLECTIONS_SETTING
	var prior: Variant = ProjectSettings.get_setting(key, false)
	ProjectSettings.set_setting(key, true)
	var opted_in := Lighting.new()
	root.add_child(opted_in)
	_check(opted_in._local_reflections_enabled and opted_in.reflection.visible, "An explicit startup opt-in retains the local reflection probe")
	opted_in.set_room("office")
	_check(not opted_in.reflection.visible and opted_in._reflection_timer.is_stopped(), "An enabled probe still stops when leaving the living room")
	opted_in.set_room("living")
	_check(opted_in.reflection.visible and not opted_in._reflection_timer.is_stopped(), "Returning with opt-in schedules one cached refresh")
	opted_in.queue_free()
	ProjectSettings.set_setting(key, prior)


func _matches_day_defaults() -> bool:
	for fixture: Dictionary in _lighting._fixtures.values():
		var expected := float(fixture.on_energy) * float(fixture.get("automatic_min_level", 0.0))
		if not is_equal_approx(float(fixture.light.light_energy), expected):
			return false
	return true


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS " + message)
	else:
		_failures += 1
		printerr("FAIL " + message)
