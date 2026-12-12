extends SceneTree
## Real imported TV/soundbar geometry, synchronized state and bounded animation.
## These fixtures never read personal saves or initiate audio/network playback.

const MediaScript = preload("res://scripts/interaction/home_media.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	create_timer(20.0).timeout.connect(func():
		printerr("FAIL: media validation timed out")
		quit(1))
	_run.call_deferred()


func _run() -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/home_source.json"))
	var unchanged := source.duplicate(true)
	var parent := Node3D.new()
	root.add_child(parent)
	var fixed: Node3D = load("res://assets/legacy/fixed-living.glb").instantiate()
	parent.add_child(fixed)
	var diffuser := fixed.find_child("Surface_5", true, false) as MeshInstance3D
	var original_backlight := diffuser.get_active_material(0) as StandardMaterial3D
	var untouched: Array[Dictionary] = []
	for mesh: MeshInstance3D in fixed.find_children("*", "MeshInstance3D", true, false):
		if mesh == diffuser:
			continue
		for surface in mesh.mesh.get_surface_count():
			var material := mesh.get_active_material(surface) as StandardMaterial3D
			untouched.append({"mesh": mesh, "surface": surface, "material": material,
				"color": material.albedo_color, "energy": material.emission_energy_multiplier})
	var media := MediaScript.new()
	parent.add_child(media)
	if not media.configure(source):
		_check(false, "The production media actor loads its original imported assets")
		quit(1)
		return
	_check(source == unchanged, "Restoring media leaves the canonical architecture source unchanged")
	_check(media._backlight_materials.size() == 1 and diffuser.get_active_material(0) != original_backlight
		and is_zero_approx(diffuser.get_active_material(0).emission_energy_multiplier),
		"Only the preserved TV diffuser receives an independent, initially dark backlight material")
	_check(diffuser.get_active_material(0).albedo_color.v < 0.15,
		"The preserved rear diffuser cannot appear as an opaque white frame in its off state")
	var children := media.get_child_count()
	_check(media.configure(source) and media.get_child_count() == children, "Repeated setup cannot duplicate either device")
	_test_geometry(media)
	await physics_frame
	await physics_frame
	_test_physics(media)
	_test_power(media)
	_test_animation(media, parent)
	var unchanged_materials := true
	for entry: Dictionary in untouched:
		var active: StandardMaterial3D = entry.mesh.get_active_material(entry.surface)
		unchanged_materials = unchanged_materials and active == entry.material and active.albedo_color == entry.color
		unchanged_materials = unchanged_materials and is_equal_approx(active.emission_energy_multiplier, entry.energy)
	_check(unchanged_materials and original_backlight.emission_energy_multiplier > 0.0,
		"Media power never edits other fixed surfaces or the shared authored backlight material")
	var independent := MediaScript.new()
	# An independent world does not own the first world's fixed diffuser.
	root.add_child(independent)
	_check(independent.configure(source), "Another actor can share the immutable soundbar asset")
	media.set_power(true, true)
	_check(independent._screen_material != media._screen_material and is_zero_approx(independent._screen_material.get_shader_parameter("power")),
		"Another display never inherits the first display's power uniforms")
	_check(not independent._led_materials.is_empty() and independent._led_materials[0] != media._led_materials[0]
		and is_zero_approx(independent._led_materials[0].emission_energy_multiplier),
		"Soundbar indicators have independent materials and remain off in another instance")
	parent.queue_free()
	independent.queue_free()
	await process_frame
	print("Media devices: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_geometry(media: Node3D) -> void:
	_check(media._tv.global_position.distance_to(Vector3(6.63, 1.55, 17.4)) < 0.0001,
		"The TV recovers its original dynamic source anchor")
	_check(media._bar.global_position.distance_to(Vector3(6.82, 0.551, 17.4)) < 0.0001,
		"The soundbar stays on its original console anchor")
	_check(media._screen.global_basis.z.dot(Vector3.RIGHT) > 0.999 and media._bar.global_basis.z.dot(Vector3.RIGHT) > 0.999,
		"The screen, soundbar grille and indicator all face into the room")
	_check(media._screen.mesh.size.is_equal_approx(Vector2(1.618, 0.958)),
		"The original display fits inside the bezel without changing its dimensions")
	var television_case: MeshInstance3D = media._tv.get_node("GraphiteTelevisionCase")
	_check(television_case.mesh.get_aabb().size.is_equal_approx(Vector3(0.035, 0.99, 1.65)),
		"The rounded bezel retains the original television envelope")
	var arrays: Array = television_case.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var outward := true
	for index in vertices.size():
		outward = outward and vertices[index].dot(normals[index]) > 0.0
	_check(outward, "The convex TV case has outward-facing caps and sides")
	var soundbar_bounds := AABB()
	var first := true
	var triangles := 0
	var surfaces := 0
	var mapped := false
	for mesh: MeshInstance3D in media._bar.find_children("*", "MeshInstance3D", true, false):
		var bounds: AABB = media._bar.global_transform.affine_inverse() * mesh.global_transform * mesh.mesh.get_aabb()
		soundbar_bounds = bounds if first else soundbar_bounds.merge(bounds)
		first = false
		triangles += mesh.mesh.get_faces().size() / 3
		surfaces += mesh.mesh.get_surface_count()
		for surface in mesh.mesh.get_surface_count():
			var authored := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			var active := mesh.get_active_material(surface) as StandardMaterial3D
			_check(active != authored, "Power changes cannot edit the soundbar's shared authored material")
			_check(active.albedo_texture == authored.albedo_texture and active.normal_texture == authored.normal_texture
				and active.roughness_texture == authored.roughness_texture, "The soundbar keeps its source detail maps")
			for texture: Texture2D in [active.albedo_texture, active.normal_texture, active.roughness_texture]:
				if texture != null:
					mapped = true
					_check(texture.get_image().has_mipmaps(), "Soundbar textures retain imported mipmaps for stable distance filtering")
	_check(mapped, "The source soundbar has its authored surface detail")
	_check(triangles == 3060 and surfaces == 4, "The restored soundbar uses exactly 3,060 triangles and four material surfaces")
	_check(soundbar_bounds.position.distance_to(media._bar_bounds.position) < 0.002
		and soundbar_bounds.end.distance_to(media._bar_bounds.end) < 0.002, "The real imported soundbar fits its collision and interaction bounds")
	var world_bounds: AABB = media._bar.global_transform * soundbar_bounds
	var rack_manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/living_fixed_assets.json"))
	for entry: Dictionary in rack_manifest.assets:
		if entry.id == "tv-rack":
			var top := float(entry.position[1]) + float(entry.local_bounds.max[1])
			_check(world_bounds.position.y >= top and world_bounds.position.y - top < 0.003,
				"The original soundbar rests within 3 mm of the reviewed rack top")
	_check(television_case.mesh.get_faces().size() / 3 == 192, "A rounded TV bezel needs only 192 triangles")
	_check(media._notes.size() == 3 and media.find_children("*", "Light3D", true, false).is_empty(),
		"Three small note sprites add no shadow-casting room lights")
	for note: Sprite3D in media._notes:
		_check(note.texture != null and note.texture.get_size() == Vector2(48, 48)
			and note.billboard == BaseMaterial3D.BILLBOARD_ENABLED, "Music notes have a legible, camera-facing authored icon")
		_check(not note.no_depth_test and note.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
			"Music notes stay behind real room geometry and cast no shadows")


func _test_physics(media: Node3D) -> void:
	var targets: Array[Dictionary] = media.get_interaction_targets()
	_check(targets.size() == 2 and targets[0].id == "living-tv" and targets[1].id == "living-tv",
		"Clicking either device resolves to one synchronized media action")
	_check(targets[0].anchor == media._tv and targets[1].anchor == media._bar,
		"Each click target is attached to its visible device")
	for target: Dictionary in targets:
		var origin: Vector3 = target.anchor.global_transform * target.bounds.get_center()
		var ray := PhysicsRayQueryParameters3D.create(origin + Vector3.RIGHT * 0.7, origin - Vector3.RIGHT * 0.1, 1)
		var hit := media.get_world_3d().direct_space_state.intersect_ray(ray)
		_check(not hit.is_empty() and hit.collider is StaticBody3D and hit.collider.get_meta("home_interaction_id", "") == "living-tv",
			"The visible device body is physically present and identifies its media action")
		_check(hit.is_empty() or hit.collider.collision_layer == 1,
			"Physical device bodies use the normal geometry layer")


func _test_power(media: Node3D) -> void:
	_check(not media.is_powered() and not media.is_processing(), "A newly loaded television is off with no idle animation loop")
	_check(is_zero_approx(media._screen_material.get_shader_parameter("power")) and not media._led_materials.is_empty()
		and is_zero_approx(media._led_materials[0].emission_energy_multiplier), "Both the display and soundbar indicator begin dark")
	var events: Array[bool] = []
	media.power_changed.connect(func(enabled: bool): events.append(enabled))
	media.set_power(true)
	_check(media.is_powered() and media._transition.is_running(), "A click targets on and starts the short power fade")
	media._transition.pause()
	media._transition.custom_step(0.12)
	var midpoint: float = media._level
	_check(midpoint > 0.0 and midpoint < 1.0, "TV and soundbar fade through an intermediate on level")
	_check(is_equal_approx(media._screen_material.get_shader_parameter("power"), midpoint)
		and is_equal_approx(media._led_materials[0].emission_energy_multiplier, midpoint * 1.15),
		"The display and soundbar indicator use the same power transition")
	_check(media._backlight_materials.size() == 1 and is_equal_approx(media._backlight_materials[0].emission_energy_multiplier, midpoint * 0.10),
		"The original TV backlight fades with the display instead of staying permanently on")
	media.set_power(false)
	_check(is_equal_approx(media._level, midpoint), "Rapidly turning off does not jump the current brightness")
	media._transition.pause()
	media._transition.custom_step(0.10)
	_check(media._level < midpoint and not media.is_processing(), "Power reverses smoothly while the decorative animation stops immediately")
	media._transition.custom_step(0.30)
	_check(is_zero_approx(media._level) and is_zero_approx(media._led_materials[0].emission_energy_multiplier),
		"Turning off reaches the exact dark endpoint for both devices")
	_check(is_zero_approx(media._backlight_materials[0].emission_energy_multiplier), "The existing backlight is fully off with the television")
	media.set_power(false)
	_check(events == [true, false], "Repeated off requests create no extra state changes")
	media.set_power(true, true)
	_check(media.is_powered() and media.is_processing() and is_equal_approx(media._level, 1.0),
		"Restoring an on state is immediate and resumes the local animation")


func _test_animation(media: Node3D, parent: Node3D) -> void:
	media.set_process(false)
	var start: float = media._elapsed
	var positions: Array[Vector3] = []
	for note: Sprite3D in media._notes:
		positions.append(note.position)
	media._process(0.05)
	_check(media._elapsed > start and is_equal_approx(media._screen_material.get_shader_parameter("elapsed"), media._elapsed),
		"One small local clock advances the animated display and notes")
	var moved := false
	var bounded := true
	for index in media._notes.size():
		var note: Sprite3D = media._notes[index]
		moved = moved or not note.position.is_equal_approx(positions[index])
		bounded = bounded and note.position.y >= 0.11 and note.position.y <= 0.36
		bounded = bounded and absf(note.position.x) <= 0.22 and note.modulate.a >= 0.0 and note.modulate.a <= 0.82
	_check(moved and bounded, "The subtle floating notes move within a small envelope above the soundbar")
	media.set_presentation("office")
	_check(media.is_powered() and not media.visible and not media.is_processing() and not media._notes[0].visible,
		"An isolated room hides the media and pauses its animation without changing saved power")
	var paused_time: float = media._elapsed
	media.set_presentation("living", "cutaway", false)
	_check(media.visible and media.is_processing() and is_equal_approx(media._elapsed, paused_time),
		"Returning to the living room resumes the same animation phase")
	media.set_foreground(false)
	_check(not media.is_processing() and not media._notes[0].visible and media.is_powered(),
		"An inactive application pauses animation and preserves the media state")
	media.set_foreground(true)
	_check(media.is_processing() and media._notes[0].visible, "Foreground activity resumes the powered soundbar notes")
	parent.visible = false
	_check(not media.is_processing(), "Hiding the containing world also pauses the media loop")
	parent.visible = true
	_check(media.is_processing(), "Showing the containing world resumes the powered loop")
	media.set_presentation("all")
	media.set_power(false, true)
	_check(not media.is_processing() and media._notes.all(func(note): return not note.visible)
		and is_zero_approx(media._screen_material.get_shader_parameter("power")),
		"The final off state has no music icons, screen emission or animation processing")


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + message)
