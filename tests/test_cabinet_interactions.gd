extends SceneTree
## Real split cabinetry, moving physical panels and remembered interaction state.

const World = preload("res://scripts/world/world_builder.gd")
const Fixtures = preload("res://scripts/interaction/home_fixtures.gd")
const IDS := [
	"kitchen-island-drawer-upper", "kitchen-island-drawer-middle", "kitchen-island-drawer-lower",
	"closet-drawer-lower", "closet-drawer-middle", "closet-drawer-upper",
]

var _world: HomeWorld
var _fixtures: HomeFixtures
var _checks := 0
var _failures := 0
var _last_tick_processing := false


func _initialize() -> void:
	create_timer(90.0).timeout.connect(func():
		printerr("Cabinet interaction tests exceeded their deadline")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_world = World.new()
	root.add_child(_world)
	_check(_world.build_world(), "The production house loads its separated cabinetry")
	_fixtures = Fixtures.new()
	root.add_child(_fixtures)
	if not _fixtures.configure(_world):
		_check(false, "All authored cabinetry must bind before testing")
		quit(1)
		return
	await _settle()
	_check(_fixtures.get_default_states().size() == 9, "Bathroom, kitchen and closet resolve one complete nine-state set")
	var defaults := _fixtures.get_default_states()
	defaults[IDS[0]] = true
	_check(not _fixtures.get_default_states()[IDS[0]], "The caller cannot mutate controller defaults through a returned dictionary")
	var states := _fixtures.get_states()
	states[IDS[1]] = true
	_check(not _fixtures.is_active(IDS[1]), "The caller cannot mutate live fixture states through a returned dictionary")
	for id: String in IDS:
		await _test_drawer(id)
	await _test_visibility_and_reversal()
	await _test_neighbor_collision()
	await _test_states_and_clearance()
	_test_definition_validation()
	_fixtures.queue_free()
	_world.queue_free()
	await process_frame
	print("Home cabinet interactions: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_drawer(id: String) -> void:
	_check(_fixtures.has_fixture(id) and _fixtures.get_fixture_type(id) == "slide" and not _fixtures.get_fixture_label(id).is_empty(), "An authored drawer has its own identity and action label: " + id)
	_check(not _fixtures.is_active(id), "Each drawer begins closed: " + id)
	var item: Dictionary = _fixtures._fixtures[id]
	var asset: Node3D = item.asset
	var definition: Dictionary = item.definition
	var offset := Fixtures._vector(definition.offset)
	var direction := offset.normalized()
	var bounds: Dictionary = definition.interaction_bounds
	var face := (Fixtures._vector(bounds.min) + Fixtures._vector(bounds.max)) * 0.5
	var rest := asset.transform
	_check(_belongs(_ray(face + direction * .16, face - direction * .16), asset), "The visible closed drawer front has its real authored collider: " + id)
	var blocker := _obstacle(face + offset * .55, Vector3(.045, .08, .045), 2)
	await _settle()
	var before := _fixtures.get_states()
	_check(not _fixtures.toggle(id) and _fixtures.get_states() == before and asset.transform.is_equal_approx(rest), "A furniture obstacle in the drawer travel rejects the request without a state change: " + id)
	blocker.queue_free()
	await _settle()
	_check(_fixtures.toggle(id), "The real drawer can open after clearing the aisle: " + id)
	_tick(.21)
	var displacement := asset.position - rest.origin
	_check(displacement.dot(direction) > .001 and displacement.length() < offset.length(), "The drawer moves gradually rather than jumping to its target: " + id)
	var moving := _fixtures.get_dynamic_bounds()
	var visual: AABB = asset.global_transform * (item.visual_bounds as AABB)
	_check(moving.size() == 1 and moving[0].encloses(visual), "Reflection invalidation includes the whole moving drawer box: " + id)
	_tick(1.0)
	_check(asset.position.is_equal_approx(rest.origin + offset) and _fixtures.is_active(id), "The drawer stops at its exact authored extension: " + id)
	_check(not _last_tick_processing and _fixtures._animations.is_empty() and _fixtures.get_dynamic_bounds().is_empty(), "A settled open drawer uses no ongoing animation or reflection requests: " + id)
	await _settle()
	var open_face := face + offset
	_check(_belongs(_ray(open_face + direction * .16, open_face - direction * .16), asset), "The front's physical collider follows the opening: " + id)
	# The exposed part is in front of the countertop/upper wardrobe shelf.
	# A downward ray must pass through its empty interior before finding bottom.
	var exposed := open_face - direction * .075
	var visual_bounds: AABB = asset.global_transform * (item.visual_bounds as AABB)
	var hit := _ray(Vector3(exposed.x, visual_bounds.end.y + .012, exposed.z), Vector3(exposed.x, visual_bounds.position.y - .04, exposed.z))
	_check(_belongs(hit, asset) and hit.position.y < face.y - .025, "The opened drawer exposes empty space above a physical bottom: " + id)
	_check(_fixtures.toggle(id), "The same drawer accepts closing from its open state: " + id)
	_tick(1.0)
	_check(asset.transform.is_equal_approx(rest) and not _fixtures.is_active(id), "Closing restores the original cabinet alignment exactly: " + id)
	await _settle()


func _test_visibility_and_reversal() -> void:
	var id: String = IDS[0]
	var asset := _fixtures._fixtures[id].asset as Node3D
	_check(_fixtures.toggle(id), "A kitchen drawer begins its reversible animation")
	_tick(.18)
	var partial := asset.transform
	_check(_fixtures.toggle(id) and asset.transform.is_equal_approx(partial), "Reversing a drawer starts at its current pose without a jump")
	_tick(1.0)
	_check(not _fixtures.is_active(id) and asset.transform.is_equal_approx(_fixtures._fixtures[id].rest), "The reversed drawer settles in its exact original pose")
	_check(_fixtures.toggle(id), "A drawer can be reopened for visibility checks")
	_tick(.2)
	partial = asset.transform
	_world.set_room("bath")
	_fixtures.set_room("bath")
	_tick(1.0)
	_check(asset.transform.is_equal_approx(partial) and not _last_tick_processing and _fixtures.get_dynamic_bounds().is_empty(), "An isolated bathroom pauses hidden kitchen motion and reflected-motion requests")
	_world.set_room("kitchen")
	_fixtures.set_room("kitchen")
	_fixtures.set_app_active(false)
	_tick(1.0)
	_check(asset.transform.is_equal_approx(partial) and not _last_tick_processing, "Backgrounding also freezes a visible cabinet animation")
	_fixtures.set_app_active(true)
	_tick(1.0)
	_check(_fixtures.is_active(id) and asset.position.is_equal_approx((_fixtures._fixtures[id].rest as Transform3D).origin + Vector3(-.34, 0, 0)), "Returning resumes the remembered target and completes its remaining travel")
	_world.set_room("all")
	_fixtures.set_room("all")
	_check(_fixtures.apply_states({}, true), "The cabinetry resets for the next physics scenario")
	await _settle()


func _test_neighbor_collision() -> void:
	# Reposition an actual fixed drawer wrapper in a controlled physics scenario.
	# It remains on layer 1, so furniture/walker-only queries cannot catch it.
	var moving: String = IDS[0]
	var neighbor: String = IDS[5]
	var moving_item: Dictionary = _fixtures._fixtures[moving]
	var neighbor_item: Dictionary = _fixtures._fixtures[neighbor]
	var asset := neighbor_item.asset as Node3D
	var original_rest: Transform3D = neighbor_item.rest
	var original_pose := asset.transform
	var front: Dictionary = moving_item.definition.interaction_bounds
	var face := (Fixtures._vector(front.min) + Fixtures._vector(front.max)) * .5
	var neighbor_bounds: AABB = neighbor_item.visual_bounds
	var place := original_rest
	place.origin += face + Vector3(-.18, 0, 0) - neighbor_bounds.get_center()
	neighbor_item.rest = place
	asset.transform = place
	await _settle()
	var original_states := _fixtures.get_states()
	_check((asset.get_node("FixedCollision") as StaticBody3D).collision_layer == 1, "The neighboring drawer uses the actual fixed-fixture collision layer")
	_check(not _fixtures.toggle(moving) and _fixtures.get_states() == original_states, "A neighboring moving-fixture solid blocks travel even though it is not furniture or the walker")
	_check(not _fixtures.apply_states({moving: true, "primary-basin-faucet": true}, true) and _fixtures.get_states() == original_states, "A restore obstructed by another fixture rejects every requested state atomically")
	neighbor_item.rest = original_rest
	asset.transform = original_pose
	await _settle()
	_check(_fixtures.toggle(moving), "Returning the neighbor to its authored place releases the motion")
	_tick(.08)
	var partial := (moving_item.asset as Node3D).transform
	neighbor_item.rest = place
	asset.transform = place
	await _settle()
	_tick(1.0)
	_check((moving_item.asset as Node3D).transform.is_equal_approx(partial), "A fixture entering an existing movement pauses it before contact during a long frame")
	neighbor_item.rest = original_rest
	asset.transform = original_pose
	await _settle()
	_tick(.2)
	_tick(1.0)
	_check((_fixtures._fixtures[moving].asset as Node3D).position.is_equal_approx(Vector3(-.34, 0, 0)), "Paused motion resumes when the neighboring fixture clears the path")
	_check(_fixtures.apply_states({}, true), "The completed fixture collision scenario restores every original pose")
	await _settle()


func _test_states_and_clearance() -> void:
	var opened: Dictionary = {}
	for id: String in IDS:
		opened[id] = true
	_check(_fixtures.apply_states(opened, true), "All six authored drawers can open together without a false collision across narrow seams")
	var remembered := _fixtures.get_states()
	var all_open := true
	for id: String in IDS:
		all_open = all_open and _fixtures.is_active(id)
	_check(all_open, "The complete state contains all six open cabinetry drawers")
	_check(_fixtures.apply_states(Fixtures.DEFAULT_STATES, true), "A legacy bathroom-only state remains accepted")
	var all_closed := true
	for id: String in IDS:
		all_closed = all_closed and not _fixtures.is_active(id)
	_check(all_closed and _fixtures.get_states() == _fixtures.get_default_states(), "Restoring a legacy layout closes missing cabinetry states consistently")
	_check(_fixtures.apply_states(remembered, true), "The current nine-fixture state can restore its remembered drawer choices")
	var table: HomeObject = _world.get_objects()["living-side-table"]
	var original := table.get_state()
	var proposed := original.duplicate(true)
	proposed.position = [3.42, .055, 11.76]
	proposed.rotation_y = .22
	var before := _fixtures.get_states()
	_check(not _fixtures.can_apply_layout_states(remembered, [proposed]), "Incoming furniture is checked against already-open kitchen drawers even if their states would not change")
	_check(not _fixtures.apply_states(remembered, true, [proposed]) and _fixtures.get_states() == before and table.get_state() == original, "An obstructed import leaves the current cabinetry and furniture untouched")
	_check(_fixtures.can_apply_layout_states(remembered, [original]), "The unchanged furniture layout remains compatible with all six open drawers")
	_check(_fixtures.apply_states({}, true) and not _fixtures.is_physics_processing(), "Omitted states close the cabinetry and leave no idle animation work")
	await _settle()


func _test_definition_validation() -> void:
	var definition: Dictionary = _fixtures._fixtures[IDS[0]].definition.duplicate(true)
	_check(Fixtures._valid_definition(definition), "The authored kitchen motion definition passes bounded schema validation")
	definition.offset = [NAN, 0, 0]
	_check(not Fixtures._valid_definition(definition), "Nonfinite travel cannot reach a runtime transform")
	definition = _fixtures._fixtures[IDS[0]].definition.duplicate(true)
	definition.interaction_bounds.max = definition.interaction_bounds.min.duplicate()
	_check(not Fixtures._valid_definition(definition), "Degenerate click bounds cannot register an unusable fixture")
	definition = _fixtures._fixtures[IDS[0]].definition.duplicate(true)
	definition.default_active = 1
	_check(not Fixtures._valid_definition(definition), "An integer cannot silently become an authored boolean default")
	definition = _fixtures._fixtures[IDS[0]].definition.duplicate(true)
	definition.duration = 0
	_check(not Fixtures._valid_definition(definition), "A zero duration cannot divide the animation clock")
	definition = _fixtures._fixtures[IDS[0]].definition.duplicate(true)
	definition.type = "unsupported"
	_check(not Fixtures._valid_definition(definition), "An unsupported motion type cannot silently produce a static interaction")


func _tick(delta: float) -> void:
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(delta)
	_last_tick_processing = _fixtures.is_physics_processing()
	_fixtures.set_physics_process(false)


func _obstacle(position: Vector3, size: Vector3, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_world.add_child(body)
	body.position = position
	return body


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _belongs(hit: Dictionary, asset: Node3D) -> bool:
	return not hit.is_empty() and asset.is_ancestor_of(hit.collider)


func _settle() -> void:
	await physics_frame
	await physics_frame


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("PASS: " + message)
	else:
		_failures += 1
		printerr("FAIL: " + message)
