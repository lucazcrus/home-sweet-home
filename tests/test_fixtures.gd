extends SceneTree
## Actual authored assets, physics sweeps and bounded fixture behavior.

const World = preload("res://scripts/world/world_builder.gd")
const Fixtures = preload("res://scripts/interaction/home_fixtures.gd")
const DOOR := "primary-shower-door"
const DRAWER := "primary-vanity-drawer"
const WATER := "primary-basin-faucet"

var _world: HomeWorld
var _fixtures: HomeFixtures
var _checks := 0
var _failures := 0
var _blocked := 0


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func():
		printerr("Fixture tests exceeded their deadline")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_world = World.new()
	root.add_child(_world)
	_check(_world.build_world(), "Production world loads the separated authored fixture assets")
	_fixtures = Fixtures.new()
	root.add_child(_fixtures)
	_check(_fixtures.configure(_world), "Bathroom, kitchen and closet fixture definitions bind to the real world")
	_fixtures.blocked.connect(func(_message: String): _blocked += 1)
	await _settle()
	_check(_fixtures.get_states() == _fixtures.get_default_states() and _fixtures.get_states().size() == 9, "Defaults preserve the open shower, stopped faucet and seven closed drawers")
	_check(not _fixtures.is_physics_processing(), "Idle fixtures have no physics-frame animation work")
	_check(_fixtures.get_interaction_targets().size() == 9, "All nine fixtures expose distinct anchored interaction targets")
	_check(_fixtures.get_interaction_targets()[2].anchor != _world.get_node("primary-vanity"), "The faucet uses its own anchor rather than making the entire vanity clickable as a tap")
	_check(not _fixtures.has_fixture("unknown") and not _fixtures.toggle("unknown"), "Unknown fixture identities are rejected")
	_check(_fixtures.get_fixture_label("unknown").is_empty() and _fixtures.get_fixture_type("unknown").is_empty(), "Unknown fixtures do not invent a UI label or action")
	_check(_fixtures.get_fixture_label(DOOR) == "Shower door" and _fixtures.get_fixture_type(DOOR) == "hinge" and _fixtures.get_fixture_type(WATER) == "water", "The generic UI API reports authored labels and action types")
	var before := _fixtures.get_states()
	_check(not _fixtures.apply_states({WATER: true, "unknown": false}) and _fixtures.get_states() == before, "An invalid fixture-state set is rejected atomically")
	_check(not _fixtures.apply_states({DOOR: 1}) and _fixtures.get_states() == before, "Persistence rejects non-boolean states without changing fixtures")
	await _test_shower()
	await _test_drawer()
	await _test_water()
	await _test_candidate_layouts()
	_fixtures.queue_free()
	_world.queue_free()
	await process_frame
	print("Home fixtures: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_shower() -> void:
	var door := _world.get_node(DOOR) as Node3D
	_check(_ray(Vector3(.83, 1.0, 2.75), Vector3(.83, 1.0, 1.95)).is_empty(), "The authored default retains a physically open shower entrance")
	_check(_fixtures.toggle(DOOR), "An unobstructed shower door accepts a close request")
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(.28)
	_fixtures.set_physics_process(false)
	var halfway := door.transform
	_check(not halfway.is_equal_approx(Transform3D.IDENTITY), "The leaf actually rotates during animation")
	_check(_fixtures.get_dynamic_bounds().size() == 1, "Moving glass exposes a bounded reflection-refresh region")
	_check(_fixtures.toggle(DOOR) and door.transform.is_equal_approx(halfway), "Reversing a moving door starts at its current pose without a jump")
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(1.0)
	_fixtures.set_physics_process(false)
	_check(door.transform.is_equal_approx(Transform3D.IDENTITY), "A completed opening returns to the exact authored rest pose")
	_check(_fixtures.apply_states({DOOR: false}, true), "A clear closed state can be restored immediately")
	await _settle()
	var hit := _ray(Vector3(.83, 1.0, 2.75), Vector3(.83, 1.0, 1.95))
	_check(_belongs(hit, DOOR), "The closed leaf's physical collider moves with the visible glass")
	var walker := _walker(Vector3(.83, .98, 2.83))
	await _settle()
	var collision := walker.move_and_collide(Vector3(0, 0, -.60))
	_check(collision != null and door.is_ancestor_of(collision.get_collider()), "An actual CharacterBody capsule cannot walk through the closed shower door")
	walker.queue_free()
	await _settle()
	_check(_fixtures.apply_states({DOOR: true}, true), "The door reopens after the standing capsule is removed")
	await _settle()
	walker = _walker(Vector3(.83, .98, 2.83))
	await _settle()
	collision = walker.move_and_collide(Vector3(0, 0, -.60))
	_check(collision == null, "The same walking capsule clears the reopened shower entrance")
	walker.queue_free()
	await _settle()
	var obstruction := _obstacle(Vector3(.83, 1.0, 2.25), Vector3(.08, 1.0, .08), 2)
	await _settle()
	var original := door.transform
	_check(not _fixtures.toggle(DOOR) and _fixtures.is_active(DOOR) and door.transform.is_equal_approx(original), "A furniture obstacle in the middle of the swing blocks closing without changing state or pose")
	var existing := _fixtures.get_states()
	_check(not _fixtures.apply_states({DOOR: false, WATER: true}, true) and _fixtures.get_states() == existing, "An obstructed immediate restore rejects the whole fixture set before the faucet changes")
	_check(_blocked > 0, "Blocked motion emits a user-facing explanation")
	obstruction.queue_free()
	await _settle()
	_check(_fixtures.toggle(DOOR), "The same motion becomes available when the sweep is clear")
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(.10)
	_fixtures.set_physics_process(false)
	original = door.transform
	obstruction = _obstacle(Vector3(.83, 1.0, 2.25), Vector3(.08, 1.0, .08), 4)
	await _settle()
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(.8)
	_fixtures.set_physics_process(false)
	_check(door.transform.is_equal_approx(original), "A late walker obstruction pauses an in-flight close before contact, including a large frame step")
	obstruction.queue_free()
	await _settle()
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(.2)
	_fixtures._physics_process(1.0)
	_fixtures.set_physics_process(false)
	await _settle()
	_check(_belongs(_ray(Vector3(.83, 1.0, 2.75), Vector3(.83, 1.0, 1.95)), DOOR), "Paused door motion resumes once the obstruction leaves")
	_fixtures.apply_states({DOOR: true}, true)
	await _settle()


func _test_drawer() -> void:
	var drawer := _world.get_node(DRAWER) as Node3D
	var obstruction := _obstacle(Vector3(1.7, .42, 2.74), Vector3(.10, .10, .08), 2)
	await _settle()
	_check(not _fixtures.toggle(DRAWER) and not _fixtures.is_active(DRAWER), "The drawer cannot sweep its front through movable furniture")
	obstruction.queue_free()
	await _settle()
	_check(_fixtures.toggle(DRAWER), "The drawer opens after its front clearance is available")
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(.2)
	_fixtures.set_physics_process(false)
	var partial := drawer.transform
	_check(partial.origin.z < 0.0 and partial.origin.z > -.30, "The drawer translates continuously toward the room")
	_fixtures.set_app_active(false)
	_fixtures._physics_process(1.0)
	_check(drawer.transform.is_equal_approx(partial) and not _fixtures.is_physics_processing(), "Backgrounding freezes fixture animation")
	_fixtures.set_app_active(true)
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(1.0)
	_fixtures.set_physics_process(false)
	_check(is_equal_approx(drawer.position.z, -.30), "The open drawer stops at its authored 30 cm extension")
	await _settle()
	var bottom := _ray(Vector3(1.7, .60, 2.836), Vector3(1.7, .20, 2.836))
	_check(_belongs(bottom, DRAWER) and bottom.position.y >= .25 and bottom.position.y <= .26, "The opened drawer has a real hollow box and a physical bottom")
	_check(_fixtures.apply_states({DRAWER: false}, true) and drawer.transform.is_equal_approx(Transform3D.IDENTITY), "Restoring a closed drawer keeps its original cabinet alignment")
	await _settle()


func _test_water() -> void:
	_check(not _fixtures._water.visible, "An off faucet adds no visible stream")
	_check(_fixtures.toggle(WATER), "The faucet accepts a local power state")
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(.25)
	_fixtures.set_physics_process(false)
	_check(_fixtures._water.visible and _fixtures._water_level == 1.0, "The stream fades into its bounded full flow")
	var stream: MeshInstance3D = _fixtures._stream
	var bounds: AABB = stream.transform * stream.mesh.get_aabb()
	_check(bounds.position.y >= .801 and bounds.end.y <= 1.084 and bounds.position.x > 1.68 and bounds.end.x < 1.72 and bounds.position.z > 3.15 and bounds.end.z < 3.19, "All stream geometry stays between the mixer nozzle and the existing basin")
	_check(_fixtures._ripples.size() == 2 and _fixtures.get_dynamic_bounds().size() == 1, "Water uses two bounded ripples and one reflection-update region")
	var triangles := stream.mesh.get_faces().size() / 3
	for ripple: MeshInstance3D in _fixtures._ripples:
		triangles += ripple.mesh.get_faces().size() / 3
	_check(triangles <= 512, "The entire water effect stays within 512 actual mesh triangles and three surfaces")
	var phase: float = _fixtures._water_phase
	_fixtures._physics_process(.2)
	_fixtures.set_physics_process(false)
	_check(_fixtures._water_phase > phase, "Local stream and ripple motion advances while visible")
	_fixtures.set_app_active(false)
	phase = _fixtures._water_phase
	_fixtures._physics_process(1.0)
	_check(_fixtures._water_phase == phase and _fixtures.get_dynamic_bounds().is_empty(), "Water animation and reflected-motion requests stop in the background")
	_fixtures.set_app_active(true)
	_world.set_room("kitchen")
	_fixtures.set_room("kitchen")
	_fixtures._physics_process(1.0)
	_check(not _fixtures._water.visible and not _fixtures.is_physics_processing() and _fixtures._water_phase == phase, "Selecting another room hides and pauses faucet visuals")
	_world.set_room("bath")
	_fixtures.set_room("bath")
	_fixtures.set_physics_process(false)
	_check(_fixtures._water.visible and _fixtures.is_active(WATER), "Returning to the bathroom resumes its remembered faucet state")
	_check(_fixtures.toggle(WATER), "The faucet can be switched off")
	_fixtures.set_physics_process(false)
	_fixtures._physics_process(.25)
	_check(not _fixtures._water.visible and not _fixtures.is_physics_processing(), "Switching off removes water visuals and all idle animation work")
	_check(_fixtures.get_dynamic_bounds().is_empty(), "Idle fixtures do not request continuous reflection updates")
	_check(_fixtures.apply_states({DOOR: false, DRAWER: true, WATER: true}, true), "Explicit full fixture states restore together when clear")
	_check(_fixtures.apply_states({}, true) and _fixtures.get_states() == _fixtures.get_default_states() and not _fixtures._water.visible, "Omitted legacy fixture state restores defaults rather than retaining a previously open drawer or running tap")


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


func _test_candidate_layouts() -> void:
	var table: HomeObject = _world.get_objects()["living-side-table"]
	var original := table.get_state()
	var original_transform := table.transform
	var original_fixtures := _fixtures.get_states()
	var incoming := original.duplicate(true)
	incoming.position = [.83, .055, 2.25]
	incoming.rotation_y = PI / 6.0
	_check(_fixtures.can_apply_layout_states(Fixtures.DEFAULT_STATES, []), "A candidate layout with unchanged furniture accepts the default fixture poses")
	_check(not _fixtures.can_apply_layout_states({DOOR: false}, [incoming]), "Incoming furniture in the middle of a shower sweep is rejected before it enters the world")
	_check(not _fixtures.apply_states({DOOR: false, WATER: true}, true, [incoming]), "Applying a candidate layout uses the same future-furniture clearance check")
	_check(table.transform.is_equal_approx(original_transform) and table.get_state() == original and _fixtures.get_states() == original_fixtures, "Rejected incoming furniture leaves object pose, tint and every fixture state unchanged")
	_check(not _fixtures.can_apply_layout_states({}, [incoming, incoming]), "Duplicate candidate furniture IDs are rejected without replacing a previous proposal")
	var invalid := original.duplicate(true)
	invalid.rotation_y = NAN
	_check(not _fixtures.can_apply_layout_states({}, [invalid]), "Nonfinite candidate rotations cannot reach the clearance calculation")
	# The existing obstruction must be excluded when the proposed layout moves
	# it away. Only the future table shape should influence this import.
	table.apply_state(incoming)
	await _settle()
	var displaced_state := table.get_state()
	_check(not _fixtures.apply_states({DOOR: false}, true), "The real current table obstructs the ordinary restore path")
	_check(_fixtures.can_apply_layout_states({DOOR: false}, [original]), "A candidate layout that removes the current blocker is accepted")
	_check(table.get_state() == displaced_state, "Read-only candidate clearance does not temporarily move the current furniture")
	_check(_fixtures.apply_states({DOOR: false}, true, [original]) and not _fixtures.is_active(DOOR), "The validated candidate import can apply fixture state while excluding the old furniture body")
	_check(table.get_state() == displaced_state, "Fixture-state application leaves furniture ownership to the layout transaction")
	table.apply_state(original)
	await _settle()
	_fixtures.apply_states({DRAWER: true}, true)
	var unchanged := _fixtures.get_states()
	var at_open_drawer := original.duplicate(true)
	at_open_drawer.position = [1.7, .055, 2.64]
	at_open_drawer.rotation_y = -.43
	_check(not _fixtures.can_apply_layout_states(unchanged, [at_open_drawer]), "An unchanged open drawer still rejects incoming furniture at its target pose")
	_check(not _fixtures.apply_states({DRAWER: true, WATER: true}, true, [at_open_drawer]) and _fixtures.get_states() == unchanged and table.get_state() == original, "Target-pose rejection is atomic even when the rigid fixture would not animate")
	_fixtures.apply_states({}, true)
	await _settle()
	# Independently compare the box SAT with actual Godot shape queries. The
	# candidate implementation itself never performs these temporary test moves.
	table.rotation.y = .73
	await _settle()
	var exclusions: Array[RID] = []
	for object: HomeObject in _world.get_objects().values():
		if object != table:
			exclusions.append(object.get_rid())
	var probe := BoxShape3D.new()
	probe.size = Vector3(.12, .40, .10)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = probe
	query.exclude = exclusions
	query.collision_mask = 2
	var agrees := true
	var intersecting := 0
	var clear := 0
	var offsets: Array[Vector2] = [Vector2.ZERO, Vector2(.07, .02), Vector2(.16, .04), Vector2(.24, .12), Vector2(.32, .18), Vector2(.45, .40), Vector2(-.07, -.05), Vector2(-.18, .11), Vector2(-.36, .22)]
	for index in offsets.size():
		var offset := offsets[index]
		query.transform = Transform3D(Basis(Vector3.UP, -.4 + index * .13), table.global_position + Vector3(offset.x, .30, offset.y))
		var actual := not _world.get_world_3d().direct_space_state.intersect_shape(query).is_empty()
		var calculated := false
		for part: CollisionShape3D in table.collision_shapes:
			calculated = calculated or Fixtures._boxes_overlap(query.transform, probe.size, part.global_transform, (part.shape as BoxShape3D).size)
		agrees = agrees and actual == calculated
		intersecting += int(actual)
		clear += int(not actual)
	_check(agrees and intersecting > 0 and clear > 0, "Candidate oriented-box overlap agrees with real Godot queries for rotated, intersecting and clear component poses")
	table.apply_state(original)
	await _settle()


func _walker(position: Vector3) -> CharacterBody3D:
	var walker := CharacterBody3D.new()
	walker.collision_layer = 4
	walker.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .21
	capsule.height = 1.60
	shape.shape = capsule
	walker.add_child(shape)
	_world.add_child(walker)
	walker.position = position
	return walker


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	return _world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func _belongs(hit: Dictionary, id: String) -> bool:
	return not hit.is_empty() and _world.get_node(id).is_ancestor_of(hit.collider)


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
