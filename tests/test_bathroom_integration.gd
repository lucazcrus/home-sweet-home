extends SceneTree
## Real world circulation, persistence and planar projection/scheduling. Image
## appearance is reviewed separately in captures; this is not a GPU benchmark.

var _checks := 0
var _failures := 0
var _app: Node3D


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func():
		printerr("FAIL: bathroom integration timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	_app = load("res://scenes/main.tscn").instantiate()
	root.add_child(_app)
	await process_frame
	await physics_frame
	await physics_frame
	_check(_app._world_ready, "The complete application builds with all detailed bathrooms and closet")
	_app.camera_rig.set_process(false)
	_app.camera_rig.set_physics_process(false)
	_test_circulation()
	await _test_mirrors()
	_test_light_persistence()
	await _test_edit_refreshes()
	_app.queue_free()
	await process_frame
	print("Bathroom integration: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_circulation() -> void:
	var world: HomeWorld = _app.world
	var space := world.get_world_3d().direct_space_state
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.21
	capsule.height = 1.60
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = capsule
	query.collision_mask = 3
	query.margin = 0.005
	for index in range(15):
		var x := lerpf(2.85, 1.47, float(index) / 14.0)
		query.transform = Transform3D(Basis.IDENTITY, Vector3(x, 0.875, 2.60))
		_check(space.intersect_shape(query, 4).is_empty(), "The production walking capsule crosses the new bath entry at X %.3f" % x)
	var opening := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(2.6, 1.5, 2.6), Vector3(2.0, 1.5, 2.6), 1))
	_check(opening.is_empty(), "No obsolete full partition collider seals the new passage")
	var lintel := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(2.6, 2.35, 2.6), Vector3(2.0, 2.35, 2.6), 1))
	_check(not lintel.is_empty(), "The full wall envelope retains its real lintel above the passage")
	for z in [1.9, 3.3]:
		var jamb := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(2.6, 1.5, z), Vector3(2.0, 1.5, z), 1))
		_check(not jamb.is_empty(), "Wall outside the new passage remains solid at Z %.2f" % z)
	for index in range(12):
		var x := lerpf(0.62, 3.0, float(index) / 11.0)
		query.transform = Transform3D(Basis.IDENTITY, Vector3(x, 0.875, 1.19))
		_check(space.intersect_shape(query, 4).is_empty(), "The closet aisle remains passable beside the actual new joinery at X %.3f" % x)
	var pane_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.9, 1.5, 2.2), Vector3(1.3, 1.5, 2.2), 1))
	_check(not pane_hit.is_empty(), "The transparent shower panel remains solid for physics")
	if not pane_hit.is_empty():
		_check(not HomeVisibleGeometry.blocks(pane_hit.collider, pane_hit.position, int(pane_hit.shape)), "A physical glass panel does not optically block the room or a light behind it")
	var tray_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.8, 0.4, 2.2), Vector3(0.8, 0.0, 2.2), 1))
	_check(not tray_hit.is_empty() and HomeVisibleGeometry.blocks(tray_hit.collider, tray_hit.position, int(tray_hit.shape)), "The tray under that glass remains an opaque blocker")


func _test_mirrors() -> void:
	var mirrors: HomeMirrors = _app._mirrors
	var viewer: Camera3D = _app.camera_rig.get_camera()
	_check(mirrors._mirrors.size() == 4, "The three bathroom faces and retained bedroom oval bind to real imported geometry")
	_check(mirrors._viewport != null and mirrors._camera != null, "A single shared viewport/camera serves all four faces")
	_check((mirrors._camera.cull_mask & HomeMirrors.MIRROR_LAYER) == 0, "Reflection camera excludes every mirror face, preventing recursion")
	for item: Dictionary in mirrors._mirrors:
		_app._set_room(str(item.room))
		_app._set_walls("full")
		_app._set_roof(true)
		await physics_frame
		var center: Vector3 = item.center
		var normal: Vector3 = item.normal
		var up: Vector3 = item.up
		var right := up.cross(-normal)
		var extent: Vector2 = item.size
		viewer.projection = Camera3D.PROJECTION_PERSPECTIVE
		for side in [-0.18, 0.0, 0.18]:
			viewer.global_position = center + normal * 0.95 + right * float(side) + up * 0.06
			viewer.look_at(center)
			mirrors.request_refresh()
			mirrors._process(0.08)
			_check(mirrors.get_active_id() == str(item.id), "The visible face activates from an off-axis viewpoint: " + str(item.id))
			var reflected: Camera3D = mirrors._camera
			_check(is_equal_approx((reflected.global_position - center).dot(normal), -0.95), "Virtual eye is reflected behind the optical plane")
			_check(reflected.near > 0.95 and reflected.near < 0.98, "Near clipping removes the wall behind the mirror")
			_check(reflected.is_position_in_frustum(center + normal * 0.1) and not reflected.is_position_in_frustum(center - normal * 0.05), "Only the real room in front of the mirror is inside its frustum")
			for sign_x in [-0.5, 0.5]:
				for sign_y in [-0.5, 0.5]:
					var corner: Vector3 = center + right * extent.x * float(sign_x) + up * extent.y * float(sign_y)
					var actual := reflected.unproject_position(corner)
					var expected := Vector2((float(sign_x) + 0.5) * mirrors._viewport.size.x, (0.5 - float(sign_y)) * mirrors._viewport.size.y)
					_check(actual.distance_to(expected) < 1.1, "Off-axis metric projection maps the physical corner within one pixel")
			_check(maxi(mirrors._viewport.size.x, mirrors._viewport.size.y) <= HomeMirrors.MAX_EDGE, "The reflection render target never exceeds its fixed resolution budget")
		mirrors._process(1.1)
		var settled := mirrors._render_requests
		for frame in range(30):
			mirrors._process(1.0 / 60.0)
		_check(mirrors._render_requests == settled, "A settled view stops issuing reflection render requests")
		var budget_start := mirrors._render_requests
		for frame in range(120):
			viewer.position.x += 0.0002
			mirrors._process(1.0 / 120.0)
		_check(mirrors._render_requests - budget_start <= 15, "Continuous 120 Hz camera input stays within fifteen reflection updates per second")
		mirrors._process(1.1)
		settled = mirrors._render_requests
		mirrors.set_app_active(false)
		viewer.position.x += 0.02
		mirrors._process(1.0)
		_check(mirrors._render_requests == settled and mirrors._viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "Background windows stop mirror rendering even when the view changes")
		mirrors.set_app_active(true)
		mirrors._process(0.08)
		_check(mirrors._render_requests == settled + 1, "Returning to the app refreshes the visible mirror")
		viewer.look_at(viewer.global_position + normal)
		mirrors._process(0.08)
		_check(mirrors.get_active_id().is_empty(), "Looking away releases the active reflection and restores the original PBR face")
		if str(item.room) == "officeBath":
			viewer.global_position = center + normal * 2.0
			viewer.look_at(center)
			_app._set_walls("full")
			mirrors._process(0.08)
			_check(mirrors.get_active_id().is_empty(), "The real full wall occludes a mirror from the neighboring office")
			_app._set_walls("hidden")
			mirrors._process(0.08)
			_check(mirrors.get_active_id() == str(item.id), "An invisible cutaway collider does not falsely occlude the visible mirror")
			_app._set_walls("full")
	_app._set_room("living")
	mirrors._process(0.08)
	_check(mirrors.get_active_id().is_empty(), "An isolated unrelated room cannot activate a hidden bathroom mirror")


func _test_light_persistence() -> void:
	var lighting: HomeLighting = _app._lighting
	_check(lighting.has_light("primary-bath-mirror"), "The new primary mirror lamp is bound and switchable")
	lighting.apply_light_overrides({}, true)
	_app.set_lighting_preset("day", false, true)
	for id in ["officeBath-mirror", "guestBath-mirror", "closet-north-strip"]:
		_check(lighting.has_light(id) and lighting.is_light_on(id), "Windowless-room automatic task light remains softly on during Day: " + id)
		lighting.set_light_power(id, false, true)
		_check(not lighting.is_light_on(id) and lighting._fixtures[id].light.light_energy == 0, "An explicit Off overrides automatic minimum illumination: " + id)
	lighting.apply_light_overrides({}, true)
	for id in ["primary-bath-mirror", "officeBath-mirror", "guestBath-mirror", "master-vanity-mirror"]:
		_check(lighting.set_light_power(id, true, true), "New or retained lamp can be turned on: " + id)
	var saved: Dictionary = _app._get_environment_state()
	lighting.apply_light_overrides({}, true)
	_app._apply_environment_state(saved, true)
	_check(lighting.get_light_overrides() == saved.light_overrides, "New and retained lamp choices survive scene-state restoration")


func _test_edit_refreshes() -> void:
	var mirrors: HomeMirrors = _app._mirrors
	var viewer: Camera3D = _app.camera_rig.get_camera()
	_app._set_room("bath")
	var item: Dictionary = mirrors._mirrors[0]
	for definition: Dictionary in mirrors._mirrors:
		if str(definition.room) == "bath":
			item = definition
	viewer.global_position = (item.center as Vector3) + (item.normal as Vector3)
	viewer.look_at(item.center)
	await physics_frame
	mirrors._process(1.1)
	_check(not mirrors.get_active_id().is_empty(), "The edit-history refresh test starts from a real active mirror")
	var object: HomeObject = _app.world.get_objects()["living-sofa"]
	_app.select_object(object)
	_app.tint_selected(Color("8c8078"))
	mirrors._process(0.08)
	mirrors._process(1.1)
	var before := mirrors._render_requests
	_app.undo()
	mirrors._process(0.08)
	_check(mirrors._render_requests == before + 1, "Undo requests a new reflection even with a stationary viewer")
	mirrors._process(1.1)
	before = mirrors._render_requests
	_app.redo()
	mirrors._process(0.08)
	_check(mirrors._render_requests == before + 1, "Redo refreshes the mirror independently of camera movement")
	mirrors._process(1.1)
	before = mirrors._render_requests
	_app._drag_before = object.get_state()
	_app._pointer_down = true
	object.position.x += 0.04
	_app._cancel_drag()
	mirrors._process(0.08)
	_check(mirrors._render_requests == before + 1, "Cancelling a live placement restores its reflected state")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
